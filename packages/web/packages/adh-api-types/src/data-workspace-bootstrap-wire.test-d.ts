// The drift gate for `@adh-sdk/data`'s workspace bootstrap — the same arrangement, for the same
// reason, as ./data-workspace-wire.test-d.ts and ./data-profile-wire.test-d.ts (read the latter's
// header first). `data` types `WorkspaceBootstrapWire` by hand because `tools/check_boundaries.py`
// refuses the import that would let it derive the body from ./schema.ts. A backend rename there
// regenerates ./schema.ts, every consumer still compiles, and a workspace page seeds its caches
// with `undefined`. So the measuring happens here, pointing the sanctioned way.
//
// The body is measured as `data` READS it. `toWorkspaceBootstrap` reads the snake_case body raw
// (features through `toProvisionedFeature`, the catalog through `toCatalogFeature`), so the body
// is compared raw; the two workspace-row fields go through `fromV1`, so those rows go through
// `FromV1` (the type of that mapping) and are compared with the camelCase row the client sees.
//
// Like the other `data` gates, this reads `data`'s BUILT `dist/*.d.ts` (fail-closed: an unbuilt
// `data` fails to resolve) and the spec straight from ./schema.ts. Run by `tsc --noEmit`, not
// vitest.
import type { SuccessBody } from "./index";
import type {
  FromV1,
  V1Id,
  WorkspaceBootstrapRow,
  WorkspaceBootstrapRowRead,
  WorkspaceBootstrapWire,
  WorkspaceType,
} from "@adh-sdk/data";

// ── assertion utilities (same set as ./index.test-d.ts) ──────────────────────────────────
type Expect<T extends true> = T;
type Equal<A, B> =
  (<T>() => T extends A ? 1 : 2) extends <T>() => T extends B ? 1 : 2 ? true : false;
type Extends<A, B> = A extends B ? true : false;
type IsNever<T> = [T] extends [never] ? true : false;
type IsAny<T> = 0 extends 1 & T ? true : false;
/** A type with intersections flattened, so two structurally identical shapes compare `Equal`. */
type Flat<T> = { [K in keyof T]: T[K] };
/** The row's two expandable ids, which the mapping collapses with `v1Id`. */
type EcosystemIds = "defaultEcosystemId" | "hubEcosystemId";

// ── what the backend actually declares ───────────────────────────────────────────────────
type WireBootstrap = SuccessBody<"/v1/workspaces/{id}/bootstrap", "get">;
// The rows as `fromV1` hands them to `data`: the asked-for workspace and each one in the list.
type ReadWorkspace = FromV1<WireBootstrap["workspace"]>;
type ReadListWorkspace = FromV1<WireBootstrap["workspaces"][number]>;

// Exported so every assertion is referenced and none can be dead-stripped.
export type Checks = [
  // ── FAIL TO CHECK ───────────────────────────────────────────────────────────────────
  // A mistyped path resolves to `never`, which satisfies every check below; `any` likewise.
  Expect<Equal<IsNever<WireBootstrap>, false>>,
  Expect<Equal<IsAny<WireBootstrap>, false>>,
  Expect<Equal<IsNever<ReadWorkspace>, false>>,
  Expect<Equal<IsNever<ReadListWorkspace>, false>>,
  Expect<Equal<IsNever<NonNullable<WireBootstrap["features"]>[number]>, false>>,
  Expect<Equal<IsNever<WireBootstrap["catalog"][number]>, false>>,

  // ── READ SIDE ───────────────────────────────────────────────────────────────────────
  // Every body the backend sends satisfies the transcription: a renamed, removed or retyped
  // field anywhere in it (the rows, prefs, the default ecosystem, a feature, an unavailable
  // feature, a catalog entry) stops it being assignable. One way only, as in the profile gate:
  // a field the client does not read cannot come out `undefined` anywhere.
  Expect<Extends<WireBootstrap, WorkspaceBootstrapWire>>,

  // ── NULLS ───────────────────────────────────────────────────────────────────────────
  // The check above runs one way, so a spec that lost a null would still satisfy it. These pin
  // the null on both sides for every field the endpoint can send null in: the spec declares it
  // (`anyOf [$ref, null]` for `default_ecosystem`; a `$ref` with a sibling `nullable: true` is
  // dropped by an OpenAPI 3.1 generator) and the transcription accepts it.
  Expect<Extends<null, WireBootstrap["default_ecosystem"]>>,
  Expect<Extends<null, WorkspaceBootstrapWire["default_ecosystem"]>>,
  Expect<Extends<null, WireBootstrap["features"]>>,
  Expect<Extends<null, WorkspaceBootstrapWire["features"]>>,
  Expect<Extends<null, WireBootstrap["unavailable_features"]>>,
  Expect<Extends<null, WorkspaceBootstrapWire["unavailable_features"]>>,
  Expect<Extends<null, WireBootstrap["hub_ecosystem_id"]>>,
  Expect<Extends<null, WorkspaceBootstrapWire["hub_ecosystem_id"]>>,
  // The row's two ecosystem ids (`anyOf [string, EcosystemObject, null]` on the `Workspace` schema).
  Expect<Extends<null, WireBootstrap["workspace"]["default_ecosystem_id"]>>,
  Expect<Extends<null, WorkspaceBootstrapWire["workspace"]["default_ecosystem_id"]>>,
  Expect<Extends<null, WireBootstrap["workspace"]["hub_ecosystem_id"]>>,
  Expect<Extends<null, WorkspaceBootstrapWire["workspace"]["hub_ecosystem_id"]>>,

  // The rows as read: the `/v1/workspaces` row plus the two ecosystem ids, camelCased. The spec
  // types each id expandable (`anyOf [id, EcosystemObject, null]`), so `fromV1` hands the mapping
  // `WorkspaceBootstrapRowRead`, the ids still a `V1Id`; `v1Id` collapses them to the id in
  // `WorkspaceBootstrapRow`. Measure against what the mapping receives, then pin that the two
  // differ in nothing but those ids, so the camelCase row cannot drift behind the widening.
  Expect<Extends<ReadWorkspace, WorkspaceBootstrapRowRead>>,
  Expect<Extends<ReadListWorkspace, WorkspaceBootstrapRowRead>>,
  Expect<
    Equal<
      Flat<Omit<WorkspaceBootstrapRowRead, EcosystemIds>>,
      Flat<Omit<WorkspaceBootstrapRow, EcosystemIds>>
    >
  >,
  Expect<Equal<Exclude<keyof WorkspaceBootstrapRowRead, keyof WorkspaceBootstrapRow>, never>>,
  Expect<Equal<Exclude<keyof WorkspaceBootstrapRow, keyof WorkspaceBootstrapRowRead>, never>>,
  Expect<Equal<WorkspaceBootstrapRowRead["defaultEcosystemId"], V1Id | null>>,
  Expect<Equal<WorkspaceBootstrapRowRead["hubEcosystemId"], V1Id | null>>,

  // `type` is pinned EXACTLY, both ways, for the reason ./data-workspace-wire.test-d.ts gives.
  Expect<Equal<ReadWorkspace["type"], WorkspaceType>>,

  // The keys the client names are all keys the backend sends: no field the backend dropped.
  Expect<Equal<Exclude<keyof WorkspaceBootstrapWire, keyof WireBootstrap>, never>>,
  Expect<Equal<Exclude<keyof WorkspaceBootstrapRow, keyof ReadWorkspace>, never>>,
  Expect<
    Equal<
      Exclude<
        keyof NonNullable<WorkspaceBootstrapWire["default_ecosystem"]>,
        keyof NonNullable<WireBootstrap["default_ecosystem"]>
      >,
      never
    >
  >,
];
