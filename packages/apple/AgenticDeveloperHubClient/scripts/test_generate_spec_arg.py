import json
import sys
from pathlib import Path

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


def test_no_patch_spec_symbol():
    # The vestigial patcher is removed entirely.
    assert not hasattr(g, "patch_spec")


def test_nullable_scalar_unions_become_one_type_list():
    union = [{"type": "string", "maxLength": 2000}, {"type": "number"}, {"type": "boolean"}, {"type": "null"}]
    document = {"a": {"anyOf": list(union), "description": "d"}, "b": [{"oneOf": list(union)}]}

    assert g.merge_nullable_scalar_unions(document) == 2
    merged = {"type": ["string", "number", "boolean", "null"], "maxLength": 2000}
    assert document["a"] == {**merged, "description": "d"}
    assert document["b"][0] == merged


def test_unions_the_merge_cannot_express_are_left_alone():
    two = {"anyOf": [{"type": "string"}, {"type": "null"}]}
    with_object = {"anyOf": [{"type": "string"}, {"type": "object"}, {"type": "null"}]}
    clashing = {"anyOf": [{"type": "string", "maxLength": 5}, {"type": "string", "maxLength": 9}, {"type": "null"}]}
    document = {"two": two, "object": with_object, "clash": clashing}
    before = json.loads(json.dumps(document))

    assert g.merge_nullable_scalar_unions(document) == 0
    assert document == before


def test_generator_spec_leaves_the_tracked_spec_untouched(tmp_path):
    spec = tmp_path / "openapi.v1.json"
    original = {"anyOf": [{"type": "string"}, {"type": "number"}, {"type": "null"}]}
    spec.write_text(json.dumps(original))
    workdir = tmp_path / "work"
    workdir.mkdir()

    out = g.generator_spec(spec, workdir)

    assert json.loads(spec.read_text()) == original
    assert json.loads(out.read_text()) == {"type": ["string", "number", "null"]}
