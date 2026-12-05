import { createElement, type ComponentType, type ReactElement, type ReactNode } from "react";

import { AiNodesPane } from "./panes/AiNodesPane";
import { AuditPane } from "./panes/AuditPane";
import { AuthenticationPane } from "./panes/AuthenticationPane";
import { BreakdownPane } from "./panes/BreakdownPane";
import { CostsPane } from "./panes/CostsPane";
import {
  CustomerDataAccessPane,
  CustomerDataEmergencyPane,
  CustomerDataHistoryPane,
  CustomerDataRequestsPane,
} from "./panes/CustomerDataAccessPane";
import { FeatureFlagsPane } from "./panes/FeatureFlagsPane";
import { FeedbackPane } from "./panes/FeedbackPane";
import { HubConfigGroupPane, HubConfigPane } from "./panes/HubConfigPane";
import { InvitationsPane } from "./panes/InvitationsPane";
import { LlmProvidersPane } from "./panes/LlmProvidersPane";
import { MessagingPane } from "./panes/MessagingPane";
import { OperatorAccessPane } from "./panes/OperatorAccessPane";
import { OperatorsPane } from "./panes/OperatorsPane";
import { ProcessingConfigsPane } from "./panes/ProcessingConfigsPane";
import { ReservedIdentifiersPane } from "./panes/ReservedIdentifiersPane";
import { SecurityPane } from "./panes/SecurityPane";
import { ServerBagsPane } from "./panes/ServerBagsPane";
import { SettingsPane } from "./panes/SettingsPane";
import { UsageOverviewPane } from "./panes/UsageOverviewPane";
import { UsagePane } from "./panes/UsagePane";
import { UsersPane } from "./panes/UsersPane";

import type {
  AdminTopic,
  AdminTopicId,
  CustomerDataSubtopicId,
  HubConfigSubtopicId,
} from "./adminTopics";

// Apart from adminTopics.ts so the topic list stays cheap to import: the admin site's shell (and
// any rail or route that only needs the names, icons and the id guard) reads `./topics`, and a
// module that ALSO held this map would pull all the panes — react-query, the editors, the
// dialogs — into every chunk that wanted a label.

/** The topic ids that have a pane in {@link ADMIN_PANES}: every {@link AdminTopicId} but
 *  `sign-out`. An `AdminTopic`'s `id` is the wider type, so it does not index the map as it
 *  stands: go through {@link adminPaneOf}, which answers for Sign out too. */
export type AdminPaneTopicId = Exclude<AdminTopicId, "sign-out">;

/** Every topic's detail pane but Sign out's, keyed by {@link AdminPaneTopicId}. The Record type
 *  is the point: a topic added to the rail without a pane is a compile error here, and the admin
 *  site's admin-pages test checks the same list against its
 *  app/(admin)/<workspace>/<id>/page.tsx files, so a rail entry cannot lead to a 404. A topic
 *  listed in two workspaces (Authentication, Feature Flags, Server Bags) has the one pane here
 *  for both.
 *
 *  `sign-out` is the one topic left out: SignOutPane needs the host's logout (`onSignOut`), which
 *  a pane in this map, taking nothing but `help`, cannot be handed. The host mounts it itself.
 *  SyncPane is not here either: Sync Tables is no longer a topic, though its pane is still
 *  exported for the page the admin site keeps at /sync. */
export const ADMIN_PANES: Record<AdminPaneTopicId, ComponentType<{ help?: ReactNode }>> = {
  users: UsersPane,
  invitations: InvitationsPane,
  "feature-flags": FeatureFlagsPane,
  "hub-config": HubConfigPane,
  "server-bags": ServerBagsPane,
  audit: AuditPane,
  messaging: MessagingPane,
  feedback: FeedbackPane,
  authentication: AuthenticationPane,
  "llm-providers": LlmProvidersPane,
  usage: UsagePane,
  costs: CostsPane,
  "usage-overview": UsageOverviewPane,
  breakdown: BreakdownPane,
  "reserved-identifiers": ReservedIdentifiersPane,
  "ai-nodes": AiNodesPane,
  "processing-configs": ProcessingConfigsPane,
  "operator-access": OperatorAccessPane,
  operators: OperatorsPane,
  security: SecurityPane,
  settings: SettingsPane,
  "customer-data": CustomerDataAccessPane,
};

/** A topic row's detail pane, or null for the one row that has none here: Sign out, whose
 *  SignOutPane the host mounts itself with its own logout. The typed way from a row to its pane:
 *  `ADMIN_PANES[topic.id]` does not compile, since `topic.id` may be `sign-out`, and a cast past
 *  that renders `undefined` for Sign out. A null here is a case the host has to write. The same
 *  pane comes back for both rows of a topic listed in two workspaces. */
export function adminPaneOf(topic: AdminTopic): ComponentType<{ help?: ReactNode }> | null {
  const { id } = topic;
  return id === "sign-out" ? null : ADMIN_PANES[id];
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

/** One Backend Settings group's page as a standalone pane: the group pane pinned to that group. */
function hubConfigGroup(page: HubConfigSubtopicId): ComponentType<{ help?: ReactNode }> {
  const Pane = ({ help }: { help?: ReactNode }): ReactElement => createElement(HubConfigGroupPane, { page, help });
  Pane.displayName = `HubConfigGroupPane(${page})`;
  return Pane;
}

/** Backend Settings' groups, each a page at `/hub/hub-config/<group>`. Written out rather than mapped over
 *  HUB_CONFIG_SUBTOPICS so it is the same check as CUSTOMER_DATA_PANES: a group added to the list
 *  without an entry here is a compile error, and the admin site's admin-pages test checks the list
 *  against its app/(admin)/hub/hub-config/<group>/page.tsx files. */
export const HUB_CONFIG_PANES: Record<HubConfigSubtopicId, ComponentType<{ help?: ReactNode }>> = {
  jobs: hubConfigGroup("jobs"),
  chat: hubConfigGroup("chat"),
  games: hubConfigGroup("games"),
  general: hubConfigGroup("general"),
  integrations: hubConfigGroup("integrations"),
  catalog: hubConfigGroup("catalog"),
  limits: hubConfigGroup("limits"),
  usage: hubConfigGroup("usage"),
  visitor: hubConfigGroup("visitor"),
  "web-search": hubConfigGroup("web-search"),
};
