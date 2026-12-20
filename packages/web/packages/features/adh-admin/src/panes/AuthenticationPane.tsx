"use client";

import {
  createElement,
  useState,
  useEffect,
  useMemo,
  useCallback,
  useRef,
  type ReactElement,
  type ReactNode,
} from "react";
import { useRouter } from "next/navigation";
import { FeatureTitle } from "@adh-sdk/resource";
import { useQueries, useQuery, useQueryClient } from "@tanstack/react-query";
import { Eye, EyeOff, Plus, Trash2 } from "lucide-react";
import { Button } from "@adh-sdk/ui/components/button";
import { Input } from "@adh-sdk/ui/components/input";
import { Label } from "@adh-sdk/ui/components/label";
import { Checkbox } from "@adh-sdk/ui/components/checkbox";
import { Select } from "@adh-sdk/ui/components/select";
import { Switch } from "@adh-sdk/ui/components/switch";
import { Separator } from "@adh-sdk/ui/components/separator";
import { Disclosure } from "@adh-sdk/ui/components/disclosure";
import { ErrorText } from "@adh-sdk/ui/components/error-text";
import { SectionHeader } from "@adh-sdk/ui/blocks/section-header";
import { Field } from "@adh-sdk/ui/blocks/field";
import { noAutofillProps } from "@adh-sdk/ui/lib/autofill";
import { cn } from "../lib/utils";
import { ConfirmDialog } from "../components/ConfirmDialog";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { UnsavedChangesGuard } from "@adh-sdk/ui/components/unsaved-changes-guard";
import {
  ADMIN_CONSOLE_CLIENT_SLUG,
  useProviders,
  useClients,
  useCreateClient,
  useUpdateClient,
  useDeleteClient,
  useProviderTemplates,
  useCreateProvider,
  useUpdateProvider,
  useDeleteProvider,
  useLinkProvider,
  useUnlinkProvider,
  getClient,
  type AuthSide,
  type ClientShowResponse,
  type ProviderTemplate,
} from "@adh-sdk/adh-admin-api/auth-config";
import { reportUnexpectedAuthError } from "@adh-sdk/auth";
import { OPERATOR_ECOSYSTEM_ID } from "@adh-sdk/adh-admin-api/ecosystem-ids";
import { signInSettingsApi, type SignInSettingsPolicy } from "@adh-sdk/data/ecosystem-config";

/** The query key a platform location's sign-in settings are read under in this pane. */
export const signInSettingsQueryKey = (location: "admin" | "hub") =>
  ["admin", "sign-in-settings", location] as const;

/** Whether a location's sign-in settings allow a provider: `allowedProviders` null is every one. */
function allowedAt(settings: SignInSettingsPolicy | undefined, slug: string): boolean {
  return settings?.allowedProviders == null || settings.allowedProviders.includes(slug);
}

function SecretInput({
  id,
  value,
  onChange,
  disabled,
  placeholder,
  className,
}: {
  id: string;
  value: string;
  onChange: (v: string) => void;
  disabled?: boolean;
  placeholder?: string;
  className?: string;
}) {
  const [visible, setVisible] = useState(false);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    return () => {
      if (timerRef.current) clearTimeout(timerRef.current);
    };
  }, []);

  function toggle() {
    if (visible) {
      if (timerRef.current) clearTimeout(timerRef.current);
      timerRef.current = null;
      setVisible(false);
      return;
    }
    setVisible(true);
    if (timerRef.current) clearTimeout(timerRef.current);
    timerRef.current = setTimeout(() => {
      setVisible(false);
      timerRef.current = null;
    }, 5000);
  }

  return (
    <div className="relative">
      <Input
        id={id}
        type={visible ? "text" : "password"}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        disabled={disabled}
        placeholder={placeholder}
        className={cn(className, "pr-10")}
      />
      {/* `icon-sm` (size-7) rather than `icon` (size-8): the Input above reserves a
          `pr-10` gutter, and 8px of `right-2` plus a 32px box fills it exactly, leaving
          the glyph flush against the border. `tabIndex={-1}` stays — the reveal is a
          convenience on the field it decorates, not a tab stop between fields. */}
      <Button
        type="button"
        variant="ghost"
        size="icon-sm"
        onClick={toggle}
        disabled={disabled || !value}
        tabIndex={-1}
        aria-label={visible ? "Hide secret" : "Show secret for 5 seconds"}
        className="absolute right-2 top-1/2 -translate-y-1/2 text-muted-foreground"
      >
        {visible ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
      </Button>
    </div>
  );
}

type RowStatus = "existing" | "new" | "deleted";

function normalizeOrigins(origins: readonly string[]): string[] {
  return origins.map((o) => o.trim()).filter((o) => o.length > 0);
}

function originsEqual(a: readonly string[], b: readonly string[]): boolean {
  if (a.length !== b.length) return false;
  const sa = [...a].sort();
  const sb = [...b].sort();
  return sa.every((v, i) => v === sb[i]);
}

interface EntryPointDraft {
  localId: string;
  originalSlug: string | null;
  slug: string;
  name: string;
  origins: string[];
  /** The deployment sets these origins, so they are shown but not edited. */
  originsManaged: boolean;
  status: RowStatus;
}

interface SecretJwtDraft {
  teamId: string;
  keyId: string;
}

type IdentityMapping = ProviderTemplate["identity_mapping"];

function secretJwtDraft(mapping: IdentityMapping | undefined): SecretJwtDraft | null {
  const jwt = mapping?.client_secret_jwt;
  return jwt ? { teamId: jwt.team_id, keyId: jwt.key_id } : null;
}

/** The mapping with the admin's keys in it. A blank key is the backend's to refuse. */
function withSecretJwt(
  mapping: IdentityMapping,
  draft: SecretJwtDraft | null,
): IdentityMapping {
  if (!mapping.client_secret_jwt || !draft) return mapping;
  return {
    ...mapping,
    client_secret_jwt: {
      ...mapping.client_secret_jwt,
      team_id: draft.teamId.trim(),
      key_id: draft.keyId.trim(),
    },
  };
}

interface ProviderDraft {
  localId: string;
  originalSlug: string | null;
  slug: string;
  templateSlug: string | null;
  name: string;
  clientId: string;
  clientSecret: string;
  /** The account's keys, for a provider whose client secret is a JWT minted from a private key. */
  secretJwt: SecretJwtDraft | null;
  /** The provider is on in THIS side's location's sign-in settings (`allowedProviders`): the hub
   *  site's on the hub side, the admin site's on the console side. The switch is "Enabled
   *  globally" on the hub side and the "Off for every entry point" note on the console side. */
  globallyEnabled: boolean;
  /** The provider is on in the admin site's sign-in settings, which is what lets an operator sign
   *  in with it. Equal to `globallyEnabled` on the console side; read alone on the hub side, for
   *  the guard on an operator entry point's last way in. */
  adminEnabled: boolean;
  enabledForEntryPoint: Record<string, boolean>;
  status: RowStatus;
}

interface AuthSnapshot {
  entryPoints: EntryPointDraft[];
  providers: ProviderDraft[];
}

/** Whether an entry point belongs to the operator realm: its default ecosystem is the Operators
 *  ecosystem. Told by `default_ecosystem_id` and never by slug, so the console's `admin`, the
 *  `adh-admin` client and any later operator-realm client are all caught, and a hub client whose
 *  slug merely looks like an admin one is not. A client with no default ecosystem is the hub's.
 *  The two sides partition the clients on it: the hub side lists none of them, and the console
 *  side lists every one of them and nothing else. */
export function isOperatorRealmClient(c: { default_ecosystem_id?: string | null }): boolean {
  return c.default_ecosystem_id === OPERATOR_ECOSYSTEM_ID;
}

/** Why an operator entry point's one remaining sign-in method has no working Remove; shown under
 *  that entry point's list and named by that button's `aria-describedby`. */
const LAST_METHOD_REASON =
  "This entry point needs at least one sign-in method. Add another before removing this one.";
/** The reason's element id, one per operator entry point, since each has its own list. */
const lastMethodReasonId = (ep: EntryPointDraft): string => `operator-last-sign-in-method-${ep.localId}`;
/** The same, when several are linked but only one of them is on globally. */
const LAST_WAY_IN_REASON =
  "This entry point needs at least one sign-in method that is on. Add another before removing the only one that is.";
/** Hub side: marks a provider an operator-realm client is linked to, shown in its card's header. */
const USED_BY_CONSOLE_NOTE = "Operators sign in with this";
/** Hub side: why such a provider cannot be deleted or switched off globally just now. */
const CONSOLE_LAST_WAY_IN_REASON =
  "This is the only working sign-in method of an operator entry point, so it cannot be deleted or turned off. Give that entry point another in Admin Configuration first.";

/** The name an operator entry point is shown and labelled by. */
const entryPointLabel = (ep: EntryPointDraft): string => ep.name || ep.slug;

/**
 * The providers an operator could sign in to one operator-realm entry point with, as the draft
 * stands: linked to it, on globally, and not marked for deletion. Both sides guard this one count
 * for every operator-realm entry point, each supplying its own reading of "linked" (the console
 * side's is the draft, the hub side's the links as loaded).
 */
function consoleWaysIn(
  providers: readonly ProviderDraft[],
  linked: (p: ProviderDraft) => boolean,
): ProviderDraft[] {
  return providers.filter(
    (p) => linked(p) && p.adminEnabled && p.status !== "deleted",
  );
}

/** A read that ended in an error with nothing to show for it. A refetch that fails over data
 *  already on screen is not a failed load: the pane keeps what it has. */
function loadFailure(q: { data?: unknown; error?: unknown }): string | null {
  if (q.error == null || q.data !== undefined) return null;
  return q.error instanceof Error ? q.error.message : String(q.error);
}

/**
 * The authentication settings of one side (D4 of the admin-workspaces phase 2 design).
 * `side="console"` is Admin Configuration's half: every operator-realm entry point
 * ({@link isOperatorRealmClient}; the console's own `admin` first, then `adh-admin` and any
 * other), each read-only, with the sign-in methods linked to it. `side="hub"` is Hub Configuration's half: every entry point
 * outside the operator realm ({@link isOperatorRealmClient}), and the identity providers. Each is
 * the OAuth part of its workspace's Settings topic: titled OAuth, with no topic list of its own. The side narrows the entry points the snapshot holds, and
 * the one save follows from the snapshot, so neither side can write the other's rows.
 */
export function AuthenticationPane({
  side,
  help,
}: {
  side: AuthSide;
  help?: ReactNode;
}): ReactElement {
  const router = useRouter();
  const providersQ = useProviders();
  const clientsQ = useClients();
  // The sign-in settings of both platform locations (operators only, as this pane is). This side's
  // own location answers each provider's switch; the admin site's also answers, on the hub side,
  // which providers operators can sign in with.
  const hubSettingsQ = useQuery({
    queryKey: signInSettingsQueryKey("hub"),
    queryFn: () => signInSettingsApi.read({ location: "hub" }),
  });
  const adminSettingsQ = useQuery({
    queryKey: signInSettingsQueryKey("admin"),
    queryFn: () => signInSettingsApi.read({ location: "admin" }),
  });
  const sideSettingsQ = side === "hub" ? hubSettingsQ : adminSettingsQ;
  const templatesQ = useProviderTemplates();
  const qc = useQueryClient();

  // The entry points this side holds. Everything below — the detail queries (indexed parallel
  // to this list), the snapshot, the provider cards' checkboxes and the save — is built from it.
  // The operator-realm clients, looked up in the UNFILTERED list: whether a live row is marked
  // internal is not something code settles, and that filter must not be able to empty the console
  // side. The console's own `admin` first, the rest by name, as every list an operator sees is.
  const operatorClients = useMemo(
    () =>
      (clientsQ.data ?? [])
        .filter(isOperatorRealmClient)
        .sort((a, b) =>
          a.slug === ADMIN_CONSOLE_CLIENT_SLUG
            ? -1
            : b.slug === ADMIN_CONSOLE_CLIENT_SLUG
              ? 1
              : a.name.localeCompare(b.name),
        ),
    [clientsQ.data],
  );
  const listedClients = useMemo(
    () =>
      side === "console"
        ? operatorClients
        : (clientsQ.data ?? []).filter((c) => !c.is_internal && !isOperatorRealmClient(c)),
    [clientsQ.data, operatorClients, side],
  );

  // The hub side also READS every operator-realm client, though it lists and writes none of them:
  // deleting a provider or switching it off globally reaches their sign-in, and only these details
  // say which providers each is linked to. They are appended, so the indexes of `listedClients`
  // still line up with the queries below, and operator client `j` is query
  // `listedClients.length + j`. Same query keys as the console side's.
  const operatorLinksFrom = side === "hub" ? listedClients.length : -1;
  const detailSlugs = useMemo(() => {
    const slugs = listedClients.map((c) => c.slug);
    return side === "hub" ? [...slugs, ...operatorClients.map((c) => c.slug)] : slugs;
  }, [listedClients, operatorClients, side]);

  const clientDetailsQueries = useQueries({
    queries: detailSlugs.map((slug) => ({
      queryKey: ["admin", "oauth", "clients", slug],
      queryFn: (): Promise<ClientShowResponse> => getClient(slug),
    })),
  });

  const allLoaded =
    !providersQ.isLoading &&
    !clientsQ.isLoading &&
    !hubSettingsQ.isLoading &&
    !adminSettingsQ.isLoading &&
    !templatesQ.isLoading &&
    clientDetailsQueries.every((q) => !q.isLoading);

  // Provider templates are left out on purpose: they only feed "+ Add provider", which already
  // disables itself without them.
  const loadError =
    loadFailure(clientsQ) ??
    loadFailure(providersQ) ??
    loadFailure(hubSettingsQ) ??
    loadFailure(adminSettingsQ) ??
    clientDetailsQueries.map(loadFailure).find((message) => message !== null) ??
    null;

  const buildSnapshot = useCallback((): AuthSnapshot => {
    const eps: EntryPointDraft[] = listedClients.map((c) => ({
      localId: c.slug,
      originalSlug: c.slug,
      slug: c.slug,
      name: c.name,
      origins: [...c.allowed_return_origins],
      originsManaged: c.origins_managed,
      status: "existing",
    }));

    const provs: ProviderDraft[] = (providersQ.data ?? []).map((p) => {
      const enabledForEntryPoint: Record<string, boolean> = {};
      for (const ep of eps) {
        if (!ep.originalSlug) continue;
        const i = listedClients.findIndex((c) => c.slug === ep.originalSlug);
        const linked =
          clientDetailsQueries[i]?.data?.providers.some(
            (lp) => lp.slug === p.slug,
          ) ?? false;
        enabledForEntryPoint[ep.localId] = linked;
      }
      return {
        localId: p.slug,
        originalSlug: p.slug,
        slug: p.slug,
        templateSlug: null,
        name: p.name,
        clientId: p.client_id,
        clientSecret: "",
        secretJwt: secretJwtDraft(p.identity_mapping),
        globallyEnabled: allowedAt(sideSettingsQ.data, p.slug),
        adminEnabled: allowedAt(adminSettingsQ.data, p.slug),
        enabledForEntryPoint,
        status: "existing",
      };
    });

    return { entryPoints: eps, providers: provs };
  }, [listedClients, providersQ.data, sideSettingsQ.data, adminSettingsQ.data, clientDetailsQueries]);

  const [snapshot, setSnapshot] = useState<AuthSnapshot | null>(null);
  const [isDirty, setIsDirty] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [discardOpen, setDiscardOpen] = useState(false);

  useEffect(() => {
    // A failed read is "not loading" too, so without the second check a snapshot would be built
    // from the holes it left: entry points with no links, or no entry points at all.
    if (allLoaded && loadError === null && snapshot === null) {
      setSnapshot(buildSnapshot());
    }
  }, [allLoaded, loadError, snapshot, buildSnapshot]);

  function markDirty() {
    setIsDirty(true);
    setSaveError(null);
  }

  function updateEntryPoint(localId: string, patch: Partial<EntryPointDraft>) {
    if (!snapshot) return;
    setSnapshot({
      ...snapshot,
      entryPoints: snapshot.entryPoints.map((ep) =>
        ep.localId === localId ? { ...ep, ...patch } : ep,
      ),
    });
    markDirty();
  }

  function updateProvider(localId: string, patch: Partial<ProviderDraft>) {
    if (!snapshot) return;
    setSnapshot({
      ...snapshot,
      providers: snapshot.providers.map((p) =>
        p.localId === localId ? { ...p, ...patch } : p,
      ),
    });
    markDirty();
  }

  function addEntryPoint() {
    if (!snapshot) return;
    setSnapshot({
      ...snapshot,
      entryPoints: [
        ...snapshot.entryPoints,
        {
          localId: `new-ep-${Date.now()}`,
          originalSlug: null,
          slug: "",
          name: "",
          origins: [""],
          originsManaged: false,
          status: "new",
        },
      ],
    });
    markDirty();
  }

  function addProvider() {
    if (!snapshot) return;
    const templates = Object.values(templatesQ.data?.templates ?? {});
    const first = templates[0];
    if (!first) return;
    const enabledForEntryPoint: Record<string, boolean> = {};
    for (const ep of snapshot.entryPoints) {
      if (ep.status !== "deleted") enabledForEntryPoint[ep.localId] = false;
    }
    setSnapshot({
      ...snapshot,
      providers: [
        ...snapshot.providers,
        {
          localId: `new-prov-${Date.now()}`,
          originalSlug: null,
          slug: "",
          templateSlug: first.slug,
          name: first.name,
          clientId: "",
          clientSecret: "",
          secretJwt: secretJwtDraft(first.identity_mapping),
          globallyEnabled: true,
          adminEnabled: allowedAt(adminSettingsQ.data, ""),
          enabledForEntryPoint,
          status: "new",
        },
      ],
    });
    markDirty();
  }

  function toggleEntryPointDelete(localId: string) {
    if (!snapshot) return;
    const ep = snapshot.entryPoints.find((e) => e.localId === localId);
    if (!ep) return;
    if (ep.status === "new") {
      setSnapshot({
        ...snapshot,
        entryPoints: snapshot.entryPoints.filter((e) => e.localId !== localId),
      });
    } else {
      updateEntryPoint(localId, {
        status: ep.status === "deleted" ? "existing" : "deleted",
      });
      return;
    }
    markDirty();
  }

  function toggleProviderDelete(localId: string, refuseDelete = false) {
    if (!snapshot) return;
    const p = snapshot.providers.find((pp) => pp.localId === localId);
    if (!p) return;
    // The one place a provider is marked for deletion, so the one place it is refused.
    if (refuseDelete && p.status !== "deleted") return;
    if (p.status === "new") {
      setSnapshot({
        ...snapshot,
        providers: snapshot.providers.filter((pp) => pp.localId !== localId),
      });
    } else {
      updateProvider(localId, {
        status: p.status === "deleted" ? "existing" : "deleted",
      });
      return;
    }
    markDirty();
  }

  function handleCancel() {
    if (isDirty) {
      setDiscardOpen(true);
      return;
    }
    doDiscard();
  }

  function doDiscard() {
    setSnapshot(buildSnapshot());
    setIsDirty(false);
    setSaveError(null);
  }

  const createClient = useCreateClient();
  const updateClient = useUpdateClient();
  const deleteClient = useDeleteClient();
  const createProvider = useCreateProvider();
  const updateProviderMut = useUpdateProvider();
  const deleteProvider = useDeleteProvider();
  const linkProvider = useLinkProvider();
  const unlinkProvider = useUnlinkProvider();

  async function handleSave() {
    if (!snapshot) return;
    setSaving(true);
    setSaveError(null);

    try {
      const origEntryPoints = listedClients;
      const origProviders = providersQ.data ?? [];

      // The console side's only writes are the link and unlink calls at the end. It renders no
      // control that edits what these steps diff, and this check holds that even if one is
      // added: clients, providers and the global switches are Hub Configuration's to write.
      if (side === "hub") {
        for (const ep of snapshot.entryPoints) {
          if (ep.status === "deleted" && ep.originalSlug) {
            await deleteClient.mutateAsync(ep.originalSlug);
          }
        }
        for (const p of snapshot.providers) {
          if (p.status === "deleted" && p.originalSlug) {
            await deleteProvider.mutateAsync(p.originalSlug);
          }
        }

        for (const ep of snapshot.entryPoints) {
          if (ep.status === "new") {
            const slug = ep.slug.trim();
            const origins = normalizeOrigins(ep.origins);
            if (!slug || !ep.name.trim() || origins.length === 0) continue;
            await createClient.mutateAsync({
              slug,
              name: ep.name.trim(),
              allowed_return_origins: origins,
              default_ecosystem_id: slug,
            });
          }
        }
        for (const p of snapshot.providers) {
          if (p.status === "new") {
            const slug = p.slug.trim();
            if (
              !p.templateSlug ||
              !slug ||
              !p.clientId.trim() ||
              !p.clientSecret.trim()
            ) {
              continue;
            }
            const template = templatesQ.data?.templates[p.templateSlug];
            await createProvider.mutateAsync({
              template_slug: p.templateSlug,
              slug,
              client_id: p.clientId.trim(),
              client_secret: p.clientSecret.trim(),
              ...(template?.identity_mapping.client_secret_jwt
                ? { identity_mapping: withSecretJwt(template.identity_mapping, p.secretJwt) }
                : {}),
            });
          }
        }

        for (const ep of snapshot.entryPoints) {
          if (ep.status !== "existing" || !ep.originalSlug) continue;
          const orig = origEntryPoints.find((c) => c.slug === ep.originalSlug);
          if (!orig) continue;
          const slugChanged = orig.slug !== ep.slug.trim() && ep.slug.trim() !== "";
          const nameChanged = orig.name !== ep.name.trim();
          const parsedOrigins = normalizeOrigins(ep.origins);
          const originsChanged = !originsEqual(
            orig.allowed_return_origins,
            parsedOrigins,
          );
          if (slugChanged || nameChanged || originsChanged) {
            await updateClient.mutateAsync({
              slug: ep.originalSlug,
              ...(slugChanged ? { slug: ep.slug.trim() } : {}),
              ...(nameChanged ? { name: ep.name.trim() } : {}),
              ...(originsChanged
                ? { allowedReturnOrigins: parsedOrigins }
                : {}),
            });
          }
        }

        for (const p of snapshot.providers) {
          if (p.status !== "existing" || !p.originalSlug) continue;
          const orig = origProviders.find((op) => op.slug === p.originalSlug);
          if (!orig) continue;
          const slugChanged = orig.slug !== p.slug.trim() && p.slug.trim() !== "";
          const nameChanged = orig.name !== p.name.trim();
          const clientIdChanged = orig.client_id !== p.clientId.trim();
          const secretChanged = p.clientSecret.trim() !== "";
          const origJwt = orig.identity_mapping.client_secret_jwt;
          const secretJwtChanged =
            !!origJwt &&
            !!p.secretJwt &&
            (origJwt.team_id !== p.secretJwt.teamId.trim() ||
              origJwt.key_id !== p.secretJwt.keyId.trim());
          if (slugChanged || nameChanged || clientIdChanged || secretChanged || secretJwtChanged) {
            await updateProviderMut.mutateAsync({
              slug: p.originalSlug,
              ...(slugChanged ? { slug: p.slug.trim() } : {}),
              ...(nameChanged ? { display_name: p.name.trim() } : {}),
              ...(clientIdChanged ? { client_id: p.clientId.trim() } : {}),
              ...(secretChanged ? { client_secret: p.clientSecret.trim() } : {}),
              ...(secretJwtChanged
                ? { identity_mapping: withSecretJwt(orig.identity_mapping, p.secretJwt) }
                : {}),
            });
          }
        }

        // Each provider's "Enabled globally" switch is the hub site's sign-in settings: the
        // providers left on become its `allowedProviders` (null when every one is on), written
        // only when the set changed. Never the admin site's, which is Admin Configuration's.
        const hubSettings = hubSettingsQ.data;
        if (hubSettings) {
          const kept = snapshot.providers.filter((p) => p.status !== "deleted");
          const slugOf = (p: ProviderDraft) => p.slug.trim() || p.originalSlug || "";
          const on = kept.filter((p) => p.globallyEnabled).map(slugOf).filter(Boolean);
          const next = on.length === kept.length ? null : on;
          const before = hubSettings.allowedProviders;
          // A switch flipped; or, with a list stored, a provider added, renamed or deleted (the
          // list names slugs). With null stored, a new or renamed provider is already on.
          const flipped = kept.some(
            (p) => p.status === "existing" && p.globallyEnabled !== allowedAt(hubSettings, p.originalSlug ?? ""),
          );
          const listMoved =
            before !== null &&
            snapshot.providers.some(
              (p) => p.status !== "existing" || (p.originalSlug !== null && slugOf(p) !== p.originalSlug),
            );
          const changed = flipped || listMoved;
          if (changed) {
            await signInSettingsApi.update({ location: "hub" }, { allowedProviders: next });
          }
        }
      }

      for (const p of snapshot.providers) {
        if (p.status === "deleted" || !p.originalSlug) continue;
        const providerSlug = p.slug.trim() || p.originalSlug;
        for (const ep of snapshot.entryPoints) {
          if (ep.status === "deleted" || ep.status === "new" || !ep.originalSlug) {
            continue;
          }
          const i = listedClients.findIndex(
            (c) => c.slug === ep.originalSlug,
          );
          const wasLinked =
            clientDetailsQueries[i]?.data?.providers.some(
              (lp) => lp.slug === p.originalSlug,
            ) ?? false;
          const isLinked = p.enabledForEntryPoint[ep.localId] ?? false;
          const clientSlug = ep.slug.trim() || ep.originalSlug;
          if (wasLinked && !isLinked) {
            await unlinkProvider.mutateAsync({
              clientSlug,
              providerSlug,
            });
          } else if (!wasLinked && isLinked) {
            await linkProvider.mutateAsync({
              clientSlug,
              providerSlug,
            });
          }
        }
      }

      await qc.invalidateQueries({ queryKey: ["admin", "oauth"] });
      await qc.invalidateQueries({ queryKey: ["admin", "sign-in-settings"] });
      setSnapshot(null);
      setIsDirty(false);
    } catch (err) {
      reportUnexpectedAuthError(err, { feature: "authentication-config", step: "save" });
      setSaveError(err instanceof Error ? err.message : "Failed to save.");
    } finally {
      setSaving(false);
    }
  }

  const templatesList = useMemo(
    () => Object.values(templatesQ.data?.templates ?? {}),
    [templatesQ.data],
  );

  if (loadError !== null && !snapshot) {
    return (
      <div className="flex min-h-0 min-w-0 flex-1 flex-col">
        <FeatureTitle title="OAuth" help={help} />
        <div className="space-y-1 px-6 pb-8 pt-2">
          <p className="text-sm text-foreground">
            Couldn&apos;t load the authentication settings
          </p>
          <ErrorText error={loadError} />
        </div>
      </div>
    );
  }

  if (!snapshot) {
    return <p className="text-muted-foreground">Loading...</p>;
  }

  const activeEntryPoints = snapshot.entryPoints.filter(
    (ep) => ep.status !== "deleted" || ep.originalSlug,
  );

  // Every list an operator sees is alphabetical by label; the hub side's cards keep the order
  // the draft holds, since a new provider is appended while it is being filled in.
  const byName = [...snapshot.providers].sort((a, b) => a.name.localeCompare(b.name));
  // Whether one operator-realm entry point is linked to a provider, as a predicate per entry
  // point. The console side edits those links, so it reads the draft (its entry points ARE the
  // operator-realm clients); the hub side cannot change them, so it reads the links each
  // operator-realm client came with, from the details appended after its own.
  const operatorLinkSets: ReadonlySet<string>[] =
    side === "hub"
      ? operatorClients.map(
          (_, j) =>
            new Set(
              (clientDetailsQueries[operatorLinksFrom + j]?.data?.providers ?? []).map((lp) => lp.slug),
            ),
        )
      : [];
  const consoleEntryPoints = side === "console" ? snapshot.entryPoints : [];
  const linkedTo: ((p: ProviderDraft) => boolean)[] =
    side === "console"
      ? consoleEntryPoints.map((ep) => (p: ProviderDraft) => p.enabledForEntryPoint[ep.localId] ?? false)
      : operatorLinkSets.map((links) => (p: ProviderDraft) => p.originalSlug !== null && links.has(p.originalSlug));
  // The one count both sides guard, once per operator-realm entry point: the methods an operator
  // could sign in to it with if the draft were saved. Whichever is the only one left for ANY of
  // them cannot be unlinked from it (console side), deleted or switched off globally (hub side).
  const waysIn = linkedTo.map((linked) => consoleWaysIn(snapshot.providers, linked));
  const lastWayInFor = (i: number, p: ProviderDraft): boolean =>
    (waysIn[i]?.length ?? 0) <= 1 && (waysIn[i]?.includes(p) ?? false);
  /** Hub side: some operator-realm entry point is linked to this provider. */
  const usedByOperators = (p: ProviderDraft): boolean => linkedTo.some((linked) => linked(p));
  /** Hub side: deleting this provider or switching it off would leave some operator-realm entry
   *  point with no way in. */
  const lastWayIn = (p: ProviderDraft): boolean => waysIn.some((_, i) => lastWayInFor(i, p));
  // One operator entry point's sign-in methods are the providers linked to it, and ONLY those: a
  // provider linked to another entry point, or to none, is not one of its methods and is not in
  // its list. Those are offered apart, in its add control, which is how one is linked.
  const signInMethods = (i: number): ProviderDraft[] => byName.filter(linkedTo[i] ?? (() => false));
  // An operator entry point's last sign-in method cannot be removed: with none linked no operator
  // can sign in there, which is the same harm the read-only entry point card prevents. The count
  // is of the draft, so it is what Save would leave linked: removing two of two stops at the
  // second, and adding one frees the other. Nor can the last one that works: a linked method that
  // is off for every entry point signs nobody in, so with several linked the only one still on
  // stays too.
  const lastSignInMethod = (i: number): boolean => signInMethods(i).length <= 1;
  const removeRefused = (i: number, p: ProviderDraft): boolean =>
    lastSignInMethod(i) || lastWayInFor(i, p);
  /** Link or unlink one provider and one operator entry point, in the draft; Save writes it.
   *  The one place such a link changes, so the one place the last unlink is refused. */
  const setLinkedToConsole = (i: number, p: ProviderDraft, linked: boolean): void => {
    const ep = consoleEntryPoints[i];
    if (!ep) return;
    if (!linked && (linkedTo[i]?.(p) ?? false) && removeRefused(i, p)) return;
    updateProvider(p.localId, {
      enabledForEntryPoint: { ...p.enabledForEntryPoint, [ep.localId]: linked },
    });
  };

  const saveBar = (
    <div className="border-t border-border pt-4 mt-4 flex items-center justify-between gap-4">
      {/* A live region for the same reason `EditActionBar` — the toolkit's twin of
          this bar — makes its status cell one: the three branches swap inside a node
          that is always mounted, so the cell is what announces, not the red span.
          `status` (polite), because "All changes saved." shares the slot. */}
      <div role="status" className="text-sm text-muted-foreground">
        {saveError ? (
          <span className="text-destructive">{saveError}</span>
        ) : isDirty ? (
          "You have unsaved changes."
        ) : (
          "All changes saved."
        )}
      </div>
      <div className="flex gap-2">
        <Button variant="outline" onClick={handleCancel} disabled={!isDirty || saving}>
          Cancel
        </Button>
        <Button onClick={handleSave} disabled={!isDirty || saving}>
          {saving ? "Saving..." : "Save"}
        </Button>
      </div>
    </div>
  );

  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <FeatureTitle title="OAuth" help={help} />
      <div className="flex min-h-0 min-w-0 flex-1 flex-col overflow-y-auto px-6 pb-8 pt-2">
      <div className="mb-8">
        <p className="text-sm text-muted-foreground">
          {side === "console"
            ? "How operators sign in: the operator entry points, this console's first, and the sign-in methods enabled for each. Identity providers and every other entry point are in Hub Configuration."
            : "Configure entry points (apps that sign users in here) and identity providers. The operator entry points, this console's among them, are in Admin Configuration."}
        </p>
      </div>

      <div className="pb-8">
          {side === "console" && consoleEntryPoints.length === 0 && (
            // No substitute: another client's settings under this heading would be edited as
            // if they were an operator entry point's.
            <p className="text-sm text-muted-foreground">
              No operator entry point was found
            </p>
          )}

          {side === "console" && consoleEntryPoints.length > 0 && (
            <>
              {consoleEntryPoints.map((ep, i) => {
                const label = entryPointLabel(ep);
                const methods = signInMethods(i);
                const addable = byName.filter((p) => !(linkedTo[i]?.(p) ?? false));
                const reasonId = lastMethodReasonId(ep);
                return (
                  // One block per operator-realm entry point, named by it, so each one's list,
                  // add control and Remove buttons are told apart from the others'.
                  <section key={ep.localId} aria-label={label}>
                    {i > 0 && <Separator className="my-8" />}

                    <section className="mb-10">
                      <SectionHeader title="Entry point" className="mb-3" />
                      <ConsoleEntryPointCard ep={ep} />
                    </section>

                    <section className="mb-10">
                      <SectionHeader title="Sign-in methods" className="mb-3" />

                      {methods.length === 0 && (
                        <p className="text-sm text-muted-foreground">
                          No sign-in method is enabled for this entry point.
                        </p>
                      )}

                      {methods.length > 0 && (
                        <ul aria-label={`Sign-in methods enabled for ${label}`} className="space-y-2">
                          {methods.map((p) => (
                            <li
                              key={p.localId}
                              className="flex items-center justify-between gap-4 rounded-lg border border-border px-3 py-2"
                            >
                              <span className="flex min-w-0 items-baseline gap-2">
                                <span className="truncate text-sm font-medium">{p.name}</span>
                                {/* The switch itself is Hub Configuration's; here it is only the
                                    reason an enabled method still signs nobody in. */}
                                {!p.globallyEnabled && (
                                  <span className="text-xs text-muted-foreground">
                                    Off for every entry point
                                  </span>
                                )}
                              </span>
                              <Button
                                type="button"
                                variant="ghost"
                                size="icon-sm"
                                aria-label={`Remove ${p.name}`}
                                aria-describedby={removeRefused(i, p) ? reasonId : undefined}
                                disabled={removeRefused(i, p)}
                                onClick={() => setLinkedToConsole(i, p, false)}
                                className="shrink-0 text-muted-foreground"
                              >
                                <Trash2 className="size-4" />
                              </Button>
                            </li>
                          ))}
                        </ul>
                      )}

                      {methods.some((p) => removeRefused(i, p)) && (
                        <p id={reasonId} className="mt-2 text-xs text-muted-foreground">
                          {lastSignInMethod(i) ? LAST_METHOD_REASON : LAST_WAY_IN_REASON}
                        </p>
                      )}

                      {/* Apart from the list above, which holds only what is enabled: this is the
                          one way a provider not yet linked to this entry point is named on this
                          page. It always shows its placeholder, since picking a provider moves it
                          into the list. */}
                      {addable.length > 0 && (
                        <div className="mt-4 max-w-xs">
                          <Select
                            aria-label={`Add sign-in method for ${label}`}
                            value=""
                            onChange={(e) => {
                              const picked = addable.find((p) => p.localId === e.target.value);
                              if (picked) setLinkedToConsole(i, picked, true);
                            }}
                          >
                            <option value="">Add sign-in method…</option>
                            {addable.map((p) => (
                              <option key={p.localId} value={p.localId}>
                                {p.name}
                              </option>
                            ))}
                          </Select>
                        </div>
                      )}
                    </section>
                  </section>
                );
              })}

              {saveBar}
            </>
          )}

          {side === "hub" && (
            <>
              <section className="mb-10">
                <SectionHeader
                  title="Entry points"
                  className="mb-3"
                  actions={
                    <Button variant="outline" size="sm" onClick={addEntryPoint}>
                      + Add entry point
                    </Button>
                  }
                />

                {activeEntryPoints.length === 0 && (
                  <p className="text-sm text-muted-foreground">
                    No entry points yet.
                  </p>
                )}

                <div className="space-y-3">
                  {activeEntryPoints.map((ep) => (
                    <EntryPointCard
                      key={ep.localId}
                      ep={ep}
                      onChange={(patch) => updateEntryPoint(ep.localId, patch)}
                      onToggleDelete={() => toggleEntryPointDelete(ep.localId)}
                    />
                  ))}
                </div>
              </section>

              <Separator className="my-8" />

              <section className="mb-10">
                <SectionHeader
                  title="Providers"
                  className="mb-3"
                  actions={
                    <Button
                      variant="outline"
                      size="sm"
                      onClick={addProvider}
                      disabled={!templatesQ.data}
                    >
                      + Add provider
                    </Button>
                  }
                />

                {snapshot.providers.length === 0 && (
                  <p className="text-sm text-muted-foreground">
                    No providers yet.
                  </p>
                )}

                <div className="space-y-3">
                  {snapshot.providers.map((p) => (
                    <ProviderCard
                      key={p.localId}
                      provider={p}
                      entryPoints={snapshot.entryPoints.filter(
                        (ep) => ep.status !== "deleted",
                      )}
                      templates={templatesList}
                      usedByConsole={usedByOperators(p)}
                      consoleLastWayIn={lastWayIn(p)}
                      onChange={(patch) => {
                        // The one place a hub-side edit reaches a provider, so the one place
                        // switching off an operator entry point's last way in is refused.
                        if (patch.globallyEnabled === false && lastWayIn(p)) return;
                        updateProvider(p.localId, patch);
                      }}
                      onToggleDelete={() => toggleProviderDelete(p.localId, lastWayIn(p))}
                    />
                  ))}
                </div>
              </section>

              {saveBar}
            </>
          )}
      </div>

      <UnsavedChangesGuard when={isDirty} onNavigate={(href) => router.push(href)} />

      <AlertModal
        open={discardOpen}
        destructive
        title="Discard all unsaved changes?"
        description="Your edits will be lost. This cannot be undone."
        cancelLabel="Keep editing"
        onCancel={() => setDiscardOpen(false)}
        confirmLabel="Discard"
        onConfirm={() => {
          setDiscardOpen(false);
          doDiscard();
        }}
      />
      </div>
    </div>
  );
}

/** Admin Configuration's Settings > OAuth: the pane pinned to the console's side, which lists
 *  every operator-realm entry point. */
export function AdminAuthenticationPane({ help }: { help?: ReactNode } = {}): ReactElement {
  return createElement(AuthenticationPane, { side: "console", help });
}
AdminAuthenticationPane.displayName = "AuthenticationPane(console)";

/** Hub Configuration's Settings > OAuth: the pane pinned to the hub's side, which lists no
 *  operator-realm entry point. */
export function HubAuthenticationPane({ help }: { help?: ReactNode } = {}): ReactElement {
  return createElement(AuthenticationPane, { side: "hub", help });
}
HubAuthenticationPane.displayName = "AuthenticationPane(hub)";

/**
 * A card heading that becomes editable in place. Deliberately NOT the `Input` and
 * `Button` primitives, and this is the recorded reason rather than an oversight:
 * an in-place editor's whole job is to keep the heading looking like a heading, so
 * that clicking it edits the title you were already reading. `Input` would draw a
 * field shell (border, surface, radius) around the card's title; `Button` would
 * impose `text-sm font-medium`, and its `link` variant would underline on hover,
 * which reads as navigation on something that isn't a link. Both halves therefore
 * inherit the heading's own `text-lg font-semibold text-primary`, and the editing
 * state is marked by the one thing that must change — a bottom rule where the
 * button's is transparent, so the two states are the same height and the title
 * does not jump when you click it.
 */
function EditableTitle({
  value,
  onChange,
  disabled,
  placeholder,
}: {
  value: string;
  onChange: (v: string) => void;
  disabled?: boolean;
  /** Doubles as the field's accessible name — it names the thing ("Provider name"),
   *  which is what the empty state needs and what a screen reader needs. */
  placeholder?: string;
}) {
  const [editing, setEditing] = useState(false);

  useEffect(() => {
    if (disabled) setEditing(false);
  }, [disabled]);

  if (editing) {
    return (
      <input
        /* eslint-disable-next-line jsx-a11y/no-autofocus -- intentional focus-on-open for a user-invoked inline edit field */
        autoFocus
        aria-label={placeholder ?? "Title"}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        onClick={(e) => e.stopPropagation()}
        onBlur={() => setEditing(false)}
        onKeyDown={(e) => {
          if (e.key === "Enter" || e.key === "Escape") setEditing(false);
        }}
        placeholder={placeholder}
        className="text-lg font-semibold text-primary bg-transparent outline-none border-b border-primary/40 w-64"
        {...noAutofillProps}
      />
    );
  }

  return (
    <button
      type="button"
      onClick={(e) => { e.stopPropagation(); setEditing(true); }}
      disabled={disabled}
      className="text-lg font-semibold text-primary text-left truncate hover:opacity-80 transition-opacity disabled:cursor-not-allowed border-b border-transparent"
    >
      {value || <span className="text-muted-foreground italic">{placeholder ?? "Untitled"}</span>}
    </button>
  );
}

/** Return origins shown and not edited: the deployment sets them. */
function ReadOnlyOrigins({ origins }: { origins: readonly string[] }) {
  return (
    <div className="space-y-1.5">
      <Label>Allowed Return Origins</Label>
      <ul className="space-y-1 font-mono text-sm">
        {origins.map((origin) => (
          <li key={origin}>{origin}</li>
        ))}
      </ul>
      <p className="text-xs text-muted-foreground">
        Set by the deployment. A site adds its return origin on its application.
      </p>
    </div>
  );
}

/**
 * An operator-realm entry point (the console's own `admin`, `adh-admin`, ...), read-only. No editor
 * and no delete, whatever the row's `origins_managed` says: the deployment owns the slug and the
 * origins (the backend refuses a change to either), and deleting such a client would end the
 * operators' sign-in through it.
 */
function ConsoleEntryPointCard({ ep }: { ep: EntryPointDraft }) {
  return (
    <Disclosure defaultOpen title={ep.name || ep.slug}>
      <div className="space-y-4">
        <div className="space-y-1.5">
          <Label>Slug</Label>
          <p className="font-mono text-sm">{ep.slug}</p>
        </div>
        <ReadOnlyOrigins origins={ep.origins} />
      </div>
    </Disclosure>
  );
}

function EntryPointCard({
  ep,
  onChange,
  onToggleDelete,
}: {
  ep: EntryPointDraft;
  onChange: (patch: Partial<EntryPointDraft>) => void;
  onToggleDelete: () => void;
}) {
  const deleted = ep.status === "deleted";
  return (
    <Disclosure
      className={cn("transition-opacity", deleted && "opacity-50")}
      defaultOpen={ep.status === "new"}
      title={
        <EditableTitle
          value={ep.name}
          onChange={(v) => onChange({ name: v })}
          disabled={deleted}
          placeholder="Entry point name"
        />
      }
    >
      <div className="space-y-4">
        <Field label="Slug">
          <Input
            value={ep.slug}
            onChange={(e) => onChange({ slug: e.target.value })}
            disabled={deleted}
            placeholder="adh"
            className="font-mono"
          />
        </Field>

        {ep.originsManaged ? (
          <ReadOnlyOrigins origins={ep.origins} />
        ) : (
            <div className="space-y-1.5">
              <div className="flex items-center justify-between">
                <Label>Allowed Return Origins</Label>
                <Button
                  type="button"
                  variant="outline"
                  size="sm"
                  disabled={deleted}
                  onClick={() => onChange({ origins: [...ep.origins, ""] })}
                >
                  <Plus className="size-4 mr-1" />
                  Add Return Origin
                </Button>
              </div>
              <div className="space-y-2">
                {ep.origins.map((origin, i) => (
                  <div
                    key={`${ep.localId}-origin-${i}`}
                    className="flex items-center gap-2"
                  >
                    <Input
                      value={origin}
                      onChange={(e) => {
                        const next = [...ep.origins];
                        next[i] = e.target.value;
                        onChange({ origins: next });
                      }}
                      disabled={deleted}
                      placeholder="https://agenticdeveloperhub.com"
                      className="font-mono flex-1"
                    />
                    <Button
                      type="button"
                      variant="destructive-ghost"
                      size="icon"
                      disabled={deleted || ep.origins.length <= 1}
                      onClick={() => {
                        const next = ep.origins.filter((_, j) => j !== i);
                        onChange({ origins: next.length === 0 ? [""] : next });
                      }}
                      aria-label="Remove return origin"
                      className="shrink-0"
                    >
                      <Trash2 className="size-4" />
                    </Button>
                  </div>
                ))}
              </div>
            </div>
        )}

        <div className="flex justify-end pt-2">
          {deleted ? (
            <Button variant="outline" size="sm" onClick={onToggleDelete}>
              Restore
            </Button>
          ) : (
            <ConfirmDialog
              title="Delete entry point"
              description={`Are you sure you want to delete "${ep.name || ep.slug || "this entry point"}"? This will take effect when you save.`}
              onConfirm={onToggleDelete}
            />
          )}
        </div>
      </div>
    </Disclosure>
  );
}

function ProviderCard({
  provider,
  entryPoints,
  templates,
  usedByConsole,
  consoleLastWayIn,
  onChange,
  onToggleDelete,
}: {
  provider: ProviderDraft;
  entryPoints: EntryPointDraft[];
  templates: ProviderTemplate[];
  /** An operator-realm entry point (the console's `admin`, `adh-admin`, ...) is linked to this
   *  provider. None of those is among `entryPoints` (they are Admin Configuration's), so this note
   *  is the only place the hub side says so. */
  usedByConsole: boolean;
  /** Deleting this provider or switching it off globally would leave some operator-realm entry
   *  point no way in. */
  consoleLastWayIn: boolean;
  onChange: (patch: Partial<ProviderDraft>) => void;
  onToggleDelete: () => void;
}) {
  const deleted = provider.status === "deleted";
  const isNew = provider.status === "new";
  const secretJwt = provider.secretJwt ?? { teamId: "", keyId: "" };
  const reasonId = `p-console-${provider.localId}`;
  return (
    <Disclosure
      className={cn("transition-opacity", deleted && "opacity-50")}
      defaultOpen={isNew}
      subtitle={usedByConsole ? USED_BY_CONSOLE_NOTE : undefined}
      title={
        <EditableTitle
          value={provider.name}
          onChange={(v) => onChange({ name: v })}
          disabled={deleted}
          placeholder="Provider name"
        />
      }
    >
      <div className="space-y-4">
        {isNew && (
          <Field label="Type">
            <Select
              aria-label="Type"
              value={provider.templateSlug ?? ""}
              onChange={(e) => {
                const t = templates.find((tt) => tt.slug === e.target.value);
                onChange({
                  templateSlug: e.target.value,
                  name: t?.name ?? provider.name,
                  secretJwt: secretJwtDraft(t?.identity_mapping),
                });
              }}
              disabled={deleted}
            >
              {templates.map((t) => (
                <option key={t.slug} value={t.slug}>
                  {t.name}
                </option>
              ))}
            </Select>
          </Field>
        )}

        <Field label="Slug">
          <Input
            value={provider.slug}
            onChange={(e) => onChange({ slug: e.target.value })}
            disabled={deleted}
            placeholder="google"
            className="font-mono"
          />
        </Field>

        <Field label="Client ID">
          <Input
            value={provider.clientId}
            onChange={(e) => onChange({ clientId: e.target.value })}
            disabled={deleted}
            className="font-mono"
          />
        </Field>

        {provider.secretJwt && (
          <>
            <Field label="Team ID">
              <Input
                value={provider.secretJwt.teamId}
                onChange={(e) =>
                  onChange({
                    secretJwt: { ...secretJwt, teamId: e.target.value },
                  })
                }
                disabled={deleted}
                className="font-mono"
              />
            </Field>
            <Field label="Key ID">
              <Input
                value={provider.secretJwt.keyId}
                onChange={(e) =>
                  onChange({
                    secretJwt: { ...secretJwt, keyId: e.target.value },
                  })
                }
                disabled={deleted}
                className="font-mono"
              />
            </Field>
          </>
        )}

        <Field label={provider.secretJwt ? "Private Key" : "Client Secret"}>
          <SecretInput
            id={`p-sec-${provider.localId}`}
            value={provider.clientSecret}
            onChange={(v) => onChange({ clientSecret: v })}
            disabled={deleted}
            placeholder={isNew ? "" : "leave blank to keep current"}
            className="font-mono"
          />
        </Field>

        <Separator />

        <div className="flex items-center justify-between">
          <Label
            htmlFor={`p-global-${provider.localId}`}
            className="cursor-pointer"
          >
            Enabled globally
          </Label>
          <Switch
            id={`p-global-${provider.localId}`}
            checked={provider.globallyEnabled}
            onCheckedChange={(v) => onChange({ globallyEnabled: v })}
            disabled={deleted || consoleLastWayIn}
            aria-describedby={consoleLastWayIn ? reasonId : undefined}
          />
        </div>

        {consoleLastWayIn && (
          <p id={reasonId} className="text-xs text-muted-foreground">
            {CONSOLE_LAST_WAY_IN_REASON}
          </p>
        )}

        {entryPoints.length > 0 && (
          <div className="space-y-2">
            <p className="text-xs text-muted-foreground">
              Enabled for entry points:
            </p>
            <div className="space-y-2 pl-2">
              {entryPoints.map((ep) => {
                const checked =
                  provider.enabledForEntryPoint[ep.localId] ?? false;
                return (
                  <div key={ep.localId} className="flex items-center gap-2">
                    <Checkbox
                      id={`p-ep-${provider.localId}-${ep.localId}`}
                      checked={checked}
                      onCheckedChange={(v) =>
                        onChange({
                          enabledForEntryPoint: {
                            ...provider.enabledForEntryPoint,
                            [ep.localId]: v === true,
                          },
                        })
                      }
                      disabled={deleted || ep.status === "new"}
                    />
                    <Label
                      htmlFor={`p-ep-${provider.localId}-${ep.localId}`}
                      className="cursor-pointer text-sm"
                    >
                      {ep.name || (
                        <span className="text-muted-foreground italic">
                          (unnamed)
                        </span>
                      )}
                      {ep.status === "new" && (
                        <span className="text-xs text-muted-foreground ml-2">
                          — save first to link
                        </span>
                      )}
                    </Label>
                  </div>
                );
              })}
            </div>
          </div>
        )}

        <div className="flex justify-end pt-2">
          {deleted ? (
            <Button variant="outline" size="sm" onClick={onToggleDelete}>
              Restore
            </Button>
          ) : (
            <ConfirmDialog
              title="Delete provider"
              description={`Are you sure you want to delete "${provider.name || provider.slug || "this provider"}"? This will take effect when you save.`}
              onConfirm={onToggleDelete}
              disabled={consoleLastWayIn}
              aria-describedby={consoleLastWayIn ? reasonId : undefined}
            />
          )}
        </div>
      </div>
    </Disclosure>
  );
}
