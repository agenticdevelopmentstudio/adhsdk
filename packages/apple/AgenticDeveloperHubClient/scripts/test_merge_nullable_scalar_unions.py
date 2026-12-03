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
    with_object = {"anyOf": [{"type": "string"}, {"type": "object"}, {"type": "null"}]}
    clashing = {"anyOf": [{"type": "string", "maxLength": 5}, {"type": "string", "maxLength": 9}, {"type": "null"}]}
    ref_or_null = {"anyOf": [{"$ref": "#/components/schemas/X"}, {"type": "null"}]}
    document = {"object": with_object, "clash": clashing, "ref": ref_or_null}
    before = json.loads(json.dumps(document))

    assert g.merge_nullable_scalar_unions(document) == 0
    assert document == before


def test_a_two_member_nullable_scalar_union_becomes_a_type_list():
    # The generator turns anyOf [string, null] into a non-optional String, or
    # drops the property inside an allOf part; [string, null] is String?.
    document = {"owner_kind": {"anyOf": [{"type": "string", "maxLength": 16}, {"type": "null"}]},
                "plain": {"anyOf": [{"type": "string"}, {"type": "null"}]}}

    assert g.merge_nullable_scalar_unions(document) == 2
    assert document["owner_kind"] == {"type": ["string", "null"], "maxLength": 16}
    assert document["plain"] == {"type": ["string", "null"]}


def test_a_string_format_from_the_only_string_member_is_hoisted():
    # /v1/usage/events call_id: the generator dropped the property outright.
    uuid = {"type": "string", "format": "uuid", "pattern": "^[0-9a-f-]+$"}
    document = {"call_id": {"anyOf": [dict(uuid), {"type": "null"}]}}

    assert g.merge_nullable_scalar_unions(document) == 1
    assert document["call_id"] == {**uuid, "type": ["string", "null"]}


def test_a_two_member_union_of_an_array_and_null_becomes_a_type_list():
    # MemoryObject.semantic_embedding: the generator dropped the property, and
    # the strict object then refused its key.
    vector = {"minItems": 256, "maxItems": 256, "type": "array", "items": {"type": "number"}}
    document = {"semantic_embedding": {"anyOf": [dict(vector), {"type": "null", "description": "unset"}]},
                "one_of": {"oneOf": [{"type": "null"}, dict(vector)]}}

    assert g.merge_nullable_scalar_unions(document) == 2
    assert document["semantic_embedding"] == {**vector, "type": ["array", "null"], "description": "unset"}
    assert document["one_of"] == {**vector, "type": ["array", "null"]}


def test_an_array_union_whose_null_constrains_is_left_alone():
    document = {"x": {"anyOf": [{"type": "array"}, {"type": "null", "const": None}]}}
    before = json.loads(json.dumps(document))

    assert g.merge_nullable_scalar_unions(document) == 0
    assert document == before


def test_a_two_member_plain_union_left_unmerged_is_reported():
    document = {"enum": {"anyOf": [{"type": "string", "enum": ["a"]}, {"type": "null"}]},
                "object": {"anyOf": [{"type": "object"}, {"type": "null"}]},
                "nested": {"anyOf": [{"anyOf": [{"type": "string"}, {"type": "object"}]}, {"type": "null"}]}}
    unmerged = []

    assert g.merge_nullable_scalar_unions(document, unmerged) == 0
    assert unmerged == ["#/enum/anyOf"]


def test_a_two_member_union_left_unmerged_is_not_reported():
    document = {"ref": {"anyOf": [{"$ref": "#/components/schemas/X"}, {"type": "null"}]}}
    unmerged = []

    assert g.merge_nullable_scalar_unions(document, unmerged) == 0
    assert unmerged == []


def test_generator_spec_leaves_the_tracked_spec_untouched(tmp_path):
    spec = tmp_path / "openapi.v1.json"
    original = {"anyOf": [{"type": "string"}, {"type": "number"}, {"type": "null"}]}
    spec.write_text(json.dumps(original))
    out = g.generator_spec(spec, tmp_path / "kept" / "generator.json")

    assert out == tmp_path / "kept" / "generator.json"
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


def test_a_keyword_that_would_constrain_other_members_is_never_hoisted():
    unions = {
        "enum": [{"type": "string", "enum": ["a", "b"]}, {"type": "number"}, {"type": "null"}],
        "const": [{"type": "string", "const": "a"}, {"type": "number"}, {"type": "null"}],
        "default": [{"type": "string", "default": "a"}, {"type": "number"}, {"type": "null"}],
        "format": [{"type": "string", "format": "date-time"}, {"type": "string"}, {"type": "null"}],
        "shared_numeric": [{"type": "integer", "minimum": 0}, {"type": "number"}, {"type": "null"}],
        "shared_string": [{"type": "string", "maxLength": 5}, {"type": "string"}, {"type": "null"}],
        "described_apart": [
            {"type": "string", "description": "label"},
            {"type": "number", "description": "amount"},
            {"type": "null"},
        ],
    }
    document = {name: {"anyOf": members} for name, members in unions.items()}
    before = json.loads(json.dumps(document))

    assert g.merge_nullable_scalar_unions(document) == 0
    assert document == before


def test_a_kind_keyword_from_the_only_member_of_its_kind_is_hoisted():
    document = {"anyOf": [
        {"type": "string", "pattern": "^a"},
        {"type": "integer", "minimum": 0},
        {"type": "boolean", "description": "flag"},
        {"type": "null"},
    ]}

    assert g.merge_nullable_scalar_unions(document) == 1
    assert document == {
        "type": ["string", "integer", "boolean", "null"],
        "pattern": "^a",
        "minimum": 0,
        "description": "flag",
    }


def test_a_one_of_whose_members_can_overlap_is_left_alone():
    unions = {
        "integer_and_number": [{"type": "integer"}, {"type": "number"}, {"type": "null"}],
        "same_type_twice": [{"type": "string"}, {"type": ["string", "boolean"]}, {"type": "null"}],
    }
    document = {name: {"oneOf": members} for name, members in unions.items()}
    before = json.loads(json.dumps(document))

    assert g.merge_nullable_scalar_unions(document) == 0
    assert document == before


def test_a_null_member_with_a_description_still_counts_as_null():
    document = {"anyOf": [{"type": "string"}, {"type": "number"}, {"type": "null", "description": "unset"}]}

    assert g.merge_nullable_scalar_unions(document) == 1
    assert document == {"type": ["string", "number", "null"], "description": "unset"}


def test_each_nullable_union_left_unmerged_is_reported_by_pointer():
    document = {"paths": {"/v1/a": {"anyOf": [{"type": "string"}, {"type": "object"}, {"type": "null"}]}},
                "ok": {"anyOf": [{"type": "string"}, {"type": "number"}, {"type": "null"}]},
                "no_null": {"anyOf": [{"type": "string"}, {"type": "object"}, {"type": "array"}]}}
    unmerged = []

    assert g.merge_nullable_scalar_unions(document, unmerged) == 1
    assert unmerged == ["#/paths/~1v1~1a/anyOf"]


def test_generator_spec_warns_about_unmerged_unions(tmp_path, capsys):
    spec = tmp_path / "openapi.v1.json"
    spec.write_text(json.dumps({"x": {"anyOf": [{"type": "string"}, {"type": "object"}, {"type": "null"}]}}))

    g.generator_spec(spec, tmp_path / "generator.json")

    assert "#/x/anyOf" in capsys.readouterr().err


def test_an_any_of_with_integer_and_number_is_merged():
    document = {"anyOf": [{"type": "integer"}, {"type": "number"}, {"type": "null"}]}

    assert g.merge_nullable_scalar_unions(document) == 1
    assert document == {"type": ["integer", "number", "null"]}


def test_the_generator_copy_is_kept_under_the_gitignored_tooling_dir():
    assert g.GENERATOR_SPEC.parent == g.ROOT / ".tooling"


def test_an_expandable_id_with_null_becomes_a_nullable_union():
    ref = {"$ref": "#/components/schemas/EcosystemObject"}
    node = {"anyOf": [{"type": "string"}, ref, {"type": "null"}]}
    unmerged = []
    assert g.merge_nullable_scalar_unions(node, unmerged) == 1
    assert node == {"anyOf": [{"type": "string"}, ref], "nullable": True}
    assert unmerged == []


def test_a_required_expandable_id_with_null_becomes_an_optional_property():
    ref = {"$ref": "#/components/schemas/EcosystemObject"}
    workspace = {
        "type": "object",
        "required": ["slug", "default_ecosystem_id"],
        "properties": {
            "slug": {"type": "string"},
            "default_ecosystem_id": {"description": "d", "anyOf": [{"type": "string"}, ref, {"type": "null"}]},
        },
    }

    assert g.merge_nullable_scalar_unions(workspace) == 1
    assert workspace["required"] == ["slug"]
    assert workspace["properties"]["default_ecosystem_id"] == {"description": "d", "anyOf": [{"type": "string"}, ref]}


def test_only_a_response_side_id_becomes_an_optional_property():
    # A request body's null can mean "clear it", and an optional's nil is never
    # sent; a property not named *_id is not an expandable id.
    ref = {"$ref": "#/components/schemas/ParentObject"}

    def body(name):
        return {"type": "object", "required": [name],
                "properties": {name: {"anyOf": [{"type": "string"}, ref, {"type": "null"}]}}}

    document = {
        "paths": {"/v1/x": {"post": {"requestBody": {"content": {"application/json": {"schema": body("parent_id")}}}}}},
        "components": {"schemas": {"Named": body("parent")}},
    }

    assert g.merge_nullable_scalar_unions(document) == 2
    request = document["paths"]["/v1/x"]["post"]["requestBody"]["content"]["application/json"]["schema"]
    named = document["components"]["schemas"]["Named"]
    for schema, name in ((request, "parent_id"), (named, "parent")):
        assert schema["required"] == [name]
        assert schema["properties"][name] == {"anyOf": [{"type": "string"}, ref], "nullable": True}


def test_a_union_whose_other_member_takes_null_keeps_its_null():
    ref = {"$ref": "#/components/schemas/EcosystemObject"}
    members = [{"type": ["string", "null"], "format": "uuid"}, ref, {"type": "null"}]
    # The format keeps it from merging into a type list.
    node = {"anyOf": list(members)}
    unmerged = []
    assert g.merge_nullable_scalar_unions(node, unmerged) == 0
    assert node == {"anyOf": members}
    assert unmerged == ["#/anyOf"]


def test_a_strict_all_of_part_is_loosened():
    # The generator decodes each allOf part from one decoder, so a strict part
    # refuses the keys the other parts declare (EcosystemObject's auth_settings).
    strict = {"type": "object", "properties": {"id": {"type": "string"}}, "additionalProperties": False}
    extra = {"type": "object", "properties": {"auth_settings": {"type": "object"}}}
    document = {"components": {"schemas": {"EcosystemObject": {"allOf": [strict, extra]}}}}

    assert g.loosen_strict_allof_parts(document) == 1
    assert document["components"]["schemas"]["EcosystemObject"]["allOf"] == [
        {"type": "object", "properties": {"id": {"type": "string"}}}, extra,
    ]


def test_a_strict_schema_an_all_of_part_refers_to_is_loosened_once():
    product_site = {"type": "object", "properties": {"host": {"type": "string"}}, "additionalProperties": False}
    tagged = {"allOf": [
        {"type": "object", "properties": {"object": {"type": "string"}}},
        {"$ref": "#/components/schemas/ProductSite"},
    ]}
    document = {"components": {"schemas": {"ProductSite": product_site}},
                "paths": {"/a": tagged, "/b": json.loads(json.dumps(tagged))}}

    assert g.loosen_strict_allof_parts(document) == 1
    assert "additionalProperties" not in product_site


def test_a_strict_schema_outside_a_multi_part_all_of_stays_strict():
    strict = {"type": "object", "additionalProperties": False}
    document = {"components": {"schemas": {"Alone": dict(strict), "Wrapped": {"allOf": [dict(strict)]}}}}
    before = json.loads(json.dumps(document))

    assert g.loosen_strict_allof_parts(document) == 0
    assert document == before


def test_generator_spec_loosens_strict_all_of_parts(tmp_path):
    spec = tmp_path / "openapi.v1.json"
    spec.write_text(json.dumps({"allOf": [{"type": "object", "additionalProperties": False}, {"type": "object"}]}))

    out = g.generator_spec(spec, tmp_path / "generator.json")

    assert json.loads(out.read_text()) == {"allOf": [{"type": "object"}, {"type": "object"}]}
