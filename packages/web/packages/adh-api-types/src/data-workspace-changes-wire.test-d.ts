// The drift gate for `@adh-sdk/data`'s workspace change stream — the same arrangement, for the same
// reason, as ./data-workspace-bootstrap-wire.test-d.ts (read ./data-profile-wire.test-d.ts's header
// first). `data` declares `WorkspaceChangesEvent` and `WORKSPACE_CHANGE_KINDS` by hand because it may
// not import this package. A kind added to or renamed in the backend's enum would regenerate
// ./schema.ts and leave the toolkit ignoring it, so the kinds are pinned EXACTLY here, both ways.
//
// Only the kinds. The spec names the ids `ecosystem_ids` (the v1 converter snake-cases schema
// properties) while the route writes `ecosystemIds` and the gateway streams SSE through unchanged;
// `data`'s parser reads both, so the ids' spelling is not pinned.
//
// Reads `data`'s BUILT `dist/*.d.ts` (fail-closed) and the spec from ./schema.ts. Run by
// `tsc --noEmit`, not vitest.
import type { components } from "./index";
import type { WorkspaceChangeKind, WorkspaceChangesEvent } from "@adh-sdk/data";

type Expect<T extends true> = T;
type Equal<A, B> =
  (<T>() => T extends A ? 1 : 2) extends <T>() => T extends B ? 1 : 2 ? true : false;
type IsNever<T> = [T] extends [never] ? true : false;
type IsAny<T> = 0 extends 1 & T ? true : false;

type WireEvent = components["schemas"]["WorkspaceChangesEvent"];
type WireKind = WireEvent["kinds"][number];

export type Checks = [
  // A mistyped schema name resolves to `never` (or `any`), which would satisfy everything below.
  Expect<Equal<IsNever<WireKind>, false>>,
  Expect<Equal<IsAny<WireKind>, false>>,
  // The six kinds plus `all`, exactly.
  Expect<Equal<WireKind, WorkspaceChangeKind | "all">>,
  Expect<Equal<WorkspaceChangesEvent["kinds"][number], WireKind>>,
];
