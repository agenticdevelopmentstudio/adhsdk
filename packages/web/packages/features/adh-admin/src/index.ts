// @adh-sdk/adh-admin — the admin console's panes and rail. The admin site
// (admin.agenticdeveloperhub) is their one host: the hub's /admin workspace is gone and its path
// redirects there.

// The topic list. Also published on its own as `./topics`, which is what a caller that needs only
// the names should import — this barrel carries every pane.
// A topic's `id` names up to three rows of ADMIN_TOPICS (one per workspace), so a row is found by
// its address with adminTopicOfPath, never by id alone.
export {
  ADMIN_SETTINGS_SUBTOPICS,
  ADMIN_TOPICS,
  HUB_AI_SUBTOPICS,
  HUB_CONFIG_SUBTOPICS,
  HUB_SETTINGS_SUBTOPICS,
  adminTopicOfPath,
} from "./adminTopics";
export type {
  AdminPageTopic,
  AdminSettingsSubtopicId,
  AdminSplitTopicId,
  AdminTopic,
  AdminTopicId,
  HubAiSubtopicId,
  HubConfigSubtopicId,
  HubSettingsSubtopicId,
} from "./adminTopics";
// ADMIN_PANES has no entry for Settings, the topic in all three workspaces (ADMIN_SPLIT_PANES
// holds a pane per workspace for it), so a row's pane is read with adminPaneOf, which answers
// for every row.
export {
  ADMIN_PANES,
  ADMIN_SETTINGS_PANES,
  ADMIN_SPLIT_PANES,
  CUSTOMER_DATA_PANES,
  HUB_AI_PANES,
  HUB_SETTINGS_PANES,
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
export { AdminSignInSettingsPane, HubSignInSettingsPane } from "./panes/SignInSettingsPanes";
// ADMIN_CONSOLE_CLIENT_SLUG is exported by `@adh-sdk/adh-admin-api/client-slug`, its one home.
export type { AuthSide } from "@adh-sdk/adh-admin-api/auth-config";
export type { BagStore, FlagScope } from "@adh-sdk/adh-admin-api/admin";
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
export { HubConfigGroupPane, HubSettingDialog } from "./panes/HubConfigPane";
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
export { AdminSettingsPane, HubAiPane, HubSettingsPane } from "./panes/TopicOverviewPanes";
export { UsageOverviewPane } from "./panes/UsageOverviewPane";
export { UsagePane, TierDialog } from "./panes/UsagePane";
export { UsersPane } from "./panes/UsersPane";
