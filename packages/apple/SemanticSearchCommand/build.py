#!/usr/bin/env python3
"""Build the semantic-search command and gather it into a directory that runs anywhere.

    python3 build.py --out DIR --derived-data DIR    build, gather into --out
    python3 build.py --verify DIR                    check a gathered directory

Prints one JSON object on stdout: `ok` with the binary's path, the version and
the gathered frameworks, or `ok` false with the reason. Exits 0 or 1 to match;
2 is a usage error. Spec: cookbook/ingredients/semantic-search/search-command-build.
"""
from __future__ import annotations

import argparse
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable, Dict, Iterator, List, Mapping, Optional, Sequence

HERE = Path(__file__).resolve().parent
CHECKOUT = HERE.parents[2]
sys.path.insert(0, str(CHECKOUT / "tools" / "apple"))
from embed_transitive_frameworks import (  # noqa: E402
    RUN_PATH_MACROS,
    framework_binary,
    load_entries,
    normalize,
    real_dir,
    rpath_search_dirs,
)

COMMAND = "semantic-search"
PROJECT = HERE / "SemanticSearchCommand.xcodeproj"
VERSION_FILE = HERE / "VERSION"
SHARED_PACKAGES = Path("Library", "Developer", "SharedPackages")
LOG_NAME = f"{COMMAND}-build.log"
# Long enough for a first launch on a busy machine; a command that hangs is a failed check.
CHECK_SECONDS = 120
# The two strings in which the accessor Xcode writes for a Swift package's resources holds the
# bundle's name: the file it opens, and what it says when there is none.
BUNDLE_NAME = re.compile(rb"(?<![ -~])(?:([\w.+-]+)\.bundle|unable to find bundle named ([\w.+-]+))\0")

# (argv, environment, seconds allowed or None) -> the finished process, its output as text.
Runner = Callable[[Sequence[str], Mapping[str, str], Optional[float]], "subprocess.CompletedProcess[str]"]


class BuildError(Exception):
    """Why there is no good gathered directory, in words."""


@dataclass(frozen=True)
class Links:
    """What one Mach-O file asks the loader for."""

    loads: List[str]
    search_dirs: List[Path]


def run_process(
    argv: Sequence[str], env: Mapping[str, str], timeout: Optional[float]
) -> "subprocess.CompletedProcess[str]":
    return subprocess.run(
        list(argv), env=dict(env), timeout=timeout, stdin=subprocess.DEVNULL,
        capture_output=True, encoding="utf-8", errors="replace",
    )


def read_links(image: Path, executable_dir: Path) -> Links:
    return Links([name for name, _ in load_entries(image)], rpath_search_dirs(image, executable_dir))


@dataclass(frozen=True)
class Machine:
    """What the script needs of the machine it runs on, so a test can stand in for it."""

    run: Runner = run_process
    links: Callable[[Path, Path], Links] = read_links
    home: Path = Path.home()


def command_version() -> str:
    return VERSION_FILE.read_text(encoding="utf-8").strip()


# --- the gathered directory ------------------------------------------------------


@dataclass(frozen=True)
class Gathered:
    """A gathered directory's layout."""

    root: Path

    @property
    def binary(self) -> Path:
        return self.root / COMMAND

    @property
    def frameworks_dir(self) -> Path:
        return self.root / "Frameworks"

    def frameworks(self) -> List[Path]:
        return sorted(self.frameworks_dir.glob("*.framework"))

    def bundles(self) -> List[Path]:
        return sorted(self.root.glob("*.bundle"))

    def images(self) -> Iterator[Path]:
        """The command, then each framework's binary."""
        yield self.binary
        for framework in self.frameworks():
            image = framework_binary(framework)
            if image is None:
                raise BuildError(f"{framework} has no binary")
            yield image

    def summary(self) -> Dict[str, Any]:
        return {
            "ok": True,
            "binary": str(self.binary),
            "version": command_version(),
            "frameworks": [framework.stem for framework in self.frameworks()],
        }


def run_path_loads(links: Links) -> List[str]:
    return [load for load in links.loads if load.startswith(RUN_PATH_MACROS)]


def framework_name(load: str) -> Optional[str]:
    """`Name` for a load of `@rpath/Name.framework/...`; None for any other library."""
    return next((part[: -len(".framework")] for part in load.split("/") if part.endswith(".framework")), None)


def find_load(load: str, image: Path, search_dirs: Sequence[Path], executable_dir: Path) -> Optional[Path]:
    """The file the loader would take for `load`, or None."""
    macro, _, rest = load.partition("/")
    bases = {"@loader_path": [real_dir(image)], "@executable_path": [executable_dir]}.get(macro, search_dirs)
    candidates = (normalize(base / rest) for base in bases)
    return next((path for path in candidates if os.path.lexists(path)), None)


def needed_bundles(gathered: Gathered) -> Dict[str, str]:
    """The resource bundles the gathered code opens, each with the name of a file that does."""
    needed: Dict[str, str] = {}
    for image in gathered.images():
        for opened, reported in BUNDLE_NAME.findall(image.read_bytes()):
            needed.setdefault(f"{(opened or reported).decode()}.bundle", image.name)
    return needed


def bundle_problems(gathered: Gathered) -> List[str]:
    """Which resource bundles are missing from the directory, and which nothing in it opens."""
    needed = needed_bundles(gathered)
    held = [bundle.name for bundle in gathered.bundles()]
    return [
        *(f"{name}, which {image} opens, is missing" for name, image in sorted(needed.items()) if name not in held),
        *(f"{name} is opened by nothing in the directory" for name in held if name not in needed),
    ]


def link_problems(gathered: Gathered, machine: Machine) -> List[str]:
    """Which libraries are missing from the directory, and which frameworks nothing in it loads."""
    root = gathered.root.resolve()
    command_dirs = machine.links(gathered.binary, root).search_dirs
    problems: List[str] = []
    loaded = set()
    for image in gathered.images():
        name = image.name
        links = machine.links(image, root)
        for load in run_path_loads(links):
            # The loader tries the file's own run paths, then those of the command that loaded it.
            found = find_load(load, image, [*links.search_dirs, *command_dirs], root)
            if found is None:
                problems.append(f"{load}, which {name} loads, is missing")
            elif root not in found.parents:
                problems.append(f"{load}, which {name} loads, is found outside the directory, at {found}")
            # A framework's first load is its own name.
            if framework_name(load) != name:
                loaded.add(framework_name(load))
    for framework in gathered.frameworks():
        if framework.stem not in loaded:
            problems.append(f"{framework.name} is loaded by nothing in the directory")
    return problems


def run_problems(gathered: Gathered, machine: Machine) -> List[str]:
    """What is wrong with the command when it runs."""
    # DYLD_* variables can point the loader at frameworks outside the directory.
    env = {key: value for key, value in os.environ.items() if not key.startswith("DYLD_")}
    problems: List[str] = []
    with tempfile.TemporaryDirectory() as scratch:
        expected = f"{COMMAND} {command_version()}"
        checks = (["--version"], ["status", "--db", str(Path(scratch, "new.db"))])
        for arguments in checks:
            label = f"`{COMMAND} {arguments[0]}`"
            try:
                done = machine.run([str(gathered.binary), *arguments], env, CHECK_SECONDS)
            except subprocess.TimeoutExpired:
                problems.append(f"{label} did not end in {CHECK_SECONDS} seconds")
                continue
            except OSError as err:
                problems.append(f"{label} could not be started: {err}")
                continue
            printed = done.stdout.strip()
            if done.returncode != 0:
                problems.append(f"{label} exited {done.returncode}: {done.stderr.strip()}")
            elif arguments == ["--version"] and printed != expected:
                problems.append(f"{label} printed '{printed}', not '{expected}'")
    return problems


def verify(directory: Path, machine: Machine) -> Dict[str, Any]:
    gathered = Gathered(directory)
    if not gathered.binary.is_file():
        raise BuildError(f"{gathered.binary} is missing")
    missing_or_spare = [*link_problems(gathered, machine), *bundle_problems(gathered)]
    problems = missing_or_spare or run_problems(gathered, machine)
    if problems:
        raise BuildError("; ".join(problems))
    return gathered.summary()


# --- building --------------------------------------------------------------------


def require_toolchain(machine: Machine) -> None:
    try:
        xcode = machine.run(["xcodebuild", "-version"], os.environ, None)
    except OSError as err:
        raise BuildError(f"Xcode is missing: xcodebuild could not be started: {err}") from err
    if xcode.returncode != 0:
        raise BuildError(f"Xcode is missing or not selected: xcodebuild -version said: {xcode.stderr.strip()}")
    packages = machine.home / SHARED_PACKAGES
    if not packages.is_dir():
        raise BuildError(f"the shared Swift packages are missing: there is no folder {packages}")


def require_replaceable(out: Path) -> None:
    """Refuse an --out that holds anything but an earlier gathered directory."""
    if not os.path.lexists(out):
        return
    if not out.is_dir():
        raise BuildError(f"{out} is not a directory")
    names = {path.name for path in out.iterdir()}
    foreign = {name for name in names if name not in (COMMAND, "Frameworks") and not name.endswith(".bundle")}
    if names and (foreign or COMMAND not in names):
        raise BuildError(f"{out} holds something other than a gathered {COMMAND}, and would be replaced")


def xcodebuild_command(derived_data: Path) -> List[str]:
    return [
        "xcodebuild", "-project", str(PROJECT), "-scheme", COMMAND, "-configuration", "Release",
        "-destination", f"platform=macOS,arch={platform.machine()}",
        "-derivedDataPath", str(derived_data),
        "-skipPackagePluginValidation", "-skipMacroValidation",
        "ONLY_ACTIVE_ARCH=YES", "build",
    ]


def build(derived_data: Path, machine: Machine) -> Path:
    """Build in Release; the products folder."""
    done = machine.run(xcodebuild_command(derived_data), {**os.environ, "DISABLE_SWIFTLINT": "1"}, None)
    derived_data.mkdir(parents=True, exist_ok=True)
    log = derived_data / LOG_NAME
    log.write_text(done.stdout + done.stderr, encoding="utf-8")
    if done.returncode != 0:
        lines = (done.stdout + done.stderr).splitlines()
        errors = list(dict.fromkeys(line.strip() for line in lines if "error:" in line))[:5]
        raise BuildError("; ".join([f"xcodebuild exited {done.returncode}", *errors, f"its log is {log}"]))
    products = derived_data / "Build" / "Products" / "Release"
    if not (products / COMMAND).is_file():
        raise BuildError(f"xcodebuild exited 0 but made no {products / COMMAND}; its log is {log}")
    return products


def gather(products: Path, root: Path, machine: Machine) -> Gathered:
    """Copy the command, every framework it reaches and their resource bundles into `root`."""
    gathered = Gathered(root)
    gathered.frameworks_dir.mkdir(parents=True)
    shutil.copy2(products / COMMAND, gathered.binary)
    waiting = [gathered.binary]
    while waiting:
        image = waiting.pop()
        for load in run_path_loads(machine.links(image, root)):
            name = framework_name(load)
            # Any other library stays behind, and verify names it as missing.
            if name is None or (gathered.frameworks_dir / f"{name}.framework").exists():
                continue
            framework = copy_framework(name, products, gathered)
            if framework is None:
                raise BuildError(f"{load}, which {image.name} loads, is not in {products}")
            waiting.append(framework)
    for name in needed_bundles(gathered):
        # One the build did not make stays out, and verify names it as missing.
        if (products / name).is_dir():
            shutil.copytree(products / name, root / name, symlinks=True)
    return gathered


def copy_framework(name: str, products: Path, gathered: Gathered) -> Optional[Path]:
    """Copy framework `name` from the products; its copied binary, or None when it is not there."""
    # Xcode puts a Swift package's framework in PackageFrameworks.
    for folder in (products, products / "PackageFrameworks"):
        source = folder / f"{name}.framework"
        if source.is_dir():
            copy = gathered.frameworks_dir / source.name
            shutil.copytree(source, copy, symlinks=True)
            return framework_binary(copy)
    return None


def build_and_gather(out: Path, derived_data: Path, machine: Machine) -> Dict[str, Any]:
    out = out.resolve()
    require_replaceable(out)
    require_toolchain(machine)
    products = build(derived_data, machine)
    out.parent.mkdir(parents=True, exist_ok=True)
    # Beside --out, so that putting it in place is a rename. Not a TemporaryDirectory, which
    # deletes itself on every way out: for a moment this folder holds the only earlier directory.
    scratch = Path(tempfile.mkdtemp(prefix=f".{out.name}.", dir=out.parent))
    earlier = scratch / "earlier"
    try:
        staged = gather(products, scratch / "new", machine)
        verify(staged.root, machine)
        require_replaceable(out)
        if out.exists():
            out.rename(earlier)
        staged.root.rename(out)
    finally:
        if earlier.exists() and not out.exists():
            earlier.rename(out)
        # Not reached when the earlier directory could not be put back.
        shutil.rmtree(scratch, ignore_errors=True)
    return Gathered(out).summary()


def parse_arguments(argv: Sequence[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=f"Build {COMMAND} and gather it, or check a gathered copy.")
    parser.add_argument("--out", type=Path, metavar="DIR", help="where the gathered directory goes")
    parser.add_argument("--derived-data", type=Path, metavar="DIR", help="Xcode's DerivedData folder for the build")
    parser.add_argument("--verify", type=Path, metavar="DIR", help="check this gathered directory; given alone")
    options = parser.parse_args(argv)
    if options.verify is not None:
        if options.out is not None or options.derived_data is not None:
            parser.error("--verify is given alone")
    elif options.out is None or options.derived_data is None:
        parser.error("--out and --derived-data are both needed to build")
    return options


def absolute(path: Path) -> Path:
    return path.expanduser().absolute()


def main(argv: Sequence[str], machine: Optional[Machine] = None) -> int:
    options = parse_arguments(argv)
    machine = machine or Machine()
    try:
        if options.verify is not None:
            result = verify(absolute(options.verify), machine)
        else:
            result = build_and_gather(absolute(options.out), absolute(options.derived_data), machine)
    except (BuildError, OSError, shutil.Error, subprocess.CalledProcessError) as err:
        result = {"ok": False, "reason": str(err)}
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
