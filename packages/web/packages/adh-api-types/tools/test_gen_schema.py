"""Tests for `gen_schema.nullable_refs_as_unions`, the rewrite gen_schema.py applies to
the copy of the spec openapi-typescript reads.

Stdlib-only and self-executing (`python3 tools/test_gen_schema.py`, exit 0 = pass),
like `test_stable_output.py`, because this package's `test` script runs it and pytest
is not installed on that path.
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_schema import nullable_refs_as_unions  # noqa: E402

SITE_ADDRESS = "#/components/schemas/SiteAddress"


class NullableRefsAsUnions(unittest.TestCase):
    def test_a_nullable_ref_becomes_a_union_with_null(self) -> None:
        site = {"properties": {"address": {"$ref": SITE_ADDRESS, "nullable": True, "description": "d"}}}

        self.assertEqual(nullable_refs_as_unions(site), 1)
        self.assertEqual(
            site["properties"]["address"],
            {"description": "d", "anyOf": [{"$ref": SITE_ADDRESS}, {"type": "null"}]},
        )

    def test_a_ref_that_is_not_nullable_is_left_alone(self) -> None:
        document = {
            "plain": {"$ref": SITE_ADDRESS},
            "not_nullable": {"$ref": SITE_ADDRESS, "nullable": False},
            "scalar": {"type": "string", "nullable": True},
        }
        before = repr(document)

        self.assertEqual(nullable_refs_as_unions(document), 0)
        self.assertEqual(repr(document), before)

    def test_nullable_refs_are_found_in_lists_and_nested_schemas(self) -> None:
        document = {"allOf": [{"properties": {"draft": {"$ref": "#/X", "nullable": True}}}],
                    "items": {"$ref": "#/Y", "nullable": True}}

        self.assertEqual(nullable_refs_as_unions(document), 2)
        self.assertEqual(document["items"], {"anyOf": [{"$ref": "#/Y"}, {"type": "null"}]})


if __name__ == "__main__":
    unittest.main()
