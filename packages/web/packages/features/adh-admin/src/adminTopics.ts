import {
  Users,
  Mail,
  Flag,
  Boxes,
  BrainCircuit,
  ScrollText,
  MessageSquare,
  MessageCircle,
  Shield,
  UserCheck,
  LockKeyhole,
  Cable,
  Gauge,
  Receipt,
  ChartLine,
  ChartPie,
  KeyRound,
  Cpu,
  SlidersHorizontal,
  ServerCog,
  MessagesSquare,
  Eye,
  LifeBuoy,
  Siren,
  Send,
  History as HistoryIcon,
  Timer,
  Gamepad2,
  Plug,
  Library,
  Globe,
  Settings,
  UserRound,
  Coins,
  type LucideIcon,
} from "lucide-react";

// The console's own client slug, ADMIN_CONSOLE_CLIENT_SLUG, is no longer defined here. Its one home
// is `@adh-sdk/adh-admin-api/client-slug`, a module that imports nothing, so a caller that needs
// only the slug (the admin site's page test) imports it from there without importing any pane, as
// it once did from this module. This module, published on its own as `./topics` and imported at
// runtime by the admin site (`header-for-admin.tsx`, `admin-shell.tsx`), stays as light as it was:
// it imports only lucide-react. Never import the slug here from
// `@adh-sdk/adh-admin-api/auth-config`: that would pull the client's hooks into this entry.

// Named `adminTopics.ts`, not the bare `topics.ts` the admin site's old admin-shell.tsx would
// suggest: `abstractr` already has `topics`/`topics.tsx` claimed by three other feature packages
// (adh/help, `@adh-features/products`, games) and blocks a fourth generic collision. The distinctive names
// this repo's newer topic-list modules use (registryTopics.tsx, entryTopics.tsx, heldTopics.ts,
// projectTopics.tsx) are the convention to follow going forward, not the older bare name.

/** The three workspaces the admin console's topics are filed under. The header's workspace menu
 *  lists them, and a workspace's `base` is the first segment of every address under it. */
export type AdminWorkspaceId = "user" | "admin" | "hub";

/** One workspace. `label` is what the menu and the rail's title show. `user`'s is only a
 *  stand-in: the menu shows the signed-in operator's name there, and "You" is used where no name
 *  is known yet (the rail's title before the session resolves). */
export type AdminWorkspace = {
  id: AdminWorkspaceId;
  label: string;
  base: "/me" | "/admin" | "/hub";
};

/** The workspaces, in the menu's order. */
export const ADMIN_WORKSPACES: readonly AdminWorkspace[] = [
  { id: "user", label: "You", base: "/me" },
  { id: "admin", label: "Admin Configuration", base: "/admin" },
  { id: "hub", label: "Hub Configuration", base: "/hub" },
];

/** The stable ids the admin console's topics use as route segments under their workspace's base
 *  (`/hub/users`, `/admin/operators`, `/me/security`, …). An id is not unique in
 *  {@link ADMIN_TOPICS}: `settings` has a row in each of the three workspaces. */
export type AdminTopicId =
  | "users"
  | "invitations"
  | "audit"
  | "messaging"
  | "feedback"
  | "usage"
  | "costs"
  | "usage-overview"
  | "breakdown"
  | "reserved-identifiers"
  | "ai"
  | "operator-access"
  | "operators"
  | "security"
  | "settings"
  | "customer-data";

/** The topics with a row in more than one workspace, each row showing something different, so
 *  each has a pane per workspace: Settings is the operator's own console settings under You, the
 *  console's and the system's under Admin Configuration, the hub's under Hub Configuration. See
 *  ADMIN_SPLIT_PANES in adminPanes.ts. */
export type AdminSplitTopicId = Extract<AdminTopicId, "settings">;

/** The workspaces a split topic has a row in. */
export type AdminSplitWorkspaceId = AdminWorkspaceId;

/** One part of a topic that has parts of its own (Settings, AI, Customer Data Access), shown
 *  as the rail's second level beside the topic's row. `id` is the route segment under the topic
 *  (`<topic address>/<id>`, one page file each on the admin site). */
export type AdminSubtopic = {
  id: string;
  label: string;
  description: string;
  icon: LucideIcon;
};

/** One admin topic: one row of one workspace's list. `id` is the route segment under the
 *  workspace's base ({@link adminTopicHref}). `workspace` is the one workspace this row is listed
 *  in: a single id, never a list, so a topic shown in two workspaces is two rows.
 *
 *  `id` alone does not name a row: `settings` names one in each of the three workspaces. A row is
 *  named by its workspace and its id together, which is what its address spells, so find one with
 *  {@link adminTopicOfPath}, or among one workspace's rows ({@link adminTopicsIn}); never with
 *  `ADMIN_TOPICS.find((t) => t.id === id)`, which answers with the first row of that id. A
 *  list drawn across workspaces keys its rows by {@link adminTopicKey}, not by `id`.
 *
 *  Every row is a page: it has an address ({@link adminTopicHref}) and a pane. A topic with
 *  `subtopics` opens them as the rail's second level instead of a page of its own: each is a page
 *  at `<topic address>/<subtopic id>`. Signing out is not a row: it is in the header's user menu. */
export type AdminTopic = {
  id: AdminTopicId;
  workspace: AdminWorkspaceId;
  label: string;
  description: string;
  icon: LucideIcon;
  subtopics?: readonly AdminSubtopic[];
  /** For a topic with `subtopics`: what the topic is for, shown in the detail while none of its
   *  parts is chosen. */
  overviewHelp?: string;
};

/** The same shape as {@link AdminTopic}, under the name it had while rows came in two kinds.
 *  Kept so imports of it keep compiling. */
export type AdminPageTopic = AdminTopic;

/** What Customer Data Access is for: the topic's overview while no part is chosen, and the
 *  notice at the top of each part, since a link or an old address lands straight on a part. */
export const CUSTOMER_DATA_OVERVIEW =
  "Support sometimes needs to see a customer's data to help them. Ask the person for permission first. In an emergency you can open access without asking; the person is told and can end it. Every page viewed is recorded.";

/** Customer Data Access's three parts, in rail (alphabetical) order. Each is its own page under
 *  /hub/customer-data, so the rail's second level does what tabs did on one page before
 *  2026-12-03. */
export const CUSTOMER_DATA_SUBTOPICS = [
  {
    id: "emergency",
    label: "Emergency access",
    description: "Open access at once, without asking, when it can't wait",
    icon: Siren,
  },
  {
    id: "requests",
    label: "Permission requests",
    description: "Ask a person to let support see their data, and every request so far",
    icon: Send,
  },
  {
    id: "history",
    label: "Viewing history",
    description: "Every page support viewed under one access",
    icon: HistoryIcon,
  },
] as const satisfies readonly AdminSubtopic[];

export type CustomerDataSubtopicId = (typeof CUSTOMER_DATA_SUBTOPICS)[number]["id"];

/** What the hub's backend settings groups are for: the intro at the top of each group's page under
 *  the hub's Settings topic, since a link lands straight on a group. */
export const HUB_CONFIG_OVERVIEW =
  "How the hub's backend behaves: how often its background jobs run, its limits, and its providers. Click a setting to change it or put it back to its default. A change takes effect within 30 seconds, with no deploy. A setting nobody has changed uses its default.";

/** One backend settings group's part of the hub's Settings topic: a subtopic plus `group`, the backend's id for the settings group it
 *  shows (the `group` the API sends on each setting). */
export type HubConfigSubtopic = AdminSubtopic & { group: string };

/**
 * The hub's backend settings groups: ten of the hub's Settings parts, each its own page at
 * `/hub/settings/<id>`, in alphabetical order. They were the parts of a Backend Settings topic
 * (`hub-config`, labelled Hub Config until 2026-12-05) until that topic became the hub's Settings
 * on 2026-12-07; the `HUB_CONFIG_*` export names kept the old name. `group` is the backend's
 * group id verbatim (the registry's `HUB_SETTING_GROUPS` in adhbackend's
 * `lib/hubSettings/registry.ts`), which the pane filters on. `id` is the page's URL segment,
 * always kebab-case, so it matches `group` only where the backend id is already a single
 * lower-case word (`webSearch` is the page `/hub/settings/web-search`).
 *
 * Static, not derived from the settings the API returns: each part is a page file on the admin
 * site, and the rail lists the parts before the settings have loaded. The API sends group ids
 * only, so the labels have to live here anyway. A group the backend adds before this list learns
 * it is not lost: its settings show on the General page (see HubConfigGroupPane).
 */
export const HUB_CONFIG_SUBTOPICS = [
  {
    id: "jobs",
    group: "jobs",
    label: "Background jobs",
    description: "How often the hub's background jobs run",
    icon: Timer,
  },
  {
    id: "chat",
    group: "chat",
    label: "Chat",
    description: "How large a chat can be",
    icon: MessagesSquare,
  },
  {
    id: "games",
    group: "games",
    label: "Games",
    description: "How long game screening may take",
    icon: Gamepad2,
  },
  {
    id: "general",
    group: "general",
    label: "General",
    description: "The hub's name, and settings no other group holds",
    icon: Settings,
  },
  {
    id: "integrations",
    group: "integrations",
    label: "Integrations",
    description: "How connected integrations sync",
    icon: Plug,
  },
  {
    id: "catalog",
    group: "catalog",
    label: "Model catalog",
    description: "How fresh the model catalog is kept",
    icon: Library,
  },
  {
    id: "limits",
    group: "limits",
    label: "Request limits",
    description: "Request, export and site size and rate limits",
    icon: Gauge,
  },
  {
    id: "usage",
    group: "usage",
    label: "Usage",
    description: "How usage is priced, reserved and kept",
    icon: Coins,
  },
  {
    id: "visitor",
    group: "visitor",
    label: "Visitors",
    description: "Visitor chat: screening, rate limits and budgets",
    icon: UserRound,
  },
  {
    id: "web-search",
    group: "webSearch",
    label: "Web search",
    description: "The web search provider",
    icon: Globe,
  },
] as const satisfies readonly HubConfigSubtopic[];

export type HubConfigSubtopicId = (typeof HUB_CONFIG_SUBTOPICS)[number]["id"];

/** The three parts a Settings topic holds besides the hub's backend settings groups: the same
 *  three in Admin Configuration (the console's and the system's) and Hub Configuration (the
 *  hub's). Each was a topic of its own in both workspaces until 2026-12-07. */
const FEATURE_FLAGS_PART = {
  id: "feature-flags",
  label: "Feature Flags",
  description: "On/off switches the sites read",
  icon: Flag,
} as const satisfies AdminSubtopic;
const OAUTH_PART = {
  id: "oauth",
  label: "OAuth",
  description: "Entry points and identity providers",
  icon: Shield,
} as const satisfies AdminSubtopic;
const SERVER_BAGS_PART = {
  id: "server-bags",
  label: "Server Bags",
  description: "Key → JSON config values",
  icon: Boxes,
} as const satisfies AdminSubtopic;
/** The sign-in settings of the location a Settings topic configures (the admin site in Admin
 *  Configuration, the hub site in Hub Configuration): its own page, the one sign-in settings panel
 *  as the whole page (tenant isolation phase 7, 7.4, Option A chosen by the owner 2026-12-21). The
 *  OAuth page beside it is unchanged. */
const SIGN_IN_PART = {
  id: "sign-in",
  label: "Sign-in",
  description: "Which sign-in methods are on, who can sign up, and which providers are on",
  icon: KeyRound,
} as const satisfies AdminSubtopic;

/** What Admin Configuration's Settings is for: the topic's overview while no part is chosen. */
export const ADMIN_SETTINGS_OVERVIEW =
  "The console's and the system's settings: the feature flags (the system flags every site reads, and the admin site's own, which decide how operators sign in), the console's OAuth entry point and identity providers, the system's server bags, and the console's sign-in settings.";

/** Admin Configuration's Settings parts, each a page at `/admin/settings/<id>`, in rail
 *  (alphabetical) order. */
export const ADMIN_SETTINGS_SUBTOPICS = [
  { ...FEATURE_FLAGS_PART, description: "System flags, and the admin site's own sign-in flags" },
  { ...OAUTH_PART, description: "How operators sign in to this console" },
  { ...SERVER_BAGS_PART, description: "Global key → JSON config values" },
  {
    ...SIGN_IN_PART,
    description: "How operators sign in to this console: which methods are on, who can sign up, and which providers are on.",
  },
] as const satisfies readonly AdminSubtopic[];

export type AdminSettingsSubtopicId = (typeof ADMIN_SETTINGS_SUBTOPICS)[number]["id"];

/** What Hub Configuration's Settings is for: the topic's overview while no part is chosen. It
 *  names every one of the topic's fourteen parts, so an operator reading it knows where each is. */
export const HUB_SETTINGS_OVERVIEW =
  "The hub's settings: its feature flags, its OAuth entry points and identity providers, its server bags, its sign-in settings, and how its backend behaves, group by group: background jobs, chat, games, general, integrations, model catalog, request limits, usage, visitors and web search. A backend setting takes effect within 30 seconds of a change, with no deploy.";

/** One of the hub's Settings parts: a backend settings group, or one of the three shared parts. */
export type HubSettingsSubtopic = AdminSubtopic & { group?: string };

/** Hub Configuration's Settings parts: the ten backend settings groups and Feature Flags, OAuth,
 *  Server Bags and Sign-in, each a page at `/hub/settings/<id>`, alphabetical by label across all
 *  fourteen.
 *  Written out, not merged and sorted at load, so the order is read here and checked by the test. */
export const HUB_SETTINGS_SUBTOPICS = [
  HUB_CONFIG_SUBTOPICS[0], // Background jobs
  HUB_CONFIG_SUBTOPICS[1], // Chat
  { ...FEATURE_FLAGS_PART, description: "The hub's own flags" },
  HUB_CONFIG_SUBTOPICS[2], // Games
  HUB_CONFIG_SUBTOPICS[3], // General
  HUB_CONFIG_SUBTOPICS[4], // Integrations
  HUB_CONFIG_SUBTOPICS[5], // Model catalog
  { ...OAUTH_PART, description: "The hub's entry points and identity providers" },
  HUB_CONFIG_SUBTOPICS[6], // Request limits
  { ...SERVER_BAGS_PART, description: "The hub's key → JSON config values" },
  {
    ...SIGN_IN_PART,
    description: "How people sign in to the hub: which methods are on, who can sign up, and which providers are on.",
  },
  HUB_CONFIG_SUBTOPICS[7], // Usage
  HUB_CONFIG_SUBTOPICS[8], // Visitors
  HUB_CONFIG_SUBTOPICS[9], // Web search
] as const satisfies readonly HubSettingsSubtopic[];

export type HubSettingsSubtopicId = (typeof HUB_SETTINGS_SUBTOPICS)[number]["id"];

/** What Hub Configuration's AI topic is for: the topic's overview while no part is chosen. */
export const HUB_AI_OVERVIEW =
  "The hub's AI: its AI nodes, the processing nodes it runs on; the AI providers personas connect to; and the processing configs its jobs run with.";

/** Hub Configuration's AI parts, each a page at `/hub/ai/<id>`, in rail (alphabetical) order.
 *  Each was a topic of its own until 2026-12-07. `llm-providers` keeps its id with the label AI
 *  Providers (phase 8 of the provider catalog work). */
export const HUB_AI_SUBTOPICS = [
  { id: "ai-nodes", label: "AI Nodes", description: "Deployed processing nodes, their config and logs", icon: Cpu },
  { id: "llm-providers", label: "AI Providers", description: "Provider-template catalog personas connect to", icon: Cable },
  {
    id: "processing-configs",
    label: "Processing Configs",
    description: "LLM config sets that processing jobs run on",
    icon: SlidersHorizontal,
  },
] as const satisfies readonly AdminSubtopic[];

export type HubAiSubtopicId = (typeof HUB_AI_SUBTOPICS)[number]["id"];

// The admin console's topics: one row per topic per workspace, written workspace by workspace and
// alphabetical by label within each. Two things hold that, separately. adminTopics.test.ts reads
// this list's written order, workspace by workspace, and fails on a row written out of place, so
// a host that loops over ADMIN_TOPICS itself gets an ordered list. And adminTopicsIn sorts what it
// returns, so the rail's order does not rest on the written one. There is
// deliberately no "Dashboard" row: a workspace's bare address IS the rail's topic overview, so a
// Dashboard topic would only point back at the overview it lives on.
//
// Settings is in all three workspaces: the same id, one row each. Every topic is in a workspace:
// nothing in the console lives outside one.
export const ADMIN_TOPICS: AdminTopic[] = [
  // The user workspace: the signed-in operator's own pages.
  {
    id: "security",
    workspace: "user",
    label: "Security",
    description: "Your passkeys, authenticator app and recovery codes",
    icon: LockKeyhole,
  },
  {
    id: "settings",
    workspace: "user",
    label: "Settings",
    description: "How the console looks to you",
    icon: Settings,
  },

  // The admin workspace: the console itself and who operates it.
  {
    id: "operator-access",
    workspace: "admin",
    label: "Operator Access",
    description: "Every request made with operator access, and who made it",
    icon: Eye,
  },
  {
    id: "operators",
    workspace: "admin",
    label: "Operators",
    description: "Who can sign in to this console, and who holds admin",
    icon: UserCheck,
  },
  {
    id: "reserved-identifiers",
    workspace: "admin",
    label: "Reserved Identifiers",
    description: "Names held with nothing using them",
    icon: KeyRound,
  },
  {
    id: "settings",
    workspace: "admin",
    label: "Settings",
    description: "Feature flags, OAuth, server bags and sign-in",
    icon: Settings,
    subtopics: ADMIN_SETTINGS_SUBTOPICS,
    overviewHelp: ADMIN_SETTINGS_OVERVIEW,
  },

  // The hub workspace: the hub the console administers.
  {
    id: "ai",
    workspace: "hub",
    label: "AI",
    description: "AI nodes, AI providers and processing configs",
    icon: BrainCircuit,
    subtopics: HUB_AI_SUBTOPICS,
    overviewHelp: HUB_AI_OVERVIEW,
  },
  {
    id: "audit",
    workspace: "hub",
    label: "Audit",
    description: "Access & role change history",
    icon: ScrollText,
  },
  {
    id: "breakdown",
    workspace: "hub",
    label: "Breakdown",
    description: "Usage and cost per organization, ecosystem, user or persona",
    icon: ChartPie,
  },
  {
    id: "costs",
    workspace: "hub",
    label: "Costs",
    description: "Run rate, cost items, and the prices behind them",
    icon: Receipt,
  },
  {
    id: "customer-data",
    workspace: "hub",
    label: "Customer Data Access",
    description: "Ask permission to see a customer's data, open it in an emergency, and see what was viewed",
    icon: LifeBuoy,
    subtopics: CUSTOMER_DATA_SUBTOPICS,
    overviewHelp: CUSTOMER_DATA_OVERVIEW,
  },

  {
    id: "feedback",
    workspace: "hub",
    label: "Feedback",
    description: "Review user submissions",
    icon: MessageCircle,
  },
  {
    id: "invitations",
    workspace: "hub",
    label: "Invitations",
    description: "Requests, pending, and sent invites",
    icon: Mail,
  },
  {
    id: "messaging",
    workspace: "hub",
    label: "Messaging",
    description: "Send and track messages",
    icon: MessageSquare,
  },
  {
    id: "settings",
    workspace: "hub",
    label: "Settings",
    description: "Feature flags, OAuth, server bags, sign-in and how the hub's backend behaves",
    icon: ServerCog,
    subtopics: HUB_SETTINGS_SUBTOPICS,
    overviewHelp: HUB_SETTINGS_OVERVIEW,
  },
  {
    id: "usage",
    workspace: "hub",
    label: "Usage Limits",
    description: "Metering tiers and the enforcement switch",
    icon: Gauge,
  },
  {
    id: "usage-overview",
    workspace: "hub",
    label: "Usage Overview",
    description: "Platform traffic, time, tokens and direct cost over time",
    icon: ChartLine,
  },
  { id: "users", workspace: "hub", label: "Users", description: "Manage accounts and roles", icon: Users },
];

/** One workspace's topics, alphabetical by label: the rail's first level. Sorted here rather
 *  than trusted to {@link ADMIN_TOPICS}' written order (which is alphabetical too, and tested on
 *  its own). Case-insensitive, so "AI Nodes" sorts before "Audit" the way a reader expects. */
export function adminTopicsIn(workspace: AdminWorkspaceId): AdminTopic[] {
  return ADMIN_TOPICS.filter((t) => t.workspace === workspace).sort((a, b) =>
    a.label.localeCompare(b.label, "en", { sensitivity: "base" }),
  );
}

/** The workspace an address is under: the one whose `base` is the path itself or a whole-segment
 *  prefix of it (`/hub`, `/hub/users`; not `/hubcap`). Null for a path under none (`/`, `/hubcap`):
 *  no topic lives outside a workspace, so such a path is on no topic. */
export function adminWorkspaceOfPath(pathname: string): AdminWorkspace | null {
  return (
    ADMIN_WORKSPACES.find((w) => pathname === w.base || pathname.startsWith(`${w.base}/`)) ?? null
  );
}

/** The topic row an address is on or under: the row of the path's workspace whose id is the
 *  path's next segment (`/hub/settings` and `/hub/settings/jobs` are hub rows,
 *  `/admin/settings` the admin one). The unambiguous lookup: an id alone names up to three
 *  rows (see {@link AdminTopic}), and the workspace in the path settles which. Null for a path
 *  under no workspace (`/`), a workspace's bare address (`/hub`), and a segment that is no
 *  topic of that workspace (`/admin/users`, `/me/sign-out`). The inverse of
 *  {@link adminTopicHref}. */
export function adminTopicOfPath(pathname: string): AdminTopic | null {
  const workspace = adminWorkspaceOfPath(pathname);
  if (!workspace) return null;
  const [segment] = pathname.slice(workspace.base.length + 1).split("/");
  return ADMIN_TOPICS.find((t) => t.workspace === workspace.id && t.id === segment) ?? null;
}

/** A row's workspace base and id, joined: its address and its key. */
function topicPath(topic: AdminTopic, caller: string): string {
  // `workspace` is typed to the three ids ADMIN_WORKSPACES lists, so a miss is a broken table:
  // throw, never guess a base.
  const workspace = ADMIN_WORKSPACES.find((w) => w.id === topic.workspace);
  if (!workspace) throw new Error(`${caller}: no admin workspace "${topic.workspace}"`);
  return `${workspace.base}/${topic.id}`;
}

/** A row's address: its workspace's base, then its id (`/hub/users`, `/me/security`). Every row
 *  has one, so a list of rows maps straight to links. */
export function adminTopicHref(topic: AdminTopic): string {
  return topicPath(topic, "adminTopicHref");
}

/** A row's key where rows of more than one workspace meet: no two rows share one, while an `id`
 *  names up to three. A key is not an address, even though today it spells the same string: a link
 *  is built with {@link adminTopicHref}, never from this. */
export function adminTopicKey(topic: AdminTopic): string {
  return topicPath(topic, "adminTopicKey");
}
