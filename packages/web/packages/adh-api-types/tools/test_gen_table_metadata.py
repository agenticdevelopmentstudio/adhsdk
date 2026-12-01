"""Regression test for gen_table_metadata.body_properties: a /v1 update body that folds
sub-resource writes in as an `allOf` must still expose the row's own fields, or every
create field is emitted `createOnly` and the CRUD editor refuses to edit them (this is
what happened to ecosystem/applications and ecosystem/ecosystems).
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_table_metadata as gen  # noqa: E402


def test_top_level_properties_and_required():
    props, required = gen.body_properties(
        {"type": "object", "properties": {"slug": {}, "name": {}}, "required": ["slug"]}
    )
    assert set(props) == {"slug", "name"}
    assert required == {"slug"}


def test_allof_members_are_merged():
    props, required = gen.body_properties(
        {
            "allOf": [
                {"properties": {"slug": {}, "display_name": {}}, "required": ["slug"]},
                {"properties": {"client_auth": {}, "schema_grants": {}}},
            ]
        }
    )
    assert set(props) == {"slug", "display_name", "client_auth", "schema_grants"}
    assert required == {"slug"}


def test_folded_sub_resource_is_not_an_edit_only_column():
    row = {"properties": {"id": {}, "slug": {}}}
    paths = {
        "/v1/things": {
            "x-exposure": "owner",
            "get": {
                "x-adh-replaces": ["GET /content/things"],
                "responses": {"200": {"content": {"application/json": {"schema": {
                    "properties": {"data": {"items": row}}}}}}},
            },
            "post": {
                "x-adh-replaces": ["POST /content/things"],
                "requestBody": {"content": {"application/json": {"schema": {
                    "properties": {"id": {}, "slug": {}}}}}},
            },
        },
        "/v1/things/{id}": {
            "get": {"x-adh-replaces": ["GET /content/things/{id}"]},
            "post": {
                "x-adh-replaces": ["PUT /content/things/{id}"],
                "requestBody": {"content": {"application/json": {"schema": {"allOf": [
                    {"properties": {"slug": {}}},
                    {"properties": {"settings": {}}},
                ]}}}},
            },
            "delete": {"x-adh-replaces": ["DELETE /content/things/{id}"]},
        },
    }
    (table,) = gen.find_tables(paths)
    by_name = {c["name"]: c for c in table["columns"]}
    assert by_name["id"].get("createOnly") is True
    assert "createOnly" not in by_name["slug"]
    assert "settings" not in by_name


def _tiered_paths(exposure, name="things"):
    row = {"properties": {"id": {}, "slug": {}}}
    base = {
        "get": {"x-adh-replaces": [f"GET /content/{name}"],
                "responses": {"200": {"content": {"application/json": {"schema": {
                    "properties": {"data": {"items": row}}}}}}}},
        "post": {"x-adh-replaces": [f"POST /content/{name}"],
                 "requestBody": {"content": {"application/json": {"schema": row}}}},
    }
    if exposure is not None:
        base["x-exposure"] = exposure
    return {
        f"/v1/{name}": base,
        f"/v1/{name}/{{id}}": {
            "get": {"x-adh-replaces": [f"GET /content/{name}/{{id}}"]},
            "post": {"x-adh-replaces": [f"PUT /content/{name}/{{id}}"],
                     "requestBody": {"content": {"application/json": {"schema": row}}}},
            "delete": {"x-adh-replaces": [f"DELETE /content/{name}/{{id}}"]},
        },
    }


def test_legacy_spec_is_not_loaded_when_v1_has_every_tier():
    def stale():
        raise AssertionError("legacy spec loaded although /v1 carries the tier")

    (table,) = gen.find_tables(_tiered_paths("owner"), load_legacy=stale)
    assert table["exposure"] == "owner"


def test_legacy_spec_is_loaded_once_for_an_untiered_table():
    calls = []

    def legacy():
        calls.append(1)
        return {"paths": {f"/content/{n}": {"x-exposure": "catalog"} for n in ("things", "others")}}

    paths = {**_tiered_paths(None), **_tiered_paths(None, "others")}
    tables = gen.find_tables(paths, load_legacy=legacy)
    assert len(tables) == 2
    assert calls == [1]
    assert all(t["exposure"] == "catalog" for t in tables)


if __name__ == "__main__":
    # `pnpm test` runs this file with plain python (pytest is not in the toolchain).
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            fn()
            print(f"ok  {name}")
