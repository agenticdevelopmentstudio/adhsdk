// @adh-sdk/ecosystem-config — the panes that configure an ECOSYSTEM.
//
// The package is named for the ECOSYSTEM, not for any one owner: the hub mounts these panes for a
// product's ecosystem and for a workspace's default ecosystem, and the organizations site mounts
// them for an org's. Naming it after any of those three would have made the other two look like
// exceptions.
//
// Every export below is one pane. There is no grouping component: the hub, the products feature
// and the organizations feature each arrange the rows they want on their own rail, so a
// `ConfigurationGroup` here would be a fourth arrangement with no host.
//
// A host holding a WORKSPACE rather than an ecosystem id wraps its pane in `EcosystemConfigGate`,
// which resolves the workspace's default ecosystem and explains itself when it can't.
export { EcosystemConfigGate } from "./EcosystemConfigGate";

export { BillingPane } from "./BillingPane";
export { ClientAuthSettingsPane, ECOSYSTEM_CLIENT_AUTH_KEY } from "./ClientAuthSettingsPane";
export { SignInSettingsPane, SIGN_IN_SETTINGS_KEY } from "./SignInSettingsPane";
export {
  ApplicationClientAuthSection,
  useApplicationClientAuth,
  type ApplicationClientAuthState,
} from "./ApplicationClientAuthSection";
export { ClientAuthPolicyFields, LoginRegistrationFields, SettingRow } from "./ClientAuthFields";
export { FeatureFlagsPane, FlagDialog } from "./FeatureFlagsPane";
export { ServerBagsPane, BagDialog } from "./ServerBagsPane";
export { StorageTokensPanel } from "./StorageTokensPanel";
export { SyncTablesPane, SyncTablesEditor } from "./SyncTablesPane";
// An owner-made ecosystem's product roles: the Teams roles editor on the ecosystem target, plus
// who holds each role.
export { ProductRolesPane } from "./ProductRolesPane";
export { SignupListPane } from "./SignupListPane";
export { SetsPane } from "./SetsPane";
// Who is editing through those three: a manager in the hub, or a product admin on the product's
// own admin site (phase 6), which mounts the same panes.
export type { PaneCaller } from "./pane-caller";
// The hub's Product site pane (product sites phase 5): the product's address, its handle, the
// switch for its /admin console, its admins; and the totals it and the console share.
export { ProductSitePane } from "./ProductSitePane";
export { ProductTotalsPane } from "./ProductTotalsPane";
// The idle warmers for each topic's first read, built on the same definitions the panes read. Each
// warms the default ecosystem's product site first (the hub's topic gate reads it), and
// `warmProductSite` alone is the Product site topic's warmer — and the first step of any other
// package's topic warmer.
export {
  warmProductSite,
  warmFeatureFlags,
  warmServerBags,
  warmSync,
  warmClientAuth,
} from "./first-read";
export {
  useSyncTables,
  useSetSyncOverride,
  useClearSyncOverride,
  syncTablesKey,
  type SyncCatalogWrite,
} from "./sync-tables-hooks";

// No help-text export. The sentences these panes show live in adh's site-config content package —
// the product's VOCABULARY tier, which a portable package may not import (tools/check_boundaries.py).
// The host passes its own lookup in as `ConfigurationGroup`'s `helpFor`, and each pane already
// takes its blurb as a `help` prop.
