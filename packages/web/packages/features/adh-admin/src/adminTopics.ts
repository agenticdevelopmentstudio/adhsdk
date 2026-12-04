import { useState } from "react";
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
  FolderSync,
  Gauge,
  Receipt,
  ChartLine,
  ChartPie,
  KeyRound,
  Cpu,
  SlidersHorizontal,
  ServerCog,
  UserCog,
  BrainCircuit,
  MessagesSquare,
  Settings2,
  Wallet,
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

// Named `adminTopics.ts`, not the bare `topics.ts` the admin site's old admin-shell.tsx would
// suggest: `abstractr` already has `topics`/`topics.tsx` claimed by three other feature packages
// (adh/help, `@adh-features/products`, games) and blocks a fourth generic collision. The distinctive names
// this repo's newer topic-list modules use (registryTopics.tsx, entryTopics.tsx, heldTopics.ts,
// projectTopics.tsx) are the convention to follow going forward, not the older bare name.

/** The categories the admin console's sections are filed under — the rail's FIRST level. Ids are
 *  never route segments: a URL names only the section, and the category is read off it
 *  ({@link adminCategoryOf}), so no section's URL changed when the categories arrived. */
export type AdminCategoryId =
  | "access"
  | "ai-processing"
  | "communication"
  | "configuration"
  | "usage-costs";

/** The stable ids the admin console's sections have always used as route segments
 *  (`/users`, `/feature-flags`, …) — carried over unchanged from the site's own
 *  `admin-shell.tsx` (now this module) so no existing bookmark or link breaks. */
export type AdminTopicId =
  | "users"
  | "invitations"
  | "feature-flags"
  | "hub-config"
  | "server-bags"
  | "sync"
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
  | "customer-data";

/** One category row of the rail's first level. */
export type AdminCategory = {
  id: AdminCategoryId;
  label: string;
  description: string;
  icon: LucideIcon;
};

/** One part of a section that has parts of its own (Customer Data Access, Hub Config), shown as a further topic list beside the
 *  section's row. `id` is the route segment under the section (`/<section>/<id>`, one
 *  app/(admin)/<section>/<id>/page.tsx each). */
export type AdminSubtopic = {
  id: string;
  label: string;
  description: string;
  icon: LucideIcon;
};

/** One admin section. `id` doubles as the route segment on the admin site (`/<id>`, one
 *  app/(admin)/<id>/page.tsx each). `category` files it under one {@link AdminCategory} — the
 *  rail's second level. A section with `subtopics` opens them as the rail's third level instead
 *  of a page of its own: each is a page at `/<id>/<subtopic id>`. */
export type AdminTopic = {
  id: AdminTopicId;
  category: AdminCategoryId;
  label: string;
  description: string;
  icon: LucideIcon;
  subtopics?: readonly AdminSubtopic[];
  /** For a section with `subtopics`: what the section is for, shown in the detail while none of
   *  its parts is chosen. */
  overviewHelp?: string;
};

/** What Customer Data Access is for: the section's overview while no part is chosen, and the
 *  notice at the top of each part, since a link or an old address lands straight on a part. */
export const CUSTOMER_DATA_OVERVIEW =
  "Support sometimes needs to see a customer's data to help them. Ask the person for permission first. In an emergency you can open access without asking; the person is told and can end it. Every page viewed is recorded.";

/** Customer Data Access's three parts, in rail (alphabetical) order. Each is its own page under
 *  /customer-data, so the hub's topic list does what tabs did on one page before 2026-12-03. */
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

/** What Hub Config is for: the section's overview while no group is chosen, and the intro at the
 *  top of each group's page, since a link lands straight on a group. */
export const HUB_CONFIG_OVERVIEW =
  "How the hub's backend behaves: how often its background jobs run, its limits, and its providers. Click a setting to change it or put it back to its default. A change takes effect within 30 seconds, with no deploy. A setting nobody has changed uses its default.";

/** One Hub Config part: a subtopic plus `group`, the backend's id for the settings group it
 *  shows (the `group` the API sends on each setting). */
export type HubConfigSubtopic = AdminSubtopic & { group: string };

/**
 * Hub Config's parts: one per settings group, each its own page at `/hub-config/<id>`, in rail
 * (alphabetical) order. `group` is the backend's group id verbatim (the registry's
 * `HUB_SETTING_GROUPS` in adhbackend's `lib/hubSettings/registry.ts`), which the pane filters on.
 * `id` is the page's URL segment, always kebab-case, so it matches `group` only where the backend
 * id is already a single lower-case word (`webSearch` is the page `/hub-config/web-search`).
 *
 * Static, not derived from the settings the API returns: each part is an
 * app/(admin)/hub-config/<id>/page.tsx file (the admin site's admin-pages test holds the two in
 * step), and the rail lists the parts before the settings have loaded. The API sends group ids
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

// Seventeen sections in one flat rail was too many to scan, so the rail is two levels: these
// categories, then the sections filed under the chosen one. Alphabetical by label — and
// adminTopics.test.ts fails on any list here that is not, so a new entry cannot drift the order.
export const ADMIN_CATEGORIES: AdminCategory[] = [
  {
    id: "access",
    label: "Access",
    description: "Accounts, operators, invitations, your sign-in security, and the audit trails",
    icon: UserCog,
  },
  {
    id: "ai-processing",
    label: "AI Processing",
    description: "Processing nodes, their configs, and LLM providers",
    icon: BrainCircuit,
  },
  {
    id: "communication",
    label: "Communication",
    description: "Messages sent and feedback received",
    icon: MessagesSquare,
  },
  {
    id: "configuration",
    label: "Configuration",
    description: "Sign-in, flags, hub settings, config values, sync and held names",
    icon: Settings2,
  },
  {
    id: "usage-costs",
    label: "Usage & Costs",
    description: "Traffic, limits, and what the platform costs to run",
    icon: Wallet,
  },
];

// The admin console's sections, alphabetical by label (the rail shows each category's members in
// this order). There is deliberately no "Dashboard" row: the bare landing IS the stack's topic
// overview, so a Dashboard topic would only point back at the overview it lives on.
export const ADMIN_TOPICS: AdminTopic[] = [
  {
    id: "ai-nodes",
    category: "ai-processing",
    label: "AI Nodes",
    description: "Deployed processing nodes, their config and logs",
    icon: Cpu,
  },
  {
    // The id stays `llm-providers` (its pane, route and saved links key on it); only the label
    // changed in phase 8, so the operator's catalog reads apart from the workspace's AI Settings.
    id: "llm-providers",
    category: "ai-processing",
    label: "AI Providers",
    description: "Provider-template catalog personas connect to",
    icon: Cable,
  },
  {
    id: "audit",
    category: "access",
    label: "Audit",
    description: "Access & role change history",
    icon: ScrollText,
  },
  {
    id: "authentication",
    category: "configuration",
    label: "Authentication",
    description: "Providers and access management",
    icon: Shield,
  },
  {
    id: "breakdown",
    category: "usage-costs",
    label: "Breakdown",
    description: "Usage and cost per organization, ecosystem, user or persona",
    icon: ChartPie,
  },
  {
    id: "costs",
    category: "usage-costs",
    label: "Costs",
    description: "Run rate, cost items, and the prices behind them",
    icon: Receipt,
  },
  {
    id: "customer-data",
    category: "access",
    label: "Customer Data Access",
    description: "Ask permission to see a customer's data, open it in an emergency, and see what was viewed",
    icon: LifeBuoy,
    subtopics: CUSTOMER_DATA_SUBTOPICS,
    overviewHelp: CUSTOMER_DATA_OVERVIEW,
  },
  {
    id: "feature-flags",
    category: "configuration",
    label: "Feature Flags",
    description: "Toggle platform features on and off",
    icon: Flag,
  },
  {
    id: "feedback",
    category: "communication",
    label: "Feedback",
    description: "Review user submissions",
    icon: MessageCircle,
  },
  {
    id: "hub-config",
    category: "configuration",
    label: "Hub Config",
    description: "How the hub's backend behaves: job intervals, limits and providers",
    icon: ServerCog,
    subtopics: HUB_CONFIG_SUBTOPICS,
    overviewHelp: HUB_CONFIG_OVERVIEW,
  },
  {
    id: "invitations",
    category: "access",
    label: "Invitations",
    description: "Requests, pending, and sent invites",
    icon: Mail,
  },
  {
    id: "messaging",
    category: "communication",
    label: "Messaging",
    description: "Send and track messages",
    icon: MessageSquare,
  },
  {
    id: "operator-access",
    category: "access",
    label: "Operator Access",
    description: "Every request made with operator access, and who made it",
    icon: Eye,
  },
  {
    id: "operators",
    category: "access",
    label: "Operators",
    description: "Who can sign in to this console, and who holds admin",
    icon: UserCheck,
  },
  {
    id: "processing-configs",
    category: "ai-processing",
    label: "Processing Configs",
    description: "LLM config sets that processing jobs run on",
    icon: SlidersHorizontal,
  },
  {
    id: "reserved-identifiers",
    category: "configuration",
    label: "Reserved Identifiers",
    description: "Names held with nothing using them",
    icon: KeyRound,
  },
  {
    id: "security",
    category: "access",
    label: "Security",
    description: "Your passkeys, authenticator app and recovery codes",
    icon: LockKeyhole,
  },
  {
    id: "server-bags",
    category: "configuration",
    label: "Server Bags",
    description: "Global key → JSON config values",
    icon: Boxes,
  },
  {
    id: "sync",
    category: "configuration",
    label: "Sync Tables",
    description: "Per-ecosystem offline-sync table enrollment",
    icon: FolderSync,
  },
  {
    id: "usage",
    category: "usage-costs",
    label: "Usage Limits",
    description: "Metering tiers and the enforcement switch",
    icon: Gauge,
  },
  {
    id: "usage-overview",
    category: "usage-costs",
    label: "Usage Overview",
    description: "Platform traffic, time, tokens and direct cost over time",
    icon: ChartLine,
  },
  { id: "users", category: "access", label: "Users", description: "Manage accounts and roles", icon: Users },
];

/** The sections filed under one category, in rail (alphabetical) order. */
export function adminTopicsIn(category: AdminCategoryId): AdminTopic[] {
  return ADMIN_TOPICS.filter((t) => t.category === category);
}

/** The category a section is filed under — how a URL that names only the section opens the
 *  right category above it. */
export function adminCategoryOf(topicId: AdminTopicId): AdminCategoryId {
  // Every id in the union has a row (adminTopics.test.ts asserts it via ADMIN_PANES' exhaustive
  // record), so a miss is a broken table — throw, never guess a category.
  const topic = ADMIN_TOPICS.find((t) => t.id === topicId);
  if (!topic) throw new Error(`adminCategoryOf: no admin topic "${topicId}"`);
  return topic.category;
}

/**
 * The rail's category selection, for a host whose URL names only the SECTION (the admin site's
 * AdminShell).
 *
 * With a section open, its category is the one selected: read off the section, so a deep link or
 * a back button lands with the right category open. With none open, it is whichever category the
 * operator last chose — and closing a section leaves its category open, so they go back to its
 * siblings rather than the top of the rail.
 *
 * `leaveTopic` closes the open section (the host's guarded navigation to its base path) and
 * resolves to whether it did — false when the unsaved-changes guard said stay. Choosing another
 * category while a section is open has to close the section, since a section can only sit under
 * its own category; if the guard refuses, nothing moves.
 *
 * Plain component state. The admin site keeps its shell in a layout, which survives every route
 * change, so nothing has to outlive the component. (A module-level copy once did, for the hub's
 * `/admin/[[...path]]` page, which Next remounted on each route; that host is gone.)
 */
export function useAdminCategorySelection(
  topicId: AdminTopicId | null,
  leaveTopic: () => Promise<boolean>,
): { selectedId: AdminCategoryId | null; onSelect: (id: string | null) => void } {
  const [chosen, setChosen] = useState<AdminCategoryId | null>(() =>
    topicId ? adminCategoryOf(topicId) : null,
  );
  // Following the open section's category is state adjusted DURING render, React's documented
  // pattern for "reset state when a prop changes" — not an effect, which would paint one frame
  // with the stale category first. It is what keeps a section's category open once it closes.
  const [seenTopic, setSeenTopic] = useState(topicId);
  if (topicId !== seenTopic) {
    setSeenTopic(topicId);
    if (topicId) setChosen(adminCategoryOf(topicId));
  }

  const selectedId = topicId ? adminCategoryOf(topicId) : chosen;

  const onSelect = (id: string | null): void => {
    const next = id === null ? null : ADMIN_CATEGORIES.find((c) => c.id === id)?.id ?? null;
    if (topicId === null) {
      setChosen(next);
      return;
    }
    // Re-choosing the open section's own category leaves the section open.
    if (next === selectedId) return;
    void leaveTopic().then((left) => {
      if (left) setChosen(next);
    });
  };

  return { selectedId, onSelect };
}
