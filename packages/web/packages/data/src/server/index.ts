// @adh-sdk/data/server: what a SERVER component may import from the data package.
//
// No "use client" module is reachable from here, directly or through any chain of value imports;
// `tools/check_boundaries.py` fails the lint if one ever is. Types are fine (they are erased).

export {
  fetchWorkspaceBootstrapWire,
  isWorkspaceBootstrapWire,
  type FetchWorkspaceBootstrapWireOptions,
} from "./workspace-bootstrap";
export type { WorkspaceBootstrapWire, WorkspaceBootstrapRowWire } from "../workspace-bootstrap";
