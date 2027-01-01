#!/usr/bin/env python3
"""Self-test for run-local-ci's step selection and its apt-local and semantic-search-build steps. Needs neither git nor pnpm."""
import contextlib
import importlib.machinery
import importlib.util
import io
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from run_local_ci_lib import steps_to_run  # noqa: E402


def check(label: str, got, want) -> None:
    if got != want:
        print(f"FAIL {label}: got {got!r}, want {want!r}", file=sys.stderr)
        sys.exit(1)


# --skip drops the named steps and keeps the order; --from composes with it; an
# unknown name is an error rather than a skip of nothing.
names = ["a", "b", "c", "d"]
check("no skip runs all", steps_to_run(names, None, []), names)
check("skip drops one", steps_to_run(names, None, ["b"]), ["a", "c", "d"])
check("skip repeats", steps_to_run(names, None, ["a", "d"]), ["b", "c"])
check("from and skip compose", steps_to_run(names, "b", ["c"]), ["b", "d"])
try:
    steps_to_run(names, None, ["nope"])
    check("unknown skip raises", "returned", "ValueError")
except ValueError:
    pass


def load_ci():
    """run-local-ci as a module (it has no .py suffix); loading it runs no step."""
    loader = importlib.machinery.SourceFileLoader(
        "run_local_ci", str(Path(__file__).resolve().parent / "run-local-ci")
    )
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader("run_local_ci", loader))
    wrote_bytecode = sys.dont_write_bytecode
    sys.dont_write_bytecode = True  # no __pycache__/run-local-ci.*.pyc beside the script
    try:
        loader.exec_module(module)
    finally:
        sys.dont_write_bytecode = wrote_bytecode
    return module


# The apt-local step: packages/local's unit tests, by unittest discovery with `src` on
# PYTHONPATH, under PY and then under the system interpreter when there is one. The
# step's commands are recorded here, never run.
ci = load_ci()
ci_names = [n for n, _ in ci.STEPS]
check("apt-local is a step", "apt-local" in ci_names, True)
check("apt-local runs before install", ci_names.index("apt-local") < ci_names.index("install"), True)
calls = []
ci.sh = lambda cmd, cwd=".", env=None: calls.append((cmd, cwd, env))
discover = ["-m", "unittest", "discover", "-s", "tests"]
local = ("packages/local", {"PYTHONPATH": "src"})

ci.SYSTEM_PYTHON = sys.executable
dict(ci.STEPS)["apt-local"]()
check("apt-local runs under both interpreters", calls,
      [([ci.PY, *discover], *local), ([sys.executable, *discover], *local)])

calls.clear()
ci.SYSTEM_PYTHON = str(Path(__file__).resolve().parent / "no-such-python")
said = io.StringIO()
with contextlib.redirect_stdout(said):
    dict(ci.STEPS)["apt-local"]()
check("apt-local without a system interpreter runs under PY alone", calls, [([ci.PY, *discover], *local)])
check("apt-local prints the run it skipped", said.getvalue().startswith("apt-local: SKIPPING"), True)

# The semantic-search-build step: build.py's own tests, before the install step.
check("semantic-search-build runs before install",
      ci_names.index("semantic-search-build") < ci_names.index("install"), True)
calls.clear()
dict(ci.STEPS)["semantic-search-build"]()
check("semantic-search-build runs build.py's tests", calls,
      [([ci.PY, "packages/apple/SemanticSearchCommand/build_test.py"], ".", None)])

print("ok")
