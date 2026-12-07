// The two fixed ecosystems the console names by id. Their UUIDs are fixed infra (adhbackend
// src/adh/src/lib/ecosystem.ts HUB_ECOSYSTEM_ID and OPERATOR_ECOSYSTEM_ID), copied here because
// the backend's constants are not importable from the frontend. Kept in a module with no imports
// so a pane that only needs an id does not pull in the admin hooks.

/** Ecosystem zero: the hub's own ecosystem (`com.agenticdeveloperhub`). */
export const HUB_ECOSYSTEM_ID = "00000000-0000-4000-8000-00000000a001";

/** The Operators ecosystem: the operator realm the admin site signs in through. Its OAuth clients
 *  are the admin site's, and its feature flags are the admin site's own, apart from the hub's. */
export const OPERATOR_ECOSYSTEM_ID = "00000000-0000-4000-8000-00000000a002";
