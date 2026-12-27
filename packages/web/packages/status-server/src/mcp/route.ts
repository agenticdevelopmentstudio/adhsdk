import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js';
import { RESPONSE_ALREADY_SENT } from '@hono/node-server/utils/response';
import type { HttpBindings } from '@hono/node-server';
import type { OpenAPIHono } from '@hono/zod-openapi';
import type { StatusConfig } from '../config/port';
import type { AuthVars } from '../middleware/auth';
import type { Storage } from '../storage/ports';
import type { ReportSources } from '../report/report-gather';
import { buildMcpServer } from './server';
import { privateCacheControl } from '../auth/cookie';

const MCP_PATH = '/mcp';

/**
 * Hostnames the MCP transport accepts (DNS-rebinding defense). localhost/127.0.0.1
 * for dev; production hosts come from `config.mcpAllowedHosts` (comma-separated,
 * `host:port`, already parsed by the config port).
 */
function allowedHosts(config: StatusConfig): string[] {
  return ['localhost', '127.0.0.1', ...config.mcpAllowedHosts];
}

/** Append every `Set-Cookie` in `prepared` to the raw Node response, keeping any
 *  it already has, and make that response private (`privateCacheControl`), as
 *  requireAuth does for every response the context builds: a response carrying the
 *  session cookie is never shared-cacheable. The transport writes its own headers in
 *  one `writeHead(status, headers)`, whose `Cache-Control` would replace the one set
 *  here, so that value goes through `privateCacheControl` too: its event stream's
 *  `no-cache, no-transform` is sent as `no-cache, no-transform, private`. */
function forwardPreparedCookies(prepared: Headers, outgoing: HttpBindings['outgoing']): void {
  const cookies = prepared.getSetCookie();
  if (cookies.length === 0) return;
  const existing = outgoing.getHeader('Set-Cookie');
  const kept = existing === undefined ? [] : Array.isArray(existing) ? existing : [String(existing)];
  outgoing.setHeader('Set-Cookie', [...kept, ...cookies]);
  outgoing.setHeader('Cache-Control', privateCacheControl(prepared.get('Cache-Control')));
  const writeHead = outgoing.writeHead.bind(outgoing) as (...args: unknown[]) => typeof outgoing;
  outgoing.writeHead = ((...args: unknown[]) => {
    const i = args.findIndex((a, n) => n > 0 && typeof a === 'object' && a !== null && !Array.isArray(a));
    if (i > 0) {
      const headers = { ...(args[i] as Record<string, unknown>) };
      for (const key of Object.keys(headers)) {
        if (key.toLowerCase() === 'cache-control') headers[key] = privateCacheControl(String(headers[key]));
      }
      args[i] = headers;
    }
    return writeHead(...args);
  }) as typeof outgoing.writeHead;
}

/**
 * Mount the stateless Streamable-HTTP MCP transport at `/mcp`. Registered AFTER the
 * app-wide requireAuth seam, so `c.get('tier')` is already resolved (from the session
 * cookie OR an `sts_` bearer) — the tool set the caller sees is `selectTools(tier)`
 * (view → read-only, admin → all), with a fail-closed re-check in every write handler.
 *
 * The SDK's transport writes straight to the raw Node req/res exposed by
 * @hono/node-server as `c.env` HttpBindings, so the handler returns
 * RESPONSE_ALREADY_SENT to tell Hono the response is handled. Hono has already
 * consumed the request stream, so the pre-parsed body is passed through. Because
 * Hono does not build that response, the Set-Cookie headers the context prepared
 * are appended to it by hand first.
 */
export function mountMcp(
  app: OpenAPIHono<{ Variables: AuthVars }>,
  storage: Storage,
  config: StatusConfig,
  report?: ReportSources,
): void {
  app.on(['POST', 'GET', 'DELETE'], MCP_PATH, async (c) => {
    const { incoming, outgoing } = c.env as unknown as HttpBindings;
    const body = await c.req.json().catch(() => undefined);
    const server = buildMcpServer(storage, c.get('tier'), config, report);
    const transport = new StreamableHTTPServerTransport({
      sessionIdGenerator: undefined,
      enableDnsRebindingProtection: true,
      allowedHosts: allowedHosts(config),
    });
    await server.connect(transport);
    // The transport writes the raw Node response, which Hono never merges its
    // prepared headers into — carry the Set-Cookie headers middleware prepared
    // (the status_auth cookie requireAuth re-sets on every signed-in session use)
    // across, adding to any the response already holds.
    forwardPreparedCookies(c.res.headers, outgoing);
    await transport.handleRequest(incoming, outgoing, body);
    return RESPONSE_ALREADY_SENT;
  });
}
