import {
  Users,
  Mail,
  Flag,
  Boxes,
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
  LogOut,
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

/** The slug of the client the admin console itself signs in with. Two sources fix it, and a
 *  change to either must change this: the admin site's login page passes `clientId="admin"`
 *  (adhubwebsite `websites/admin.agenticdeveloperhub/app/(auth)/login/page.tsx`, and the same
 *  literal in `app/layout.tsx`, `app/(auth)/auth/callback/page.tsx` and `src/context/auth.tsx`),
 *  and the backend's `clientsFor` defines `admin` as the client "scoped to the admin console alone"
 *  (adhbackend `src/adh/src/auth/oauth/clients.ts`). The operator CLI's client, `adh-admin`, is
 *  a different one and belongs to the hub side.
 *
 *  Here, with the topic list, and not in api/auth-config.ts beside its one reader: this module is
 *  published on its own as `./topics`, so the admin site's page test can hold the site's
 *  `clientId` to this value without importing every pane. */
export const ADMIN_CONSOLE_CLIENT_SLUG = "admin";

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
 *  {@link ADMIN_TOPICS}: Authentication, Feature Flags and Server Bags each have a row in the
 *  admin workspace and a row in the hub workspace. */
export type AdminTopicId =
  | "users"
  | "invitations"
  | "feature-flags"
  | "hub-config"
  | "server-bags"
  | "audit"
  | "messaging"
  | "feedback"
  | "authentication"
  | "llm-providers"
  | "usage"
  | "costs"
  | "usage-overview"
  | "breakdown"
  | "reserved-identifiers"
  | "ai-nodes"
  | "processing-configs"
  | "operator-access"
  | "operators"
  | "security"
  | "settings"
  | "sign-out"
  | "customer-data";

/** The topics split between two workspaces: each has a row in Admin Configuration and a row in
 *  Hub Configuration, and the two rows show different settings (the console's own or the system's
 *  in one, the hub's in the other), so each has two panes. See ADMIN_SPLIT_PANES in adminPanes.ts. */
export type AdminSplitTopicId = Extract<AdminTopicId, "authentication" | "feature-flags" | "server-bags">;

/** The workspaces a split topic has a row in. */
export type AdminSplitWorkspaceId = Exclude<AdminWorkspaceId, "user">;

/** One part of a topic that has parts of its own (Backend Settings, Customer Data Access), shown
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
 *  `id` alone does not name a row: it names up to two, one in the admin workspace and one in the
 *  hub workspace (Authentication, Feature Flags, Server Bags). A row is named by its workspace
 *  and its id together, which is what its address spells, so find one with
 *  {@link adminTopicOfPath}, or among one workspace's rows ({@link adminTopicsIn}); never with
 *  `ADMIN_TOPICS.find((t) => t.id === id)`, which answers with the admin row for all three. A
 *  list drawn across workspaces keys its rows by {@link adminTopicKey}, not by `id`.
 *
 *  A row is one of two kinds, and the type says which: a page ({@link AdminPageTopic}) or an
 *  action ({@link AdminActionTopic}). Only a page has an address, so {@link adminTopicHref} takes
 *  a page row alone: handing it a row of unknown kind does not compile, and
 *  {@link isAdminActionTopic} is the check that tells them apart. */
export type AdminTopic = AdminPageTopic | AdminActionTopic;

/** What every row has, whichever kind it is. */
type AdminTopicRow = {
  id: AdminTopicId;
  workspace: AdminWorkspaceId;
  label: string;
  description: string;
  icon: LucideIcon;
};

/** A row that opens a page, at {@link adminTopicHref}. A topic with `subtopics` opens them as the
 *  rail's second level instead of a page of its own: each is a page at
 *  `<topic address>/<subtopic id>`. */
export type AdminPageTopic = AdminTopicRow & {
  action?: never;
  subtopics?: readonly AdminSubtopic[];
  /** For a topic with `subtopics`: what the topic is for, shown in the detail while none of its
   *  parts is chosen. */
  overviewHelp?: string;
};

/** A row that is not a place: choosing it does something (Sign out ends the session) and shows
 *  nothing. It has no page, no pane, no parts and no address, so {@link adminTopicOfPath} never
 *  answers with it and {@link adminTopicHref} does not accept it. A host draws it as a row that
 *  runs the host's own handler and is never selected. Only Sign out today. */
export type AdminActionTopic = AdminTopicRow & {
  action: true;
  subtopics?: never;
  overviewHelp?: never;
};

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

/** What Backend Settings (the `hub-config` topic) is for: the topic's overview while no group is
 *  chosen, and the intro at the top of each group's page, since a link lands straight on a group. */
export const HUB_CONFIG_OVERVIEW =
  "How the hub's backend behaves: how often its background jobs run, its limits, and its providers. Click a setting to change it or put it back to its default. A change takes effect within 30 seconds, with no deploy. A setting nobody has changed uses its default.";

/** One Backend Settings part: a subtopic plus `group`, the backend's id for the settings group it
 *  shows (the `group` the API sends on each setting). */
export type HubConfigSubtopic = AdminSubtopic & { group: string };

/**
 * Backend Settings' parts: one per settings group, each its own page at `/hub/hub-config/<id>`,
 * in rail (alphabetical) order. The topic was labelled Hub Config until 2026-12-05; its id, these
 * parts' ids and the `HUB_CONFIG_*` export names kept the old name. `group` is the backend's
 * group id verbatim (the registry's `HUB_SETTING_GROUPS` in adhbackend's
 * `lib/hubSettings/registry.ts`), which the pane filters on. `id` is the page's URL segment,
 * always kebab-case, so it matches `group` only where the backend id is already a single
 * lower-case word (`webSearch` is the page `/hub/hub-config/web-search`).
 *
 * Static, not derived from the settings the API returns: each part is an
 * app/(admin)/hub/hub-config/<id>/page.tsx file (the admin site's admin-pages test holds the two
 * in step), and the rail lists the parts before the settings have loaded. The API sends group ids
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

// The admin console's topics: one row per topic per workspace, written workspace by workspace and
// alphabetical by label within each. Two things hold that, separately. adminTopics.test.ts reads
// this list's written order, workspace by workspace, and fails on a row written out of place, so
// a host that loops over ADMIN_TOPICS itself gets an ordered list. And adminTopicsIn sorts what it
// returns, so the rail's order does not rest on the written one. There is
// deliberately no "Dashboard" row: a workspace's bare address IS the rail's topic overview, so a
// Dashboard topic would only point back at the overview it lives on.
//
// Authentication, Feature Flags and Server Bags are in both the admin and the hub workspace: the
// same id, one row each. Every topic is in a workspace: nothing in the console lives outside one.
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
    description: "Your appearance and other personal settings",
    icon: Settings,
  },
  {
    id: "sign-out",
    workspace: "user",
    label: "Sign out",
    description: "End your session on this console",
    icon: LogOut,
    // An action row: the host signs the operator out where they are. No page, no pane.
    action: true,
  },

  // The admin workspace: the console itself and who operates it.
  {
    id: "authentication",
    workspace: "admin",
    label: "Authentication",
    description: "How operators sign in to this console",
    icon: Shield,
  },
  {
    id: "feature-flags",
    workspace: "admin",
    label: "Feature Flags",
    description: "System flags, read by every site",
    icon: Flag,
  },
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
    id: "server-bags",
    workspace: "admin",
    label: "Server Bags",
    description: "Global key → JSON config values",
    icon: Boxes,
  },

  // The hub workspace: the hub the console administers.
  {
    id: "ai-nodes",
    workspace: "hub",
    label: "AI Nodes",
    description: "Deployed processing nodes, their config and logs",
    icon: Cpu,
  },
  {
    // The id stays `llm-providers` (its pane, route and saved links key on it); only the label
    // changed in phase 8, so the operator's catalog reads apart from the workspace's AI Settings.
    id: "llm-providers",
    workspace: "hub",
    label: "AI Providers",
    description: "Provider-template catalog personas connect to",
    icon: Cable,
  },
  {
    id: "audit",
    workspace: "hub",
    label: "Audit",
    description: "Access & role change history",
    icon: ScrollText,
  },
  {
    id: "authentication",
    workspace: "hub",
    label: "Authentication",
    description: "Entry points and identity providers",
    icon: Shield,
  },
  {
    // The id stays `hub-config` (its pages, its parts and the HUB_CONFIG_* exports key on it);
    // only the label changed, from Hub Config, on 2026-12-05.
    id: "hub-config",
    workspace: "hub",
    label: "Backend Settings",
    description: "How the hub's backend behaves: job intervals, limits and providers",
    icon: ServerCog,
    subtopics: HUB_CONFIG_SUBTOPICS,
    overviewHelp: HUB_CONFIG_OVERVIEW,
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
    id: "feature-flags",
    workspace: "hub",
    label: "Feature Flags",
    description: "The hub's own flags",
    icon: Flag,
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
    id: "processing-configs",
    workspace: "hub",
    label: "Processing Configs",
    description: "LLM config sets that processing jobs run on",
    icon: SlidersHorizontal,
  },
  {
    id: "server-bags",
    workspace: "hub",
    label: "Server Bags",
    description: "The hub's key → JSON config values",
    icon: Boxes,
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
 *  path's next segment (`/hub/authentication` and `/hub/hub-config/jobs` are hub rows,
 *  `/admin/authentication` the admin one). The unambiguous lookup: an id alone names up to two
 *  rows (see {@link AdminTopic}), and the workspace in the path settles which. Null for a path
 *  under no workspace (`/`), a workspace's bare address (`/hub`), a segment that is no
 *  topic of that workspace (`/admin/users`), and the segment of an action row (`/me/sign-out`),
 *  which has no address. The inverse of {@link adminTopicHref}. */
export function adminTopicOfPath(pathname: string): AdminPageTopic | null {
  const workspace = adminWorkspaceOfPath(pathname);
  if (!workspace) return null;
  const [segment] = pathname.slice(workspace.base.length + 1).split("/");
  return (
    ADMIN_TOPICS.find(
      (t): t is AdminPageTopic =>
        t.workspace === workspace.id && t.id === segment && !isAdminActionTopic(t),
    ) ?? null
  );
}

/** Whether a row acts instead of opening a page ({@link AdminActionTopic}). A host asks this
 *  before it treats a row as a destination: an action row gets the host's handler, and what is
 *  left is an {@link AdminPageTopic}, the only kind {@link adminTopicHref} takes. */
export function isAdminActionTopic(topic: AdminTopic): topic is AdminActionTopic {
  return topic.action === true;
}

/** A row's workspace base and id, joined. A page row's address and every row's key. */
function topicPath(topic: AdminTopic, caller: string): string {
  // `workspace` is typed to the three ids ADMIN_WORKSPACES lists, so a miss is a broken table:
  // throw, never guess a base.
  const workspace = ADMIN_WORKSPACES.find((w) => w.id === topic.workspace);
  if (!workspace) throw new Error(`${caller}: no admin workspace "${topic.workspace}"`);
  return `${workspace.base}/${topic.id}`;
}

/** A page row's address: its workspace's base, then its id (`/hub/users`, `/me/security`). It
 *  takes a page row only, so a list of rows cannot be mapped to links without first setting the
 *  action rows aside ({@link isAdminActionTopic}): Sign out has no address, and nothing is
 *  served at `/me/sign-out`. A caller that got past the type with a cast is stopped here. */
export function adminTopicHref(topic: AdminPageTopic): string {
  // Read through the wide type: to the compiler a page row is never an action row, so the check
  // has to look at what is really there.
  const row: { id: string; action?: boolean } = topic;
  if (row.action === true) {
    throw new Error(`adminTopicHref: "${row.id}" is an action row and has no address`);
  }
  return topicPath(topic, "adminTopicHref");
}

/** A row's key where rows of more than one workspace meet: no two rows share one, while an `id`
 *  names up to two. Every row has one, action rows included. A key is not an address: a link is
 *  built with {@link adminTopicHref}, never from this. */
export function adminTopicKey(topic: AdminTopic): string {
  return topicPath(topic, "adminTopicKey");
}
