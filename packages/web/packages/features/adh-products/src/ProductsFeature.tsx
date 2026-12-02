"use client";

import { useMemo, type ReactElement, type ReactNode } from "react";
import {
  Settings,
  AppWindow,
  UsersRound,
  Flag,
  Server,
  Gamepad2,
  Trophy,
  HardDrive,
  Plug,
  MessageCircle,
  LayoutDashboard,
  CreditCard,
  Users,
  MonitorSmartphone,
  Globe,
  School,
  Bell,
  LayoutTemplate,
  Store,
  NotebookText,
  FileText,
  FlaskConical,
  FolderKanban,
  ScrollText,
  RefreshCw,
  ShieldCheck,
  ListChecks,
  Layers,
} from "lucide-react";
import { useProductSite } from "@adh-sdk/data/product-sites";
import { useDetailTitle } from "@adh-sdk/ui/blocks/detail-title";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import type { TopicLeaf } from "@adh-sdk/resource";
import {
  EcosystemsFeature,
  type EcosystemsFeatureProps,
  type EcosystemsTopicConfig,
  type RenderTopicPaneCtx,
} from "@adh-sdk/ecosystems";
import {
  MessagingPane,
  SchemasPane,
  UsersPane,
  ecosystemUsersApi,
  applicationsPrototypeApi,
  type RenderTransferSection,
} from "@adh-sdk/adh-ecosystem-panes";
import { IntegrationsPane } from "@adh-sdk/integrations";
import {
  ClientAuthSettingsPane,
  FeatureFlagsPane,
  ServerBagsPane,
  StorageTokensPanel,
  SyncTablesPane,
  ProductRolesPane,
  SignupListPane,
  SetsPane,
  ProductSitePane,
} from "@adh-sdk/ecosystem-config";
import { AccessPane } from "@adh-sdk/authentication";
import { AdhSitesFeature } from "@adh-sdk/adh-sites";
import { helpFor } from "@adh-sdk/adh/help/store";
import {
  PLACEHOLDER_TOPIC_IDS,
  PRODUCT_MEMBER_MOVES,
  PRODUCT_TOPIC_ALIASES,
  PRODUCT_TOPICS,
  visibleProductTopics,
} from "./topics";
import { ApplicationsGroup } from "./ApplicationsGroup";
import { GamingGroup } from "./GamingGroup";

// The PRODUCTS feature — @adh-sdk/ecosystems's EcosystemsFeature presented as Products
// (each product IS an ecosystem). This file is the composition: it builds the feature's injected
// config from adh's own registries (topic icons, the unified help store, and the config panes the
// feature composes but doesn't own) and renders the package entry with Product labels in
// `listFirst` mode — the items are the ecosystems the WORKSPACE directly OWNS (owner_id = the
// workspace's principal; ownership, never the admin-widened manageable set), presented as rail
// level 0 of the ONE hierarchical topic-detail stack; opening a product shows its topic rail
// (PRODUCT_TOPICS) as the next level.
//
// It is a PACKAGE and not the hub's ProductsTab because agenticdeveloperproducts.com mounts the
// same feature at /home now. The hub keeps a thin wrapper that supplies its own seams.

// One icon per product topic. This map is the rail's own property and travels with
// PRODUCT_TOPICS. The package's test asserts it is TOTAL over PRODUCT_TOPICS, so a topic added
// there without an icon fails rather than rendering a blank cell.
//
// It does NOT agree with the hub's FEATURE_META by construction. FEATURE_META lives in the hub
// SITE, which is not a package and so cannot be imported here at all; for the topics that are
// also workspace-rail features these are two independent copies that happen to match today.
// Changing a glyph in FEATURE_META will not change it here, and no test will notice — change
// both, or the same feature wears different icons depending on whether you reached it from the
// hub rail or from inside a product.
const ICONS: Record<string, ReactNode> = {
  // The hub-data rows (Personal / Organization ecosystems only).
  notebook: <NotebookText size={16} aria-hidden />,
  docs: <FileText size={16} aria-hidden />,
  research: <FlaskConical size={16} aria-hidden />,
  projects: <FolderKanban size={16} aria-hidden />,
  narratives: <ScrollText size={16} aria-hidden />,
  // The Organization ecosystem's Teams: the glyph the hub's `/teams` row has (menu-icons).
  teams: <UsersRound size={16} aria-hidden />,
  storage: <HardDrive size={16} aria-hidden />,
  integrations: <Plug size={16} aria-hidden />,
  messaging: <MessageCircle size={16} aria-hidden />,
  applications: <AppWindow size={16} aria-hidden />,
  dashboards: <LayoutDashboard size={16} aria-hidden />,
  // The "Users" topic keeps id "invitations" for deep-link stability (its members are
  // Users + Requests / Pending users / Invites); a people icon matches the label.
  invitations: <UsersRound size={16} aria-hidden />,
  roles: <ShieldCheck size={16} aria-hidden />,
  "signup-list": <ListChecks size={16} aria-hidden />,
  sets: <Layers size={16} aria-hidden />,
  // The glyph the hub's `/product-site` row has (menu-icons): the product's address.
  "product-site": <Globe size={16} aria-hidden />,
  gaming: <Gamepad2 size={16} aria-hidden />,
  gamification: <Trophy size={16} aria-hidden />,
  "feature-flags": <Flag size={16} aria-hidden />,
  "server-bags": <Server size={16} aria-hidden />,
  sync: <RefreshCw size={16} aria-hidden />,
  billing: <CreditCard size={16} aria-hidden />,
  // The ones that came down from the hub's workspace rail. Each wears the glyph its SITE wears
  // in the site menu (adh/header/menu-icons), which is where the hub's own rail row got its icon
  // from too — so the row looks the same whether you reached it as a workspace feature before or
  // as a product topic now. (Copied, not imported: see the note above about FEATURE_META.)
  communities: <Users size={16} aria-hidden />,
  devices: <MonitorSmartphone size={16} aria-hidden />,
  domains: <Globe size={16} aria-hidden />,
  education: <School size={16} aria-hidden />,
  notifications: <Bell size={16} aria-hidden />,
  sites: <LayoutTemplate size={16} aria-hidden />,
  stores: <Store size={16} aria-hidden />,
  settings: <Settings size={16} aria-hidden />,
};

/** O(1) membership for the switch below — the list is data (topics.ts owns it) and this is the
 *  lookup, so adding a placeholder topic never touches this file. */
const PLACEHOLDERS: ReadonlySet<string> = new Set<string>(PLACEHOLDER_TOPIC_IDS);

/** The one pane every not-yet-built product topic renders. Deliberately says what it is scoped to:
 *  these rows moved from the workspace rail to a PRODUCT, so "for this product" is the part of the
 *  move a reader can otherwise only infer from the URL. */
function ComingSoonPane({ title }: { title?: ReactNode }): ReactElement {
  // Inside a detail stack the topic's name rides the stack's detail strip (see FeatureTitle).
  const { hoisted, portal } = useDetailTitle(title);
  return (
    <section className="flex flex-1 flex-col items-center justify-center gap-2 p-8 text-center">
      {portal}
      {!hoisted && <h2 className="text-lg font-medium text-apt-text">{title}</h2>}
      <p className="font-mono text-sm uppercase tracking-widest text-apt-text-dim">Coming soon</p>
      <p className="max-w-prose text-sm text-apt-text-muted">
        {title} for this product will be configured here.
      </p>
    </section>
  );
}

/** The rail as EcosystemsFeature wants it: PRODUCT_TOPICS with each topic's icon resolved and its
 *  overview-card description sourced from the unified help store (the same `ecosystems/<topic>`
 *  copy the help popovers read). A module constant — nothing about it varies per host. */
export const PRODUCT_TOPIC_CONFIGS: EcosystemsTopicConfig[] = PRODUCT_TOPICS.map((t) => ({
  id: t.id,
  label: t.label,
  icon: ICONS[t.id],
  description: helpFor(`ecosystems/${t.id}`),
  dividerAfter: t.dividerAfter,
  features: "features" in t ? t.features : undefined,
  types: "types" in t ? t.types : undefined,
}));

// The per-product Tokens pane. `ctx` (RenderTopicPaneCtx) carries no workspace slug and the topic
// renderer is a plain function (no hooks), so the slug is threaded from the feature's own prop as
// the OWNER: on an org workspace the product is org-owned, so its tokens must be too (list/mint
// the ORG'S tokens for this product's ecosystem, not the signed-in user's personal ones).
// `ecosystemId` still narrows to this product's bucket ecosystem.
//
// (A "Project" row used to sit at the top of this rail, rendering the product's auto-provisioned
// project. It is gone: Projects is a workspace-level row of its own now, and a product's project
// is reached from there. The auto-provisioning is untouched — only the duplicate rail row went.)

/** The Sites path (the segments below its topic) that the topic's leaf and the leaf below it
 *  hold: `[]`, `[first]` or `[first, second]`. Exported for the package's test. */
export function sitesPathFromLeaf(
  leaf: TopicLeaf | undefined,
  subLeafFor: ((memberId: string) => TopicLeaf) | undefined,
): string[] {
  const first = leaf?.leafId;
  if (!first) return [];
  const second = subLeafFor?.(first).leafId;
  return second ? [first, second] : [first];
}

/** Go to a Sites path by the topic's two leaf segments: the inverse of {@link sitesPathFromLeaf}.
 *  Exported for the package's test. */
export function navigateSitesLeaf(
  segments: readonly string[],
  leaf: TopicLeaf | undefined,
  subLeafFor: ((memberId: string) => TopicLeaf) | undefined,
): void {
  const [first, second] = segments;
  if (!first) leaf?.onSelect(null);
  else if (second && subLeafFor) subLeafFor(first).onSelect(second);
  else leaf?.onSelect(first);
}

/** Exported for the package's own seam test, which asks the REAL switch which topic ids it
 *  claims rather than re-listing them — a hand-kept copy of these cases only ever fails when a
 *  topic is ADDED, and the failure that matters is a case being removed or renamed out from
 *  under a rail row that still exists. Not re-exported from the barrel. */
export function productTopicPaneRenderer({
  workspaceSlug,
  renderTransfer,
  basePath,
}: {
  workspaceSlug: string;
  renderTransfer?: RenderTransferSection;
  /** Where the feature is mounted, for the links one topic's pane makes to another's. Omitted ⇒
   *  no such links. */
  basePath?: string;
}): (topicId: string, ctx: RenderTopicPaneCtx) => ReactNode {
  return function renderProductTopicPane(topicId, ctx) {
    switch (topicId) {
      case "applications":
        // ONE list: the applications, a divider, then Settings (the ecosystem's client auth).
        return (
          <ApplicationsGroup
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            leaf={ctx.leaf}
            subLeafFor={ctx.subLeafFor}
            helpFor={helpFor}
            renderTransfer={renderTransfer}
          />
        );
      case "integrations":
        return (
          <IntegrationsPane
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/integrations")}
            leaf={ctx.leaf}
          />
        );
      case "messaging":
        // Per-product Messaging (email/SMS via this product's own providers). This claim is
        // REQUIRED — a host whose renderFeaturePanel also knows "messaging" would otherwise be
        // asked for it, and (post DM/chat neutralization) the hub's answer is a "coming soon"
        // placeholder rather than this MessagingPane.
        return (
          <MessagingPane
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/messaging")}
            leaf={ctx.leaf}
          />
        );
      case "tokens":
        // The owner's token principals scoped to THIS product's ecosystem: the list is
        // filtered to tokens whose bucket lives in it, and a mint from here binds the
        // new token (and its bucket) to it. The hub's workspace-rail Tokens feature is the
        // same panel unscoped (all the owner's tokens, minting into the default ecosystem).
        return <StorageTokensPanel ecosystemId={ctx.ecosystemId} workspace={workspaceSlug} />;
      case "feature-flags":
        // Per-product feature flags: named on/off toggles this product's apps read.
        return (
          <FeatureFlagsPane
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/feature-flags")}
          />
        );
      case "server-bags":
        // Per-product server bags: arbitrary key → JSON config values for this product.
        return (
          <ServerBagsPane
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/server-bags")}
          />
        );
      case "sync":
        // Offline sync: which catalog tables this product's apps keep on the device. Keyed on
        // the product so a selection never survives a switch to another one.
        return (
          <SyncTablesPane
            key={ctx.ecosystemId}
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/sync")}
          />
        );
      case "gaming":
      case "gamification":
        // Host-owned GROUPS, not single-record panes (design doc §4.2): Gaming's member list
        // depends on the realm's mode, which is data GamingGroup reads itself — the toolkit's
        // own GROUP_IDS/groupMembers stay static and untouched. `helpFor` itself (not a resolved
        // string) is passed through because the group builds several members' worth of help
        // text, where every other case here only ever resolves one.
        return (
          <GamingGroup
            part={topicId}
            ecosystemId={ctx.ecosystemId}
            leaf={ctx.leaf}
            subLeafFor={ctx.subLeafFor}
            helpFor={helpFor}
          />
        );
      // The group-member panes (Storage ▸ Buckets / Access, Users ▸ Users). The
      // help-key mapping is the ORIGINAL, non-uniform one — the Buckets member's help key is
      // "schemas", not "buckets" (a CONTENT key under the `ecosystems/` namespace, not a URL).
      case "buckets":
        return (
          <SchemasPane
            ecosystemId={ctx.ecosystemId}
            workspaceSlug={workspaceSlug}
            title={ctx.title}
            help={helpFor("ecosystems/schemas")}
            leaf={ctx.leaf}
            renderTransfer={renderTransfer}
          />
        );
      case "access":
        return (
          <AccessPane
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/access")}
            leaf={ctx.leaf}
            usersDirectory={ecosystemUsersApi.list}
            applicationsDirectory={applicationsPrototypeApi.list}
          />
        );
      case "users":
        return (
          <UsersPane
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/users")}
            leaf={ctx.leaf}
          />
        );
      case "roles":
        // The product's roles: the Teams roles editor on this ecosystem, plus who holds each.
        // Keyed on the product so a selected role never survives a switch to another one.
        return (
          <ProductRolesPane
            key={ctx.ecosystemId}
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            leaf={ctx.leaf}
          />
        );
      case "signup-list":
        // Who may sign in, and the role each person gets on their first proven sign-in.
        return (
          <SignupListPane
            key={ctx.ecosystemId}
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/signup-list")}
          />
        );
      case "sets":
        // The product's sets: what each grants, generated from the catalog's setEntries.
        return (
          <SetsPane
            key={ctx.ecosystemId}
            ecosystemId={ctx.ecosystemId}
            title={ctx.title}
            help={helpFor("ecosystems/sets")}
          />
        );
      case "product-site":
        // The product's own site: its address, its handle, its /admin console, its admins and its
        // totals. The pane answers "No product selected." itself before the id resolves, so the
        // claim holds without one.
        return (
          <ProductSitePane
            key={ctx.ecosystemId}
            ecosystemId={ctx.ecosystemId}
            productName={ctx.ecosystemName}
            help={helpFor("ecosystems/product-site")}
          />
        );
      // Users ▸ Authentication: the ecosystem's client auth — how its customers sign in and sign up.
      // Its "Only listed people" switch names the Sign-up list row, so it links there.
      case "auth":
        return (
          <ClientAuthSettingsPane
            ecosystemId={ctx.ecosystemId}
            help={helpFor("ecosystems/client-auth")}
            signupListHref={
              basePath && ctx.ecosystemId ? `${basePath}/${ctx.ecosystemId}/signup-list` : undefined
            }
          />
        );
      case "sites":
        // ADH Sites, scoped to THIS ecosystem: its sites, its new site wizard, a site's settings
        // and layout (Mike, 2026-12-02; it was the Coming soon placeholder). AdhSitesFeature's
        // `ecosystemId` asks its host to open it only for the ecosystem's manager.
        // Its path is the topic's two segments below it: `…/sites/<site>/<settings|layout>`.
        // Before the ecosystem resolves there is nothing to scope to; the workspace's own sites
        // would be the wrong answer, so it waits. It waits too until the ecosystem's row says the
        // viewer manages it (`ctx.canManage`): the pane gate lets a pane render while that row is
        // still loading, and AdhSitesFeature takes a named ecosystem as its manager's, so a plain
        // member deep-linking here would get the manager's controls and a wall of 403s. A row that
        // says no is answered here, never declined: declining would fall through to the host's
        // panel for "sites", which is the WORKSPACE's Sites.
        if (!ctx.ecosystemId || ctx.canManage === undefined) return <EmptyState title="Loading…" />;
        if (!ctx.canManage)
          return (
            <EmptyState
              title="You don't manage this ecosystem's sites"
              description="Its sites are managed by the people who manage the ecosystem."
            />
          );
        return (
          <AdhSitesFeature
            key={ctx.ecosystemId}
            workspaceSlug={workspaceSlug}
            ecosystemId={ctx.ecosystemId}
            path={sitesPathFromLeaf(ctx.leaf, ctx.subLeafFor)}
            navigate={(segments) => navigateSitesLeaf(segments, ctx.leaf, ctx.subLeafFor)}
          />
        );
      default:
        // The topics with no surface anywhere yet (PLACEHOLDER_TOPIC_IDS) are answered HERE rather
        // than declined, because declining routes them to a host seam that has nothing to say
        // either — and then both hosts write the same "coming soon" eight times over.
        if (PLACEHOLDERS.has(topicId)) return <ComingSoonPane title={ctx.title} />;
        // Declined — EcosystemsFeature falls through to the host's renderFeaturePanel. The ids
        // that reach it are HOST_RENDERED_TOPIC_IDS (see ./topics), plus "settings", which the
        // feature renders itself and never asks either seam for.
        return null;
    }
  };
}

export interface ProductsFeatureProps {
  /** Where this feature is mounted — `/<slug>/products` on the hub, the workspace-scoped base on
   *  the products site. Supplied rather than derived so a host without a `[slug]` route fails at
   *  the prop seam instead of silently deriving undefined. */
  basePath: string;
  /** The workspace whose OWNED ecosystems are the product list (`listFirst` requires it), and the
   *  owner every per-product pane binds its writes to. */
  workspaceSlug: string;
  /** The workspace `workspaceSlug` names, as the host holds it: it names the organization's row on
   *  the first render. See EcosystemsFeature's `workspace`. */
  workspace?: EcosystemsFeatureProps["workspace"];
  activeTopic?: string;
  activeEcoId?: string;
  activeLeafId?: string;
  /** The 5th URL segment: the deep-linkable inner entity of an open GROUP member. */
  activeMemberEntityId?: string;
  /**
   * The panes for the topics this package does NOT own — exactly
   * {@link HOST_RENDERED_TOPIC_IDS}. REQUIRED, not optional: every one of those topics is on the
   * rail unconditionally, so a host that omitted this would ship blank surfaces with nothing to
   * say so: two rail rows (Dashboards, Billing) plus the Storage group's All Data member, which
   * is reached through the same seam without being a row of its own. Size the work off
   * HOST_RENDERED_TOPIC_IDS, not off this sentence — that list is the contract.
   * The hub passes its workspace feature-panel registry; a feature site passes its own smaller one.
   */
  renderFeaturePanel: (feature: string, opts?: { subLeaf?: TopicLeaf; ecosystemId?: string }) => ReactNode;
  /** Transfer Ownership for an open bucket or application — see {@link RenderTransferSection}.
   *  Omitted ⇒ no transfer section, the honest result for a host that cannot name the
   *  destinations. */
  renderTransfer?: RenderTransferSection;
  /** Transfer Ownership for the PRODUCT itself, on its settings topic. Threaded straight through
   *  to EcosystemSettingsPane — neither this package nor the one below it owns the workspace list
   *  or the mutation. Omitted ⇒ no section, same rule as renderTransfer. */
  renderTransferOwnership?: (ecosystem: { id: string; identifier: string }) => ReactNode;
  /** What one entry of the list is called. Omitted ⇒ Product/Products, the products site's word.
   *  The hub passes Ecosystem/Ecosystems: there this list IS the Ecosystems feature, and the
   *  pane must read what the rail row and the feature picker call it. */
  labels?: { singular: string; plural: string };
}

const PRODUCT_LABELS = { singular: "Product", plural: "Products" } as const;

/**
 * The Products feature. Two hosts: the hub's `/<slug>/products` route (and its /home launcher)
 * and agenticdeveloperproducts.com's workspace route.
 *
 * Everything host-specific arrives as a prop. What is NOT a prop is the part that must be
 * identical on both — the topic rail, its icons, its help copy, and which pane each topic opens.
 * That is the whole reason this is a package: two hosts rendering "the Products feature" from two
 * copies of that switch is two features with one name.
 */
export function ProductsFeature({
  basePath,
  workspaceSlug,
  workspace,
  activeTopic,
  activeEcoId,
  activeLeafId,
  activeMemberEntityId,
  renderFeaturePanel,
  renderTransfer,
  renderTransferOwnership,
  labels = PRODUCT_LABELS,
}: ProductsFeatureProps): ReactElement {
  // Memoized because the hub's version of this switch was a module constant, and closing over
  // `workspaceSlug` is what stopped it being one — rebuilding it every render would hand
  // EcosystemsFeature a new `renderTopicPane` identity on each pass, which is a prop change to a
  // seam that is supposed to be fixed.
  const renderTopicPane = useMemo(
    () => productTopicPaneRenderer({ workspaceSlug, renderTransfer, basePath }),
    [workspaceSlug, renderTransfer, basePath],
  );
  // The open product's site decides which rows the hub keeps (visibleProductTopics): once its
  // /admin console is live, the people rows leave for it. Until the site answers, or if it fails
  // with no answer, every pane stays. The Product site row is drawn either way.
  const { data: productSite } = useProductSite(activeEcoId);
  const consoleLive = productSite?.consoleLive;
  const topics = useMemo(
    () => visibleProductTopics(PRODUCT_TOPIC_CONFIGS, consoleLive === undefined ? undefined : { consoleLive }),
    [consoleLive],
  );
  return (
    <EcosystemsFeature
      basePath={basePath}
      workspaceSlug={workspaceSlug}
      workspace={workspace}
      listFirst
      topics={topics}
      renderFeaturePanel={renderFeaturePanel}
      renderTopicPane={renderTopicPane}
      helpFor={helpFor}
      labels={labels}
      activeTopic={activeTopic}
      activeEcoId={activeEcoId}
      activeLeafId={activeLeafId}
      activeMemberEntityId={activeMemberEntityId}
      renderTransferOwnership={renderTransferOwnership}
      topicAliases={PRODUCT_TOPIC_ALIASES}
      memberMoves={PRODUCT_MEMBER_MOVES}
    />
  );
}
