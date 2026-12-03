import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate as g  # noqa: E402


def test_spec_arg_refreshes_snapshot(tmp_path, monkeypatch):
    incoming = tmp_path / "fresh.json"
    incoming.write_text(json.dumps({"openapi": "3.1.0", "paths": {}}))
    snapshot = tmp_path / "openapi.json"
    monkeypatch.setattr(g, "SPEC", snapshot)

    args = g.parse_args(["--spec", str(incoming)])
    resolved = g.resolve_spec(args)

    assert resolved == snapshot
    assert json.loads(snapshot.read_text())["openapi"] == "3.1.0"


def test_a_non_json_spec_arg_leaves_the_snapshot_alone(tmp_path, monkeypatch):
    incoming = tmp_path / "dump.yaml"
    incoming.write_text("openapi: 3.1.0\npaths: {}\n")
    snapshot = tmp_path / "openapi.json"
    snapshot.write_text('{"openapi": "3.0.0"}')
    monkeypatch.setattr(g, "SPEC", snapshot)

    with pytest.raises(SystemExit):
        g.resolve_spec(g.parse_args(["--spec", str(incoming)]))

    assert snapshot.read_text() == '{"openapi": "3.0.0"}'


def test_no_patch_spec_symbol():
    # The old in-place spec patcher stays gone. The one rewrite generate.py makes
    # (merge_nullable_scalar_unions) goes to a separate copy, never the snapshot.
    assert not hasattr(g, "patch_spec")
