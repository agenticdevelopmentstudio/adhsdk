#!/usr/bin/env python3
"""Generate src/schema.ts from adh's `/v1` OpenAPI spec, via openapi-typescript.

The input is `openapi.v1.json` (adhbackend `src/adh/openapi.v1.json`, or the live
https://api.agenticdeveloperhub.com/v1/openapi.json); see `_spec_input.py`.

A thin wrapper, not a reimplementation of openapi-typescript's CLI — its only
job is accepting the spec the same way the other two generators in this
directory do (positional argument first, `ADH_OPENAPI_SPEC` as fallback, a
leading `--` stripped), so all three `gen*` package.json scripts share one
calling convention.

Before this existed, `gen` was
`openapi-typescript "${ADH_OPENAPI_SPEC:?…}" -o src/schema.ts` — env-var
only, so `pnpm --filter @adh-sdk/adh-api-types gen -- <spec>` (the
form `gen:crud-metadata` and `gen:api-endpoints` already accept) expanded to
`openapi-typescript "" -o src/schema.ts -- <spec>` and died on the `:?`
guard.
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

from _spec_input import resolve_spec
from _stable_output import keeping_mtime_if_unchanged

PACKAGE_DIR = Path(__file__).resolve().parents[1]
OUT_PATH = PACKAGE_DIR / "src" / "schema.ts"
# pnpm scripts run with node_modules/.bin on PATH, but this file may also be
# invoked directly (`python3 tools/gen_schema.py`) outside that context —
# resolve the binary explicitly so both work the same way.
OPENAPI_TYPESCRIPT = PACKAGE_DIR / "node_modules" / ".bin" / "openapi-typescript"


def nullable_refs_as_unions(node) -> int:
    """Rewrite every `{"$ref": X, "nullable": true, ...}` as
    `{"anyOf": [{"$ref": X}, {"type": "null"}], ...}`, in place.

    The /v1 spec is OpenAPI 3.1, where a `$ref`'s sibling `nullable` means nothing,
    and openapi-typescript drops it: `Site.address`, which the backend sends as null
    when the site's workspace owner has no slug, came out non-null. The union is the
    3.1 way to say the same thing, and openapi-typescript types it `X | null`.
    Other siblings (`description`) stay on the outer schema. Returns the count."""
    rewritten = 0
    if isinstance(node, dict):
        if "$ref" in node and node.get("nullable") is True:
            ref = node.pop("$ref")
            del node["nullable"]
            node["anyOf"] = [{"$ref": ref}, {"type": "null"}]
            rewritten += 1
        for value in node.values():
            rewritten += nullable_refs_as_unions(value)
    elif isinstance(node, list):
        for value in node:
            rewritten += nullable_refs_as_unions(value)
    return rewritten


def main() -> None:
    spec = resolve_spec()
    document = json.loads(spec.read_text())
    nullable_refs_as_unions(document)
    binary = str(OPENAPI_TYPESCRIPT) if OPENAPI_TYPESCRIPT.is_file() else "openapi-typescript"
    with tempfile.TemporaryDirectory(prefix="adh-openapi-") as scratch:
        # openapi-typescript reads the rewritten copy; the tracked spec is untouched.
        rewritten = Path(scratch) / "openapi.v1.json"
        rewritten.write_text(json.dumps(document))
        with keeping_mtime_if_unchanged(OUT_PATH):
            result = subprocess.run(
                [binary, str(rewritten), "-o", str(OUT_PATH)],
                cwd=PACKAGE_DIR,
            )
    sys.exit(result.returncode)


if __name__ == "__main__":
    main()
