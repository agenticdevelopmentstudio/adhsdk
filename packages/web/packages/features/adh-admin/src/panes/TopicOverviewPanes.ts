/**
 * The panes of the topics whose parts are the admin rail's second level: Admin Configuration's
 * Settings (`/admin/settings`), Hub Configuration's Settings (`/hub/settings`) and its AI
 * (`/hub/ai`). With no part chosen the rail shows the topic's overview in the detail, so each
 * renders nothing, as Customer Data Access's does. Each part is a pane of its own (see
 * ADMIN_SETTINGS_PANES, HUB_SETTINGS_PANES and HUB_AI_PANES in adminPanes.ts).
 */

/** Admin Configuration's Settings: Feature Flags, OAuth and Server Bags. */
export function AdminSettingsPane(): null {
  return null;
}

/** Hub Configuration's Settings: the ten backend settings groups, Feature Flags, OAuth and Server Bags. */
export function HubSettingsPane(): null {
  return null;
}

/** Hub Configuration's AI: AI Nodes, AI Providers and Processing Configs. */
export function HubAiPane(): null {
  return null;
}
