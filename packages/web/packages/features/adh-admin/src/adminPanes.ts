import { createElement, type ComponentType, type ReactElement, type ReactNode } from "react";

import { AiNodesPane } from "./panes/AiNodesPane";
import { AuditPane } from "./panes/AuditPane";
import { AdminAuthenticationPane, HubAuthenticationPane } from "./panes/AuthenticationPane";
import { BreakdownPane } from "./panes/BreakdownPane";
import { CostsPane } from "./panes/CostsPane";
import {
  CustomerDataAccessPane,
  CustomerDataEmergencyPane,
  CustomerDataHistoryPane,
  CustomerDataRequestsPane,
} from "./panes/CustomerDataAccessPane";
import { AdminFeatureFlagsPane, HubFeatureFlagsPane } from "./panes/FeatureFlagsPane";
import { FeedbackPane } from "./panes/FeedbackPane";
import { HubConfigGroupPane } from "./panes/HubConfigPane";
import { InvitationsPane } from "./panes/InvitationsPane";
import { LlmProvidersPane } from "./panes/LlmProvidersPane";
import { MessagingPane } from "./panes/MessagingPane";
import { OperatorAccessPane } from "./panes/OperatorAccessPane";
import { OperatorsPane } from "./panes/OperatorsPane";
import { ProcessingConfigsPane } from "./panes/ProcessingConfigsPane";
import { ReservedIdentifiersPane } from "./panes/ReservedIdentifiersPane";
import { SecurityPane } from "./panes/SecurityPane";
import { AdminServerBagsPane, HubServerBagsPane } from "./panes/ServerBagsPane";
import { SettingsPane } from "./panes/SettingsPane";
import { AdminSignInSettingsPane, HubSignInSettingsPane } from "./panes/SignInSettingsPanes";
import { AdminSettingsPane, HubAiPane, HubSettingsPane } from "./panes/TopicOverviewPanes";
import { UsageOverviewPane } from "./panes/UsageOverviewPane";
import { UsagePane } from "./panes/UsagePane";
import { UsersPane } from "./panes/UsersPane";

import type {
  AdminSettingsSubtopicId,
  AdminSplitTopicId,
  AdminSplitWorkspaceId,
  AdminTopic,
  AdminTopicId,
  CustomerDataSubtopicId,
  HubAiSubtopicId,
  HubConfigSubtopicId,
  HubSettingsSubtopicId,
} from "./adminTopics";

// Apart from adminTopics.ts so the topic list stays cheap to import: the admin site's shell (and
// any rail or route that only needs the names, icons and the id guard) reads `./topics`, and a
// module that ALSO held this map would pull all the panes — react-query, the editors, the
// dialogs — into every chunk that wanted a label.

/** The topic ids that have a pane in {@link ADMIN_PANES}: every {@link AdminTopicId} but the
 *  split one (Settings), whose panes are in {@link ADMIN_SPLIT_PANES}. An `AdminTopic`'s `id` is
 *  the wider type, so it does not index the map as it stands: go through {@link adminPaneOf},
 *  which answers for the split topic too. */
export type AdminPaneTopicId = Exclude<AdminTopicId, AdminSplitTopicId>;

/** Every one-workspace topic's detail pane, keyed by {@link AdminPaneTopicId}. The Record type
 *  is the point: a topic added to the rail without a pane is a compile error here, and the admin
 *  site's admin-pages test checks the same list against its
 *  app/(admin)/<workspace>/<id>/page.tsx files, so a rail entry cannot lead to a 404. Settings,
 *  listed in all three workspaces, is not here: one id cannot key three panes, so its are in
 *  {@link ADMIN_SPLIT_PANES}.
 *
 *  Every row of every workspace has a pane, here or in {@link ADMIN_SPLIT_PANES}, and every pane
 *  this package exports belongs to a topic, or a topic's part, in one of the three workspaces:
 *  nothing lives outside them. */
export const ADMIN_PANES: Record<AdminPaneTopicId, ComponentType<{ help?: ReactNode }>> = {
  users: UsersPane,
  invitations: InvitationsPane,
  audit: AuditPane,
  messaging: MessagingPane,
  feedback: FeedbackPane,
  usage: UsagePane,
  costs: CostsPane,
  "usage-overview": UsageOverviewPane,
  breakdown: BreakdownPane,
  "reserved-identifiers": ReservedIdentifiersPane,
  ai: HubAiPane,
  "operator-access": OperatorAccessPane,
  operators: OperatorsPane,
  security: SecurityPane,
  "customer-data": CustomerDataAccessPane,
};

/** The split topic's panes, one per workspace it has a row in: the operator's own console
 *  settings under You, and the Settings topics of Admin Configuration and Hub Configuration, whose
 *  parts are the rail's second level. The nested Record is the same check as ADMIN_PANES: a split
 *  topic without a pane for every workspace is a compile error. */
export const ADMIN_SPLIT_PANES: Record<
  AdminSplitTopicId,
  Record<AdminSplitWorkspaceId, ComponentType<{ help?: ReactNode }>>
> = {
  settings: { user: SettingsPane, admin: AdminSettingsPane, hub: HubSettingsPane },
};

const isSplitTopicId = (id: AdminTopicId): id is AdminSplitTopicId => id in ADMIN_SPLIT_PANES;

/** A topic row's detail pane. The typed way from a row to its pane: `ADMIN_PANES[topic.id]`
 *  does not compile, since `topic.id` may be the split topic's. The split topic's row gets the
 *  pane of the row's own workspace, which is why this takes the row and not its id. Every row of
 *  ADMIN_TOPICS (adminTopics.ts) answers with a pane; the null is for a row the table does not
 *  hold. */
export function adminPaneOf(topic: AdminTopic): ComponentType<{ help?: ReactNode }> | null {
  const { id, workspace } = topic;
  if (isSplitTopicId(id)) return ADMIN_SPLIT_PANES[id][workspace] ?? null;
  return ADMIN_PANES[id] ?? null;
}

/** Customer Data Access's parts, each a page at `/hub/customer-data/<part>`. The same check as
 *  ADMIN_PANES, one level down: a part added to CUSTOMER_DATA_SUBTOPICS without a pane is a
 *  compile error here, and the admin site's admin-pages test checks every topic's subtopics
 *  against its app/(admin)/<workspace>/<topic>/<part>/page.tsx files. */
export const CUSTOMER_DATA_PANES: Record<CustomerDataSubtopicId, ComponentType<{ help?: ReactNode }>> = {
  emergency: CustomerDataEmergencyPane,
  history: CustomerDataHistoryPane,
  requests: CustomerDataRequestsPane,
};

/** One backend settings group's page as a standalone pane: the group pane pinned to that group. */
function hubConfigGroup(page: HubConfigSubtopicId): ComponentType<{ help?: ReactNode }> {
  const Pane = ({ help }: { help?: ReactNode }): ReactElement => createElement(HubConfigGroupPane, { page, help });
  Pane.displayName = `HubConfigGroupPane(${page})`;
  return Pane;
}

/** Admin Configuration's Settings parts, each a page at `/admin/settings/<part>`: the console's
 *  OAuth and Sign-in, and the system's Feature Flags and Server Bags. The same check as CUSTOMER_DATA_PANES. */
export const ADMIN_SETTINGS_PANES: Record<AdminSettingsSubtopicId, ComponentType<{ help?: ReactNode }>> = {
  "feature-flags": AdminFeatureFlagsPane,
  oauth: AdminAuthenticationPane,
  "server-bags": AdminServerBagsPane,
  "sign-in": AdminSignInSettingsPane,
};

/** Hub Configuration's Settings parts, each a page at `/hub/settings/<part>`: the ten backend
 *  settings groups and the hub's Feature Flags, OAuth, Server Bags and Sign-in. Written out rather than
 *  mapped over HUB_SETTINGS_SUBTOPICS so it is the same check as CUSTOMER_DATA_PANES: a part added
 *  to the list without an entry here is a compile error. */
export const HUB_SETTINGS_PANES: Record<HubSettingsSubtopicId, ComponentType<{ help?: ReactNode }>> = {
  jobs: hubConfigGroup("jobs"),
  chat: hubConfigGroup("chat"),
  "feature-flags": HubFeatureFlagsPane,
  games: hubConfigGroup("games"),
  general: hubConfigGroup("general"),
  integrations: hubConfigGroup("integrations"),
  catalog: hubConfigGroup("catalog"),
  oauth: HubAuthenticationPane,
  limits: hubConfigGroup("limits"),
  "server-bags": HubServerBagsPane,
  "sign-in": HubSignInSettingsPane,
  usage: hubConfigGroup("usage"),
  visitor: hubConfigGroup("visitor"),
  "web-search": hubConfigGroup("web-search"),
};

/** Hub Configuration's AI parts, each a page at `/hub/ai/<part>`. The same check again. */
export const HUB_AI_PANES: Record<HubAiSubtopicId, ComponentType<{ help?: ReactNode }>> = {
  "ai-nodes": AiNodesPane,
  "llm-providers": LlmProvidersPane,
  "processing-configs": ProcessingConfigsPane,
};
