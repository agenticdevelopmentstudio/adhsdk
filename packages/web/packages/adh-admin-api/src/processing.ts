"use client";

import {
  useInfiniteQuery,
  useMutation,
  useQuery,
  useQueryClient,
} from "@tanstack/react-query";
import { isoToUnix } from "@adh-sdk/auth/client";
import { authedJson, authedRequest, listAllV1, unixToIso } from "./http";
import type { Snaked } from "./insight";
import type { AdminRequestBody, AdminSuccessBody } from "./types";

// ── AI processing: config sets, nodes, logs, retention ──────────────────────
//
// Admin-gated reads and writes over the legacy admin routes of the admin document
// (`/processing/admin/*`, and `/processing/jobs/{id}/retry`), reached as `/api/...` through the
// site's /api rewrite. Those routes answer camelCase, unwrapped bodies; the mappers below turn each
// into the snake_case shape this module has always returned, so the panes see no change. The one
// public read, the dead-job list, stays on `/v1/processing/jobs`. Plain functions at the
// `authedJson` boundary plus a key factory; the panes wrap them in react-query. Types are
// spec-derived so a backend change fails this file's tsc. No LLM key appears anywhere here: a node
// receives the provider key with each claimed job. The one secret this file handles is a worker
// token's raw value, which the backend returns once, on create, and never again.

type AdminConfigSet = AdminSuccessBody<"/processing/admin/config-sets/{id}", "get">;
type AdminConfigSetInput = AdminRequestBody<"/processing/admin/config-sets", "post">;
type AdminConfigSetParams = NonNullable<AdminConfigSetInput["params"]>;
type AdminNode = AdminSuccessBody<"/processing/admin/nodes/{id}", "get">;
type AdminNodeLogPage = AdminSuccessBody<"/processing/admin/nodes/{id}/logs", "get">;
type AdminNodeLog = AdminNodeLogPage["entries"][number];
type AdminSettings = AdminSuccessBody<"/processing/admin/settings", "get">;
type AdminWorkerToken =
  AdminSuccessBody<"/processing/admin/worker-tokens", "get">["workerTokens"][number];
type AdminCreatedWorkerToken = AdminSuccessBody<"/processing/admin/worker-tokens", "post", 201>;
type AdminWorkerTokenInput = AdminRequestBody<"/processing/admin/worker-tokens", "post">;

export interface ConfigSetParams {
  temperature?: number;
  max_output_tokens?: number;
  timeout_ms?: number;
  output_mode?: AdminConfigSetParams["outputMode"];
}
export interface ConfigSet {
  id: string;
  name: string;
  description: string | null;
  /** The personas service this set calls; null = the node's local LLM. */
  service: { id: string; name: string; provider_kind: string } | null;
  provider: AdminConfigSet["provider"];
  model: string;
  params: ConfigSetParams;
  is_default: boolean;
  /** Unix seconds. */
  created: number;
  /** Unix seconds. */
  updated: number;
}
export interface ConfigSetInput {
  name: string;
  model: string;
  description?: string | null;
  service_id?: string | null;
  params?: ConfigSetParams;
}
export type ProcessingNode = Snaked<AdminNode>;
export type NodeLog = Snaked<AdminNodeLog>;
export interface NodeLogPage {
  entries: NodeLog[];
  /** Pass as `before` for the next (older) page; null = no more. */
  next_before: number | null;
}
export type LogLevel = NodeLog["level"];
export type ProcessingSettings = Snaked<AdminSettings>;
export type ConfigSetList = ConfigSet[];
export type NodeList = ProcessingNode[];
export interface WorkerToken {
  id: string;
  name: string;
  prefix: string;
  /** Unix seconds. */
  created: number;
  expires_at: string | null;
  last_used_at: string | null;
  nodes: string[];
  pool: boolean;
}
export interface WorkerTokenInput {
  name: string;
  expires_at?: string | null;
  pool?: boolean;
}
export type WorkerTokenList = WorkerToken[];
/** The create response: the listed token plus its raw value, shown this once. */
export type CreatedWorkerToken = WorkerToken & { token: string };
/** What a dead-job retry answers: the row, back on the queue. */
export type RetriedDeadJob = AdminSuccessBody<"/processing/jobs/{id}/retry", "post">;

/**
 * One dead queue row, as the operator's Retry list shows it. No payload: a step's payload can hold
 * a customer's prompt, and the row's type, error and attempts are all the decision needs.
 */
export interface DeadJob {
  id: string;
  ecosystemId: string;
  jobType: string;
  attempts: number;
  lastError: string | null;
  /** When the row went dead (the backend's timestamp text). */
  failedAt: string;
  targetKind: string;
  targetId: string;
  /** ISO creation time. */
  createdAt: string | null;
}

export interface NodeLogQuery {
  level?: LogLevel;
  before?: number;
  limit?: number;
}

/** Every processing-admin read keys under this prefix (pinned fresh in AdminQueryProvider). */
export const PROCESSING_ADMIN_KEY = ["processing-admin"] as const;

export const processingKeys = {
  configSets: () => [...PROCESSING_ADMIN_KEY, "config-sets"] as const,
  nodes: () => [...PROCESSING_ADMIN_KEY, "nodes"] as const,
  node: (id: string) => [...PROCESSING_ADMIN_KEY, "node", id] as const,
  logs: (id: string, query: Omit<NodeLogQuery, "before"> = {}) =>
    [...PROCESSING_ADMIN_KEY, "logs", id, query] as const,
  settings: () => [...PROCESSING_ADMIN_KEY, "settings"] as const,
  workerTokens: () => [...PROCESSING_ADMIN_KEY, "worker-tokens"] as const,
  deadJobs: () => [...PROCESSING_ADMIN_KEY, "dead-jobs"] as const,
};

const send = (method: string, body?: unknown): RequestInit => ({
  method,
  ...(body === undefined ? {} : { body: JSON.stringify(body) }),
});

// ── The legacy wire shapes, and the mappers to this module's types ─────────

const toParams = (p: AdminConfigSetParams): ConfigSetParams => ({
  temperature: p.temperature,
  max_output_tokens: p.maxOutputTokens,
  timeout_ms: p.timeoutMs,
  output_mode: p.outputMode,
});

const fromParams = (p: ConfigSetParams): AdminConfigSetParams => ({
  temperature: p.temperature,
  maxOutputTokens: p.max_output_tokens,
  timeoutMs: p.timeout_ms,
  outputMode: p.output_mode,
});

/** A legacy config set as the `/v1` shape this module returns (ISO times become unix seconds). */
const toConfigSet = (w: AdminConfigSet): ConfigSet => ({
  id: w.id,
  name: w.name,
  description: w.description,
  service: w.service
    ? { id: w.service.id, name: w.service.name, provider_kind: w.service.providerKind }
    : null,
  provider: w.provider,
  model: w.model,
  params: toParams(w.params),
  is_default: w.isDefault,
  created: isoToUnix(w.createdAt),
  updated: isoToUnix(w.updatedAt),
});

/** The create/update body in the legacy field names. Absent fields stay absent. */
const toConfigSetBody = (input: ConfigSetInput): AdminConfigSetInput => ({
  name: input.name,
  model: input.model,
  ...(input.description !== undefined ? { description: input.description } : {}),
  ...(input.service_id !== undefined ? { serviceId: input.service_id } : {}),
  ...(input.params !== undefined ? { params: fromParams(input.params) } : {}),
});

const toNode = (w: AdminNode): ProcessingNode => ({
  id: w.id,
  kind: w.kind,
  version: w.version,
  host: w.host,
  providers: w.providers,
  config: w.config,
  online: w.online,
  first_seen_at: w.firstSeenAt,
  last_seen_at: w.lastSeenAt,
  jobs_completed: w.jobsCompleted,
  jobs_failed: w.jobsFailed,
});

const toNodeLog = (w: AdminNodeLog): NodeLog => ({
  id: w.id,
  node_id: w.nodeId,
  occurred_at: w.occurredAt,
  received_at: w.receivedAt,
  level: w.level,
  event: w.event,
  message: w.message,
  job_id: w.jobId,
  data: w.data,
});

const toSettings = (w: AdminSettings): ProcessingSettings => ({
  log_retention_days: w.logRetentionDays,
});

const toWorkerToken = (w: AdminWorkerToken): WorkerToken => ({
  id: w.id,
  name: w.name,
  prefix: w.prefix,
  created: isoToUnix(w.createdAt),
  expires_at: w.expiresAt,
  last_used_at: w.lastUsedAt,
  nodes: w.nodes,
  pool: w.pool,
});

const toWorkerTokenBody = (input: WorkerTokenInput): AdminWorkerTokenInput => ({
  name: input.name,
  ...(input.expires_at !== undefined ? { expiresAt: input.expires_at } : {}),
  ...(input.pool !== undefined ? { pool: input.pool } : {}),
});

// ── Calls ───────────────────────────────────────────────────────────────────
//
// The legacy lists are not paged: each answers its whole set in one body.

export const listConfigSets = async (): Promise<ConfigSet[]> =>
  (
    await authedJson<AdminSuccessBody<"/processing/admin/config-sets", "get">>(
      "/api/processing/admin/config-sets",
    )
  ).configSets.map(toConfigSet);
export const createConfigSet = async (input: ConfigSetInput): Promise<ConfigSet> =>
  toConfigSet(
    await authedJson<AdminSuccessBody<"/processing/admin/config-sets", "post", 201>>(
      "/api/processing/admin/config-sets",
      send("POST", toConfigSetBody(input)),
    ),
  );
export const updateConfigSet = async (id: string, input: ConfigSetInput): Promise<ConfigSet> =>
  toConfigSet(
    await authedJson<AdminSuccessBody<"/processing/admin/config-sets/{id}", "put">>(
      `/api/processing/admin/config-sets/${encodeURIComponent(id)}`,
      send("PUT", toConfigSetBody(input)),
    ),
  );
export const deleteConfigSet = (id: string) =>
  authedRequest(`/api/processing/admin/config-sets/${encodeURIComponent(id)}`, send("DELETE"));
export const setDefaultConfigSet = async (id: string): Promise<ConfigSet> =>
  toConfigSet(
    await authedJson<AdminSuccessBody<"/processing/admin/config-sets/{id}/default", "post">>(
      `/api/processing/admin/config-sets/${encodeURIComponent(id)}/default`,
      send("POST"),
    ),
  );
export const clearDefaultConfigSet = () =>
  authedRequest("/api/processing/admin/config-sets/default", send("DELETE"));

export const listNodes = async (): Promise<ProcessingNode[]> =>
  (
    await authedJson<AdminSuccessBody<"/processing/admin/nodes", "get">>(
      "/api/processing/admin/nodes",
    )
  ).nodes.map(toNode);
export const getNode = async (id: string): Promise<ProcessingNode> =>
  toNode(await authedJson<AdminNode>(`/api/processing/admin/nodes/${encodeURIComponent(id)}`));
export const deleteNode = (id: string) =>
  authedRequest(`/api/processing/admin/nodes/${encodeURIComponent(id)}`, send("DELETE"));

/** One page of a node's logs. The legacy route takes the same `level`/`before`/`limit` query. */
export async function listNodeLogs(nodeId: string, query: NodeLogQuery = {}): Promise<NodeLogPage> {
  const params = new URLSearchParams();
  if (query.level) params.set("level", query.level);
  if (query.before !== undefined) params.set("before", String(query.before));
  if (query.limit !== undefined) params.set("limit", String(query.limit));
  const qs = params.toString();
  const page = await authedJson<AdminNodeLogPage>(
    `/api/processing/admin/nodes/${encodeURIComponent(nodeId)}/logs${qs ? `?${qs}` : ""}`,
  );
  return { entries: page.entries.map(toNodeLog), next_before: page.nextBefore };
}

export const getProcessingSettings = async (): Promise<ProcessingSettings> =>
  toSettings(await authedJson<AdminSettings>("/api/processing/admin/settings"));
export const putProcessingSettings = async (
  settings: ProcessingSettings,
): Promise<ProcessingSettings> => {
  const body: AdminRequestBody<"/processing/admin/settings", "put"> = {
    logRetentionDays: settings.log_retention_days,
  };
  return toSettings(
    await authedJson<AdminSuccessBody<"/processing/admin/settings", "put">>(
      "/api/processing/admin/settings",
      send("PUT", body),
    ),
  );
};

export const listWorkerTokens = async (): Promise<WorkerToken[]> =>
  (
    await authedJson<AdminSuccessBody<"/processing/admin/worker-tokens", "get">>(
      "/api/processing/admin/worker-tokens",
    )
  ).workerTokens.map(toWorkerToken);
export const createWorkerToken = async (input: WorkerTokenInput): Promise<CreatedWorkerToken> => {
  const created = await authedJson<AdminCreatedWorkerToken>(
    "/api/processing/admin/worker-tokens",
    send("POST", toWorkerTokenBody(input)),
  );
  return { ...toWorkerToken(created), token: created.token };
};
export const revokeWorkerToken = (id: string) =>
  authedRequest(`/api/processing/admin/worker-tokens/${encodeURIComponent(id)}`, send("DELETE"));

const text = (v: unknown): string => (typeof v === "string" ? v : "");

/**
 * A dead row off the /v1 list. The gateway snake-cases the fields the legacy job schema declares
 * (`job_type`, `target_kind`, `target_id`, `created`) and passes the dead-only ones through as the
 * legacy route wrote them (`ecosystemId`, `lastError`, `failedAt`), while the spec documents them all
 * snake_case; read either spelling so the row survives the gateway settling on one.
 */
export function toDeadJob(w: Record<string, unknown>): DeadJob {
  const pick = (snake: string, camel: string) => (w[snake] !== undefined ? w[snake] : w[camel]);
  const lastError = pick("last_error", "lastError");
  const created = pick("created", "createdAt");
  return {
    id: text(w.id),
    ecosystemId: text(pick("ecosystem_id", "ecosystemId")),
    jobType: text(pick("job_type", "jobType")),
    attempts: typeof w.attempts === "number" ? w.attempts : 0,
    lastError: typeof lastError === "string" && lastError !== "" ? lastError : null,
    failedAt: text(pick("failed_at", "failedAt")),
    targetKind: text(pick("target_kind", "targetKind")),
    targetId: text(pick("target_id", "targetId")),
    createdAt: typeof created === "number" ? unixToIso(created) : typeof created === "string" ? created : null,
  };
}

/** A dead row's death time in ms, for newest-first ordering; unparseable reads as oldest. */
export function deadJobTime(job: DeadJob): number {
  const t = Date.parse(job.failedAt.includes("T") ? job.failedAt : job.failedAt.replace(" ", "T"));
  return Number.isNaN(t) ? 0 : t;
}

/**
 * Every dead queue row across all ecosystems (operator only), newest death first. The backend
 * already orders them so; the sort keeps the order whatever the paging hands back.
 */
export async function listDeadJobs(): Promise<DeadJob[]> {
  const rows = await listAllV1<Record<string, unknown>>("/api/v1/processing/jobs?status=dead");
  return rows.map(toDeadJob).sort((a, b) => deadJobTime(b) - deadJobTime(a));
}

/**
 * Put one dead row back on the queue, through the legacy route. 404 `not_found`, 409 `not_dead`
 * (someone retried it first). The legacy body is `{ id, status }`, already the `/v1` shape.
 */
export const retryDeadJob = async (id: string): Promise<RetriedDeadJob> =>
  await authedJson<AdminSuccessBody<"/processing/jobs/{id}/retry", "post">>(
    `/api/processing/jobs/${encodeURIComponent(id)}/retry`,
    send("POST"),
  );

// ── react-query hooks ───────────────────────────────────────────────────────

export const useConfigSets = () =>
  useQuery({
    queryKey: processingKeys.configSets(),
    queryFn: listConfigSets,
  });

/** Create (no `id`) or update (with `id`) one config set. */
export function useSaveConfigSet() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, input }: { id?: string; input: ConfigSetInput }) =>
      id ? updateConfigSet(id, input) : createConfigSet(input),
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.configSets() }),
  });
}

export function useDeleteConfigSet() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: deleteConfigSet,
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.configSets() }),
  });
}

export function useSetDefaultConfigSet() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: setDefaultConfigSet,
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.configSets() }),
  });
}

export function useClearDefaultConfigSet() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: clearDefaultConfigSet,
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.configSets() }),
  });
}

/** Nodes re-register every 60 s, so a 30 s poll keeps Online/Offline honest without a refresh. */
export const useNodes = () =>
  useQuery({
    queryKey: processingKeys.nodes(),
    queryFn: listNodes,
    refetchInterval: 30_000,
  });

export const NODE_LOG_PAGE_SIZE = 50;

/** One node's logs, newest first; each further page is the older entries after `nextBefore`. */
export const useNodeLogs = (nodeId: string, level?: LogLevel) =>
  useInfiniteQuery({
    queryKey: processingKeys.logs(nodeId, { level }),
    queryFn: ({ pageParam }) =>
      listNodeLogs(nodeId, { level, before: pageParam, limit: NODE_LOG_PAGE_SIZE }),
    initialPageParam: undefined as number | undefined,
    getNextPageParam: (page) => page.next_before ?? undefined,
  });

export function useDeleteNode() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: deleteNode,
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.nodes() }),
  });
}

export const useProcessingSettings = () =>
  useQuery({ queryKey: processingKeys.settings(), queryFn: getProcessingSettings });

export function usePutProcessingSettings() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: putProcessingSettings,
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.settings() }),
  });
}

export const useWorkerTokens = () =>
  useQuery({
    queryKey: processingKeys.workerTokens(),
    queryFn: listWorkerTokens,
  });

export function useCreateWorkerToken() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: createWorkerToken,
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.workerTokens() }),
  });
}

export const useDeadJobs = () =>
  useQuery({
    queryKey: processingKeys.deadJobs(),
    queryFn: listDeadJobs,
  });

/**
 * Retry one dead row. On success the row leaves the cached list at once, then the list is read
 * again; a failure leaves the list as it was, so the row stays beside the shown error.
 */
export function useRetryDeadJob() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: retryDeadJob,
    onSuccess: (_res, id) => {
      qc.setQueryData<DeadJob[]>(processingKeys.deadJobs(), (rows) =>
        rows?.filter((r) => r.id !== id),
      );
      void qc.invalidateQueries({ queryKey: processingKeys.deadJobs() });
    },
  });
}

export function useRevokeWorkerToken() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: revokeWorkerToken,
    onSuccess: () => qc.invalidateQueries({ queryKey: processingKeys.workerTokens() }),
  });
}
