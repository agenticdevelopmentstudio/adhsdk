// @adh-sdk/adh-admin — the admin console's panes and rail. The admin site
// (admin.agenticdeveloperhub) is their one host: the hub's /admin workspace is gone and its path
// redirects there.

// The topic list. Also published on its own as `./topics`, which is what a caller that needs only
// the names should import — this barrel carries every pane.
// A topic's `id` names up to two rows of ADMIN_TOPICS (one per workspace), so a row is found by its
// address with adminTopicOfPath, never by id alone.
export { ADMIN_TOPICS, HUB_CONFIG_SUBTOPICS, adminTopicOfPath, isAdminActionTopic } from "./adminTopics";
export type {
  AdminActionTopic,
  AdminPageTopic,
  AdminSplitTopicId,
  AdminTopic,
  AdminTopicId,
  HubConfigSubtopicId,
} from "./adminTopics";
// ADMIN_PANES has no entry for Sign out (an action row: the host runs its own logout) nor for
// the three topics split between two workspaces (ADMIN_SPLIT_PANES holds a pane per workspace for
// each), so a row's pane is read with adminPaneOf, which answers for every row.
export {
  ADMIN_PANES,
  ADMIN_SPLIT_PANES,
  CUSTOMER_DATA_PANES,
  HUB_CONFIG_PANES,
  adminPaneOf,
} from "./adminPanes";
export type { AdminPaneTopicId } from "./adminPanes";

// The query scope every pane reads through — the toolkit's client with the admin freshness pinned.
// Also published on its own as `./query`, for a host layout that wraps panes it does not import.
export { AdminQueryProvider, ADMIN_STALE_TIME } from "./AdminQueryProvider";

// Every pane, standalone — each of the admin site's app/(admin)/<workspace>/<topic>/page.tsx
// mounts imports its own pane directly rather than going through ADMIN_PANES, since a page.tsx's default export
// must be that one component, named, not a map lookup.
export { AiNodesPane } from "./panes/AiNodesPane";
export { AuditPane } from "./panes/AuditPane";
// Authentication, Feature Flags and Server Bags are each one pane told its side; a page mounts the
// Admin… or Hub… export, which pins it.
export {
  AdminAuthenticationPane,
  AuthenticationPane,
  HubAuthenticationPane,
} from "./panes/AuthenticationPane";
export { ADMIN_CONSOLE_CLIENT_SLUG } from "./adminTopics";
export type { AuthSide } from "./api/auth-config";
export type { BagStore, FlagScope } from "./api/admin";
export { BreakdownPane } from "./panes/BreakdownPane";
export { CostsPane } from "./panes/CostsPane";
export {
  CustomerDataAccessPane,
  CustomerDataEmergencyPane,
  CustomerDataHistoryPane,
  CustomerDataRequestsPane,
} from "./panes/CustomerDataAccessPane";
export {
  AdminFeatureFlagsPane,
  FeatureFlagsPane,
  FlagDialog,
  HubFeatureFlagsPane,
} from "./panes/FeatureFlagsPane";
export { FeedbackPane, FeedbackDialog } from "./panes/FeedbackPane";
export { HubConfigGroupPane, HubConfigPane, HubSettingDialog } from "./panes/HubConfigPane";
export { InvitationsPane } from "./panes/InvitationsPane";
export { LlmProvidersPane } from "./panes/LlmProvidersPane";
export { MessagingPane } from "./panes/MessagingPane";
export { OperatorAccessPane } from "./panes/OperatorAccessPane";
export { OperatorsPane } from "./panes/OperatorsPane";
export { ProcessingConfigsPane } from "./panes/ProcessingConfigsPane";
export { ReservedIdentifiersPane } from "./panes/ReservedIdentifiersPane";
export { SecurityPane } from "./panes/SecurityPane";
export {
  AdminServerBagsPane,
  BagDialog,
  HubServerBagsPane,
  ServerBagsPane,
} from "./panes/ServerBagsPane";
export { SettingsPane } from "./panes/SettingsPane";
// Sync Tables is no longer a topic (no workspace lists it), but the admin site still serves
// its page at /sync, so the pane stays exported.
export { SyncPane } from "./panes/SyncPane";
export { UsageOverviewPane } from "./panes/UsageOverviewPane";
export { UsagePane, TierDialog } from "./panes/UsagePane";
export { UsersPane } from "./panes/UsersPane";
