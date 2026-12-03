"""Tests for merge_nullable_scalar_unions, the spec rewrite generate.py applies to
the copy of the spec swift-openapi-generator reads."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate as g  # noqa: E402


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


def test_a_member_with_a_type_list_is_flattened_into_the_merge():
    document = {"anyOf": [{"type": ["string", "number"]}, {"type": "boolean"}, {"type": "null"}]}

    assert g.merge_nullable_scalar_unions(document) == 1
    assert document == {"type": ["string", "number", "boolean", "null"]}


def test_a_member_whose_type_list_names_a_non_scalar_is_left_alone():
    document = {"anyOf": [{"type": ["string", "object"]}, {"type": "boolean"}, {"type": "null"}]}
    before = json.loads(json.dumps(document))

    assert g.merge_nullable_scalar_unions(document) == 0
    assert document == before


def test_each_type_is_listed_once():
    document = {"anyOf": [{"type": "string"}, {"type": ["string", "null"]}, {"type": "number"}, {"type": "null"}]}

    assert g.merge_nullable_scalar_unions(document) == 1
    assert document == {"type": ["string", "null", "number"]}
