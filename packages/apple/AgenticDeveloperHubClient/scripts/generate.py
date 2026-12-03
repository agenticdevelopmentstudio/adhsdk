#!/usr/bin/env python3
"""Regenerate the typed OpenAPI clients into Sources/Generated/ and AuthSources/Generated/.

Run by hand, before the first build of a checkout and after the spec changes. The
generated output is gitignored and never committed (adhsdk is a submodule of many
repos, and committed generated code fills every developer's disk); it is NOT
produced by a per-build SwiftPM plugin either, because those are unreliable inside
an XcodeGen .xcodeproj. This script:

  1. Ensures a pinned checkout of apple/swift-openapi-generator under .tooling/
     (cloned on demand; .tooling/ is gitignored).
  2. Writes a generator-ready copy of the spec to .tooling/openapi.v1.generator.json
     (see merge_nullable_scalar_unions and loosen_strict_allof_parts) and
     runs the generator against it once per target, emitting
     Client.swift + Types.swift for each:
       - openapi-generator-config.yaml      -> Sources/Generated/
         (AgenticDeveloperHubClient: the whole API)
       - openapi-generator-auth-config.yaml -> AuthSources/Generated/
         (AgenticDeveloperHubAuth: only the sign-in/session paths)
  3. Renames the auth target's client to HubAuthClient (file and struct), so
     the full client's `Client` never collides with it where both are visible.

Pass --spec <path> to generate from a freshly-dumped local spec (the parent
orchestrator uses this). The spec is copied over the tracked openapi.v1.json first,
refreshing the committed spec snapshot (the input, which is committed; the output
is not).

Refresh the spec snapshot from the live backend:
    python3 scripts/generate.py --refresh-spec

Usage:
    python3 scripts/generate.py [--spec <path>] [--refresh-spec]
"""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path

GENERATOR_REPO = "https://github.com/apple/swift-openapi-generator"
GENERATOR_VERSION = "1.12.2"
# The client is generated from the Stripe-style /v1 API, whose spec the backend's
# gateway serves at GET /v1/openapi.json on the API host
# (https://api.agenticdeveloperhub.com — see DaemonContract.backendURL).
SPEC_URL = "https://api.agenticdeveloperhub.com/v1/openapi.json"

ROOT = Path(__file__).resolve().parent.parent
TOOLING = ROOT / ".tooling" / "swift-openapi-generator"
# The merged copy of the spec the generator reads (see merge_nullable_scalar_unions).
# Kept under the gitignored .tooling/ so a generator error's path still exists.
GENERATOR_SPEC = ROOT / ".tooling" / "openapi.v1.generator.json"
# The one tracked copy of the /v1 spec, shared with the web generators, lives in the
# web workspace (packages/web/packages/adh-api-types/) so web library packages never
# reach outside it; this script reads and refreshes that file.
SPEC = ROOT.parent.parent / "web" / "packages" / "adh-api-types" / "openapi.v1.json"
# The auth target's generated `Client`, renamed so it cannot shadow or collide
# with the full client's `Client` in a module that sees both.
AUTH_CLIENT_NAME = "HubAuthClient"

# (config, output directory) per target. The auth target's config filters the
# spec down to the sign-in/session paths; the full target takes everything.
TARGETS = (
    (ROOT / "openapi-generator-config.yaml", ROOT / "Sources" / "Generated"),
    (ROOT / "openapi-generator-auth-config.yaml", ROOT / "AuthSources" / "Generated"),
)


def run(cmd: list[str], cwd: Path | None = None) -> None:
    print(f"$ {' '.join(cmd)}")
    subprocess.run(cmd, cwd=cwd, check=True)


def refresh_spec() -> None:
    print(f"Fetching {SPEC_URL} -> {SPEC}")
    with urllib.request.urlopen(SPEC_URL, timeout=30) as resp:
        SPEC.write_bytes(resp.read())
    print(f"  wrote {SPEC.stat().st_size} bytes")


def ensure_generator() -> None:
    """Clone the pinned generator if absent; otherwise pin it to the tag."""
    if not TOOLING.exists():
        TOOLING.parent.mkdir(parents=True, exist_ok=True)
        run([
            "git", "clone", "--depth", "1",
            "--branch", GENERATOR_VERSION,
            GENERATOR_REPO, str(TOOLING),
        ])
        return
    # Already cloned — make sure it's at the pinned tag.
    describe = subprocess.run(
        ["git", "describe", "--tags", "--exact-match"],
        cwd=TOOLING, capture_output=True, text=True,
    )
    if describe.stdout.strip() != GENERATOR_VERSION:
        run(["git", "fetch", "--depth", "1", "origin", "tag", GENERATOR_VERSION], cwd=TOOLING)
        run(["git", "checkout", GENERATOR_VERSION], cwd=TOOLING)


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--spec",
        help="path to an OpenAPI spec to generate from; refreshes the committed "
             "openapi.v1.json snapshot. Omit to use the existing snapshot.",
    )
    parser.add_argument(
        "--refresh-spec", action="store_true",
        help="re-download openapi.v1.json from the live backend before generating",
    )
    return parser.parse_args(argv)


def resolve_spec(args) -> Path:
    """Decide which spec to generate from and ensure SPEC holds it."""
    if args.spec:
        # The merge reads the spec as JSON, so reject anything else before it
        # replaces the tracked snapshot rather than after.
        try:
            json.loads(Path(args.spec).read_text())
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
            sys.exit(f"--spec {args.spec} is not a readable JSON OpenAPI spec ({error}); "
                     f"{SPEC} is unchanged.")
        shutil.copyfile(args.spec, SPEC)
    elif args.refresh_spec:
        refresh_spec()
    if not SPEC.exists():
        sys.exit(f"Missing spec snapshot {SPEC}. Pass --spec or --refresh-spec.")
    return SPEC


SCALAR_TYPES = {"string", "number", "integer", "boolean", "null"}


def is_null_member(member):
    """Whether a union member is the null schema, with or without annotations."""
    return isinstance(member, dict) and member.get("type") == "null"


def pointer_token(name) -> str:
    """`name` escaped as one JSON pointer reference token (RFC 6901)."""
    return str(name).replace("~", "~0").replace("/", "~1")


def member_types(member):
    """The scalar types a union member's `type` names, as a list (a member may
    give one type or a list of them), or None when it is not a plain scalar."""
    if not isinstance(member, dict):
        return None
    declared = member.get("type")
    types = declared if isinstance(declared, list) else [declared]
    if not types or not all(isinstance(t, str) and t in SCALAR_TYPES for t in types):
        return None
    return types


# Keywords that only ever constrain values of one kind: hoisted to the merged
# schema they still constrain only that kind, so they are safe to hoist from the
# one member of that kind. Integers are numbers, so integer and number are one kind.
KIND_OF_TYPE = {"string": "string", "integer": "numeric", "number": "numeric"}
KIND_KEYWORDS = {
    # `format` too: a string format (uuid, date-time) constrains only strings.
    "string": {"maxLength", "minLength", "pattern", "format"},
    "numeric": {"minimum", "maximum", "exclusiveMinimum", "exclusiveMaximum", "multipleOf"},
}
# Keywords that describe rather than constrain; hoisted when the members agree.
ANNOTATION_KEYWORDS = {"description", "title"}


def merged_scalar_union(members):
    """The one schema `{"type": [...], ...}` that accepts exactly the values of a
    union of plain scalar schemas, or None when there is none. Each type is listed
    once. A member's keyword is hoisted only when it cannot constrain another
    member: a kind-specific keyword (maxLength, minimum, ...) from the only member
    of that kind, or an annotation every member that sets it agrees on. Anything
    else (enum, const, default, a kind keyword shared by two members of one
    kind, ...) would constrain the other members too, so the merge bails."""
    typed = []
    for member in members:
        types = member_types(member)
        if types is None:
            return None
        typed.append((member, types))
    members_of_kind = {}
    for _, types in typed:
        for kind in {KIND_OF_TYPE[t] for t in types if t in KIND_OF_TYPE}:
            members_of_kind[kind] = members_of_kind.get(kind, 0) + 1

    merged = {"type": []}
    for member, types in typed:
        member_kinds = {KIND_OF_TYPE[t] for t in types if t in KIND_OF_TYPE}
        for keyword, value in member.items():
            if keyword == "type":
                merged["type"].extend(t for t in types if t not in merged["type"])
            elif keyword in ANNOTATION_KEYWORDS:
                if keyword in merged and merged[keyword] != value:
                    return None
                merged[keyword] = value
            elif any(keyword in KIND_KEYWORDS[k] and members_of_kind[k] == 1 for k in member_kinds):
                merged[keyword] = value
            else:
                return None
    return merged


ANNOTATION_OR_TYPE = ANNOTATION_KEYWORDS | {"type"}


def merged_nullable_array(members):
    """`{"type": ["array", "null"], ...}` for a two-member union of one array
    schema and null, or None when it is not one. The array keeps its own keywords
    (items, minItems, ...), which constrain only arrays; the null member may carry
    only annotations, hoisted when the array does not set them differently.
    swift-openapi-generator 1.12.2 drops a property typed `anyOf [array, null]`
    (MemoryObject.semantic_embedding), and a strict object then refuses its key;
    a type list with null is an optional array."""
    if len(members) != 2:
        return None
    nulls = [m for m in members if is_null_member(m)]
    arrays = [m for m in members if isinstance(m, dict) and m.get("type") == "array"]
    if len(nulls) != 1 or len(arrays) != 1 or not set(nulls[0]) <= ANNOTATION_OR_TYPE:
        return None
    merged = {**arrays[0], "type": ["array", "null"]}
    for keyword, value in nulls[0].items():
        if keyword == "type":
            continue
        if keyword in merged and merged[keyword] != value:
            return None
        merged[keyword] = value
    return merged


def is_plain_typed(member):
    """Whether a union member is a plain typed schema other than an object: no
    `$ref`, no nested union or allOf. The generator gets such a member wrong in a
    two-member union with null; a `$ref` or an object with null it makes optional."""
    return (
        isinstance(member, dict)
        and "type" in member
        and member.get("type") != "object"
        and not any(k in member for k in ("$ref", "anyOf", "oneOf", "allOf"))
    )


def member_types_overlap(members):
    """Whether one value could match two of these plain scalar members: two of
    them name the same type, or one names integer and another number (every
    integer is a number)."""
    seen = set()
    for member in members:
        kinds = {"number" if t == "integer" else t for t in member_types(member)}
        if kinds & seen:
            return True
        seen |= kinds
    return False


def nullable_ref_union(members):
    """The members without their null, for an expandable id: a union of three
    or more members with one null member and a `$ref` that cannot merge into a
    type list (`anyOf: [id, {$ref}, null]`). None when it is not one, or when
    dropping the null would change what it accepts (another member accepts
    null itself). The caller marks the union `nullable`: swift-openapi-generator
    1.12.2 drops the property for the 3.1 shape, and for `[anyOf[id, ref],
    null]` too, but OpenAPIKit reads a nullable union as an optional, which is
    exactly this union."""
    nulls = [m for m in members if is_null_member(m)]
    rest = [m for m in members if not is_null_member(m)]
    if len(nulls) != 1 or len(rest) < 2 or not any(isinstance(m, dict) and "$ref" in m for m in rest):
        return None
    for member in rest:
        declared = member.get("type") if isinstance(member, dict) else None
        if declared == "null" or (isinstance(declared, list) and "null" in declared):
            return None
    return rest


def optional_expandable_properties(node, path="#"):
    """Make each property of `node` that is an expandable id with null (see
    nullable_ref_union) an optional property of the union without its null:
    the null member is dropped and the name taken out of `required`.
    swift-openapi-generator 1.12.2 silently drops a required property whose
    union is nullable (Workspace.default_ecosystem_id), but makes an optional
    property `T?`, and its decoder reads a JSON null as nil, so the same
    values decode.

    Only a response-side expandable id is rewritten: a property named `*_id`
    (expand[] swaps only ids), outside any requestBody (`path` is node's JSON
    pointer). On the request side an optional's nil is encoded by leaving the
    key out, so a null that means "clear it" would never be sent.
    Returns the number of properties rewritten."""
    properties = node.get("properties")
    if not isinstance(properties, dict) or "/requestBody/" in f"{path}/":
        return 0
    rewritten = 0
    required = node.get("required")
    for name, schema in properties.items():
        if not isinstance(schema, dict) or not str(name).endswith("_id"):
            continue
        for key in ("anyOf", "oneOf"):
            members = schema.get(key)
            if not (isinstance(members, list) and len(members) > 2):
                continue
            if merged_scalar_union(members) is not None:
                continue
            rest = nullable_ref_union(members)
            if rest is None:
                continue
            schema[key] = rest
            if isinstance(required, list) and name in required:
                required.remove(name)
            rewritten += 1
    return rewritten


def merge_nullable_scalar_unions(node, unmerged=None, path="#"):
    """Rewrite every anyOf of two or more plain scalar members, one of them
    {"type": "null"}, as a single schema whose `type` lists them all. A oneOf is
    rewritten the same way only when no value can match two of its members, since
    a type list cannot say "exactly one".

    swift-openapi-generator 1.12.2 gets every such union wrong. In a union of
    three or more it drops the null member's type while still declaring a
    property of it (`ValueNPayload`), so Types.swift does not compile
    (SiteDocument's table rows and list items, whose values are string, number,
    boolean or null). A two-member `anyOf: [string, null]` loses its null: the
    property becomes a non-optional `String` that a null fails to decode
    (Campaign.created_by), and inside an allOf part the property is dropped
    altogether, so a strict object refuses the key it no longer knows
    (EcosystemObject's owner_kind, dedicated_db_connection_id, namespace_id and
    parent_id). A type list accepts exactly the same values, and the generator
    handles it (`type: [string, null]` is `String?`; a wider list becomes
    OpenAPIValueContainer). A union of three or more the merge cannot express is
    left as it is, and its JSON pointer is appended to `unmerged` (when given) so
    the caller can warn that the generator will likely still fail on it, unless
    it is an expandable id (see nullable_ref_union): as an object's property
    it becomes optional (see optional_expandable_properties), and anywhere
    else its null member becomes `nullable`. A two-member union of an array and
    null becomes a type list too (see merged_nullable_array). A two-member union
    of a `$ref`, an object or a nested union with null is left alone without a
    warning: the generator makes that an optional. Any other two-member union
    the merge cannot express (a string with an enum and null, say) is left as it
    is and reported in `unmerged`. A null member is any member whose `type` is
    "null", whatever else it carries.
    Returns the number of unions rewritten.
    """
    rewritten = 0
    if isinstance(node, dict):
        rewritten += optional_expandable_properties(node, path)
        for key in ("anyOf", "oneOf"):
            members = node.get(key)
            if not (isinstance(members, list) and len(members) >= 2 and any(is_null_member(m) for m in members)):
                continue
            merged = merged_scalar_union(members)
            overlap = merged is not None and key == "oneOf" and member_types_overlap(members)
            if merged is None:
                merged = merged_nullable_array(members)
            if (
                merged is None
                or any(k in node and node[k] != v for k, v in merged.items())
                or overlap
            ):
                rest = nullable_ref_union(members) if len(members) > 2 else None
                if rest is not None:
                    node[key] = rest
                    node["nullable"] = True
                    rewritten += 1
                elif unmerged is not None and (
                    len(members) > 2 or all(is_null_member(m) or is_plain_typed(m) for m in members)
                ):
                    unmerged.append(f"{path}/{key}")
                continue
            del node[key]
            node.update(merged)
            rewritten += 1
        for name, value in node.items():
            rewritten += merge_nullable_scalar_unions(value, unmerged, f"{path}/{pointer_token(name)}")
    elif isinstance(node, list):
        for index, value in enumerate(node):
            rewritten += merge_nullable_scalar_unions(value, unmerged, f"{path}/{index}")
    return rewritten


def loosen_strict_allof_parts(document) -> int:
    """Drop `additionalProperties: false` from every part of every allOf of two or
    more parts, inline or a component schema a part `$ref`s.

    swift-openapi-generator 1.12.2 decodes each allOf part from the same decoder,
    and a strict part calls `ensureNoAdditionalProperties` with only its own keys,
    so it refuses every key another part declares: an expanded EcosystemObject
    carrying `auth_settings` or `client_auth` (its second part) fails to decode,
    and so does a ProductSite response carrying the allOf's `object`. A client
    decoder that accepts unknown keys reads every value the strict one did.
    Returns the number of schemas loosened."""
    schemas = document.get("components", {}).get("schemas", {}) if isinstance(document, dict) else {}
    strict = []

    def collect(node):
        if isinstance(node, dict):
            parts = node.get("allOf")
            if isinstance(parts, list) and len(parts) > 1:
                for part in parts:
                    if not isinstance(part, dict):
                        continue
                    ref = part.get("$ref")
                    if isinstance(ref, str) and ref.startswith("#/components/schemas/"):
                        part = schemas.get(ref.rsplit("/", 1)[-1])
                    if isinstance(part, dict) and part.get("additionalProperties") is False:
                        strict.append(part)
            for value in node.values():
                collect(value)
        elif isinstance(node, list):
            for value in node:
                collect(value)

    collect(document)
    loosened = 0
    for part in strict:
        if part.get("additionalProperties") is False:
            del part["additionalProperties"]
            loosened += 1
    return loosened


def generator_spec(spec: Path, out: Path = GENERATOR_SPEC) -> Path:
    """Write the copy of `spec` the generator reads to `out`; the tracked spec is
    untouched. The copy is kept after the run, so a generator error naming it
    can be looked at."""
    document = json.loads(spec.read_text())
    unmerged = []
    count = merge_nullable_scalar_unions(document, unmerged)
    for pointer in unmerged:
        print(
            f"warning: {pointer} is a union with a null member that could not be "
            "merged; swift-openapi-generator may drop its null or its property, or "
            "emit a type that does not compile for it",
            file=sys.stderr,
        )
    loosened = loosen_strict_allof_parts(document)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(document))
    print(f"Generator spec {out} ({count} nullable unions rewritten, "
          f"{loosened} strict allOf parts loosened)")
    return out


def generate(spec: Path, config: Path, output: Path) -> None:
    output.mkdir(parents=True, exist_ok=True)
    run([
        "swift", "run",
        "--package-path", str(TOOLING),
        "swift-openapi-generator", "generate",
        str(spec),
        "--config", str(config),
        "--output-directory", str(output),
    ])
    print(f"\nGenerated sources in {output}:")
    for f in sorted(output.glob("*.swift")):
        print(f"  {f.name}  ({f.stat().st_size:,} bytes)")


def rename_auth_client(output: Path) -> None:
    """Rename the auth target's Client.swift / `struct Client` to HubAuthClient."""
    generated = output / "Client.swift"
    renamed = output / f"{AUTH_CLIENT_NAME}.swift"
    text = generated.read_text()
    declaration = "public struct Client: APIProtocol {"
    count = text.count(declaration)
    if count != 1:
        sys.exit(f"{generated}: expected exactly one `{declaration}`, found {count}")
    renamed.write_text(text.replace(declaration, f"public struct {AUTH_CLIENT_NAME}: APIProtocol {{"))
    generated.unlink()
    print(f"  renamed Client.swift -> {renamed.name}")


def main() -> None:
    args = parse_args()
    resolve_spec(args)
    ensure_generator()
    spec = generator_spec(SPEC)
    for config, output in TARGETS:
        generate(spec, config, output)
    rename_auth_client(TARGETS[1][1])


if __name__ == "__main__":
    main()
