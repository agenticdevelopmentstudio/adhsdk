// The processing-admin API layer at the `authedJson` boundary: every admin call goes to its legacy
// route with the legacy method and a camelCase body, each legacy answer comes back in the `/v1`
// shape the panes read, the dead-job list stays on the public `/v1` route, and the query keys all
// sit under the `processing-admin` prefix.
import { beforeEach, describe, expect, it, vi } from "vitest";

const { authedJson, authedRequest, listAllV1 } = vi.hoisted(() => ({
  authedJson: vi.fn(),
  authedRequest: vi.fn(),
  listAllV1: vi.fn(),
}));
vi.mock("../http", () => ({
  authedJson,
  authedRequest,
  listAllV1,
  unixToIso: (s: number) => new Date(s * 1000).toISOString(),
}));

import {
  PROCESSING_ADMIN_KEY,
  clearDefaultConfigSet,
  createConfigSet,
  createWorkerToken,
  deleteConfigSet,
  deleteNode,
  getNode,
  getProcessingSettings,
  listConfigSets,
  listDeadJobs,
  listNodeLogs,
  listNodes,
  listWorkerTokens,
  processingKeys,
  putProcessingSettings,
  retryDeadJob,
  revokeWorkerToken,
  setDefaultConfigSet,
  updateConfigSet,
} from "../processing";

const ADMIN = "/api/processing/admin";

const legacyConfigSet = {
  id: "cs1",
  name: "Summaries",
  description: null,
  service: { id: "svc1", name: "OpenAI", providerKind: "openai" },
  provider: "openai",
  model: "gpt-x",
  params: { temperature: 0.2, maxOutputTokens: 512, timeoutMs: 30000, outputMode: "json" },
  isDefault: true,
  createdAt: "2026-01-01T00:00:00.000Z",
  updatedAt: "2026-01-02T00:00:00.000Z",
};

const v1ConfigSet = {
  id: "cs1",
  name: "Summaries",
  description: null,
  service: { id: "svc1", name: "OpenAI", provider_kind: "openai" },
  provider: "openai",
  model: "gpt-x",
  params: { temperature: 0.2, max_output_tokens: 512, timeout_ms: 30000, output_mode: "json" },
  is_default: true,
  created: 1767225600,
  updated: 1767312000,
};

const legacyNode = {
  id: "n1",
  kind: "typescript",
  version: "1.0.0",
  host: "worker-1",
  providers: ["openai"],
  config: {},
  online: true,
  firstSeenAt: "2026-01-01T00:00:00Z",
  lastSeenAt: "2026-01-02T00:00:00Z",
  jobsCompleted: 4,
  jobsFailed: 1,
};

const legacyToken = {
  id: "t1",
  name: "railway-staging",
  prefix: "adhw_ab",
  createdAt: "2026-01-01T00:00:00.000Z",
  expiresAt: null,
  lastUsedAt: null,
  nodes: [],
  pool: false,
};

beforeEach(() => {
  authedJson.mockReset();
  authedRequest.mockReset();
  listAllV1.mockReset();
  listAllV1.mockResolvedValue([]);
  authedJson.mockResolvedValue({});
});

describe("each admin call goes to its legacy route, with the legacy method", () => {
  it("config sets", async () => {
    authedJson.mockResolvedValue({ configSets: [] });
    await listConfigSets();
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/config-sets`);

    authedJson.mockResolvedValue(legacyConfigSet);
    await createConfigSet({ name: "n", model: "m" });
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/config-sets`, {
      method: "POST",
      body: JSON.stringify({ name: "n", model: "m" }),
    });

    await updateConfigSet("a b", { name: "n", model: "m" });
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/config-sets/a%20b`, {
      method: "PUT",
      body: JSON.stringify({ name: "n", model: "m" }),
    });

    await setDefaultConfigSet("abc");
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/config-sets/abc/default`, {
      method: "POST",
    });

    await deleteConfigSet("abc");
    expect(authedRequest).toHaveBeenLastCalledWith(`${ADMIN}/config-sets/abc`, {
      method: "DELETE",
    });
    await clearDefaultConfigSet();
    expect(authedRequest).toHaveBeenLastCalledWith(`${ADMIN}/config-sets/default`, {
      method: "DELETE",
    });
  });

  it("nodes and their logs", async () => {
    authedJson.mockResolvedValue({ nodes: [] });
    await listNodes();
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/nodes`);

    authedJson.mockResolvedValue(legacyNode);
    await getNode("n 1");
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/nodes/n%201`);

    await deleteNode("n 1");
    expect(authedRequest).toHaveBeenLastCalledWith(`${ADMIN}/nodes/n%201`, { method: "DELETE" });

    authedJson.mockResolvedValue({ entries: [], nextBefore: null });
    await listNodeLogs("n1");
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/nodes/n1/logs`);
    await listNodeLogs("n1", { level: "error", before: 40, limit: 50 });
    expect(authedJson).toHaveBeenLastCalledWith(
      `${ADMIN}/nodes/n1/logs?level=error&before=40&limit=50`,
    );
  });

  it("settings", async () => {
    authedJson.mockResolvedValue({ logRetentionDays: 30 });
    await getProcessingSettings();
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/settings`);
    await putProcessingSettings({ log_retention_days: 30 });
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/settings`, {
      method: "PUT",
      body: JSON.stringify({ logRetentionDays: 30 }),
    });
  });

  it("worker tokens", async () => {
    authedJson.mockResolvedValue({ workerTokens: [] });
    await listWorkerTokens();
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/worker-tokens`);

    authedJson.mockResolvedValue({ ...legacyToken, token: "adhw_secret" });
    await createWorkerToken({ name: "railway-staging", expires_at: "2027-01-01", pool: true });
    expect(authedJson).toHaveBeenLastCalledWith(`${ADMIN}/worker-tokens`, {
      method: "POST",
      body: JSON.stringify({ name: "railway-staging", expiresAt: "2027-01-01", pool: true }),
    });

    await revokeWorkerToken("a/b");
    expect(authedRequest).toHaveBeenLastCalledWith(`${ADMIN}/worker-tokens/a%2Fb`, {
      method: "DELETE",
    });
  });

  it("a dead-job retry", async () => {
    authedJson.mockResolvedValue({ id: "j/1", status: "queued" });
    await expect(retryDeadJob("j/1")).resolves.toEqual({ id: "j/1", status: "queued" });
    expect(authedJson).toHaveBeenLastCalledWith("/api/processing/jobs/j%2F1/retry", {
      method: "POST",
    });
  });

  it("never touches a /v1 admin route or the /v1 list walker", async () => {
    authedJson.mockResolvedValue({ configSets: [], nodes: [], workerTokens: [] });
    await listConfigSets();
    await listNodes();
    await listWorkerTokens();
    expect(listAllV1).not.toHaveBeenCalled();
    for (const [url] of authedJson.mock.calls) expect(String(url)).not.toContain("/api/v1/");
  });
});

describe("legacy answers come back in the /v1 shape", () => {
  it("a config set: snake_case fields, unix-second times", async () => {
    authedJson.mockResolvedValue({ configSets: [legacyConfigSet] });
    await expect(listConfigSets()).resolves.toEqual([v1ConfigSet]);
    authedJson.mockResolvedValue({ ...legacyConfigSet, service: null });
    await expect(setDefaultConfigSet("cs1")).resolves.toEqual({ ...v1ConfigSet, service: null });
  });

  it("a config set's create body carries the legacy names, and only the fields given", async () => {
    authedJson.mockResolvedValue(legacyConfigSet);
    await createConfigSet({
      name: "n",
      model: "m",
      service_id: null,
      params: { max_output_tokens: 10, output_mode: "schema" },
    });
    const [, init] = authedJson.mock.calls[0];
    expect(JSON.parse(init.body)).toEqual({
      name: "n",
      model: "m",
      serviceId: null,
      params: { maxOutputTokens: 10, outputMode: "schema" },
    });
  });

  it("a node", async () => {
    authedJson.mockResolvedValue({ nodes: [legacyNode] });
    await expect(listNodes()).resolves.toEqual([
      {
        id: "n1",
        kind: "typescript",
        version: "1.0.0",
        host: "worker-1",
        providers: ["openai"],
        config: {},
        online: true,
        first_seen_at: "2026-01-01T00:00:00Z",
        last_seen_at: "2026-01-02T00:00:00Z",
        jobs_completed: 4,
        jobs_failed: 1,
      },
    ]);
  });

  it("a log page, with its cursor as next_before", async () => {
    authedJson.mockResolvedValue({
      entries: [
        {
          id: 7,
          nodeId: "n1",
          occurredAt: "t1",
          receivedAt: "t2",
          level: "warn",
          event: "claim",
          message: "m",
          jobId: null,
          data: null,
        },
      ],
      nextBefore: 7,
    });
    await expect(listNodeLogs("n1")).resolves.toEqual({
      entries: [
        {
          id: 7,
          node_id: "n1",
          occurred_at: "t1",
          received_at: "t2",
          level: "warn",
          event: "claim",
          message: "m",
          job_id: null,
          data: null,
        },
      ],
      next_before: 7,
    });
  });

  it("the settings", async () => {
    authedJson.mockResolvedValue({ logRetentionDays: 14 });
    await expect(getProcessingSettings()).resolves.toEqual({ log_retention_days: 14 });
  });

  it("a worker token, and the created one with its raw value", async () => {
    const v1Token = {
      id: "t1",
      name: "railway-staging",
      prefix: "adhw_ab",
      created: 1767225600,
      expires_at: null,
      last_used_at: null,
      nodes: [],
      pool: false,
    };
    authedJson.mockResolvedValue({ workerTokens: [legacyToken] });
    await expect(listWorkerTokens()).resolves.toEqual([v1Token]);
    authedJson.mockResolvedValue({ ...legacyToken, token: "adhw_secret" });
    await expect(createWorkerToken({ name: "railway-staging" })).resolves.toEqual({
      ...v1Token,
      token: "adhw_secret",
    });
  });
});

describe("the public dead-job list", () => {
  it("stays on /v1/processing/jobs", async () => {
    await listDeadJobs();
    expect(listAllV1).toHaveBeenCalledWith("/api/v1/processing/jobs?status=dead");
  });
});

describe("query keys", () => {
  it("all sit under the processing-admin prefix", () => {
    const keys = [
      processingKeys.configSets(),
      processingKeys.nodes(),
      processingKeys.node("n1"),
      processingKeys.logs("n1", { level: "warn" }),
      processingKeys.settings(),
      processingKeys.workerTokens(),
      processingKeys.deadJobs(),
    ];
    for (const k of keys) expect(k[0]).toBe(PROCESSING_ADMIN_KEY[0]);
  });
});
