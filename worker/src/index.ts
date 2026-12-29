import { z } from "zod";
import { authenticate, newToken, sha256, verifyAppleIdentity } from "./auth.ts";
import { acknowledge, deleteExpired, listPending } from "./inbox.ts";
import { handleMcp } from "./mcp.ts";
import type { PushEnv } from "./push.ts";

const MAX_BODY_BYTES = 256 * 1024;

const signInBody = z.object({ identityToken: z.string().min(1) });
const deviceBody = z.object({
  token: z.string().regex(/^[0-9a-f]{64,200}$/i),
  // Older builds of the app send "sandbox", Apple's older name for development.
  environment: z
    .enum(["development", "production", "sandbox"])
    .transform((environment) => (environment === "sandbox" ? "development" : environment)),
});
const signOutBody = z.object({ deviceToken: z.string().optional() });

const failure = (status: number, error: string) => Response.json({ error }, { status });
const noContent = () => new Response(null, { status: 204 });

async function parseBody<T>(request: Request, schema: z.ZodType<T>): Promise<T | null> {
  const body = await request.json().catch(() => null);
  return schema.safeParse(body).data ?? null;
}

async function signIn(request: Request, env: PushEnv): Promise<Response> {
  const body = await parseBody(request, signInBody);
  if (!body) return failure(400, "identityToken is required");
  const appleSub = await verifyAppleIdentity(body.identityToken, env.APPLE_BUNDLE_ID);
  if (!appleSub) return failure(401, "Invalid Apple identity token");

  const token = newToken("app");
  const now = Date.now();
  await env.DB.batch([
    env.DB.prepare(
      "INSERT INTO users (id, apple_sub, created_at) VALUES (?, ?, ?) ON CONFLICT (apple_sub) DO NOTHING",
    ).bind(crypto.randomUUID(), appleSub, now),
    env.DB.prepare(
      "INSERT INTO sessions (token_hash, user_id, created_at) SELECT ?, id, ? FROM users WHERE apple_sub = ?",
    ).bind(await sha256(token), now, appleSub),
  ]);
  return Response.json({ token });
}

async function handleApp(request: Request, env: PushEnv, { pathname: path, searchParams }: URL): Promise<Response> {
  const route = `${request.method} ${path}`;
  if (route === "POST /v1/sessions") return signIn(request, env);

  const session = await authenticate(request, env.DB, "sessions");
  if (!session) return failure(401, "Unauthorized");
  const { userId, tokenHash } = session;

  switch (route) {
    case "DELETE /v1/sessions": {
      const body = await parseBody(request, signOutBody);
      await env.DB.batch([
        env.DB.prepare("DELETE FROM sessions WHERE token_hash = ?").bind(tokenHash),
        env.DB.prepare("DELETE FROM devices WHERE token = ? AND user_id = ?").bind(body?.deviceToken ?? "", userId),
      ]);
      return noContent();
    }
    case "DELETE /v1/account":
      await env.DB.prepare("DELETE FROM users WHERE id = ?").bind(userId).run();
      return noContent();
    case "PUT /v1/device": {
      const body = await parseBody(request, deviceBody);
      if (!body) return failure(400, "Invalid device");
      await env.DB.prepare(
        `INSERT INTO devices (token, user_id, environment, updated_at) VALUES (?, ?, ?, ?)
         ON CONFLICT (token) DO UPDATE SET
           user_id = excluded.user_id, environment = excluded.environment, updated_at = excluded.updated_at`,
      )
        .bind(body.token.toLowerCase(), userId, body.environment, Date.now())
        .run();
      return noContent();
    }
    case "GET /v1/mcp-key": {
      const key = await env.DB.prepare("SELECT created_at FROM mcp_keys WHERE user_id = ?").bind(userId).first();
      return Response.json({ exists: key !== null });
    }
    case "POST /v1/mcp-key": {
      const key = newToken("mcp");
      await env.DB.prepare(
        `INSERT INTO mcp_keys (user_id, token_hash, created_at) VALUES (?, ?, ?)
         ON CONFLICT (user_id) DO UPDATE SET token_hash = excluded.token_hash, created_at = excluded.created_at`,
      )
        .bind(userId, await sha256(key), Date.now())
        .run();
      return Response.json({ key });
    }
    case "DELETE /v1/mcp-key":
      await env.DB.prepare("DELETE FROM mcp_keys WHERE user_id = ?").bind(userId).run();
      return noContent();
    case "GET /v1/inbox":
      return Response.json({ items: await listPending(env.DB, userId, searchParams.get("include") === "techniques") });
  }

  const inboxId = path.match(/^\/v1\/inbox\/([0-9a-f-]{36})$/i)?.[1];
  if (request.method === "DELETE" && inboxId) {
    await acknowledge(env.DB, userId, inboxId.toLowerCase());
    return noContent();
  }
  return failure(404, "Not found");
}

/** Enforces the limit on the actual bytes, because Content-Length can be missing. */
async function withBoundedBody(request: Request): Promise<Request | null> {
  if (!request.body) return request;
  if (Number(request.headers.get("Content-Length") ?? 0) > MAX_BODY_BYTES) return null;
  const chunks: Uint8Array[] = [];
  let size = 0;
  for await (const chunk of request.body) {
    size += chunk.byteLength;
    if (size > MAX_BODY_BYTES) return null;
    chunks.push(chunk);
  }
  return new Request(request, { body: await new Blob(chunks).arrayBuffer() });
}

export default {
  async fetch(incoming, env, ctx): Promise<Response> {
    const url = new URL(incoming.url);
    const { pathname } = url;
    const request = await withBoundedBody(incoming);
    if (!request) return failure(413, "Request too large");

    if (pathname === "/mcp") {
      const key = await authenticate(request, env.DB, "mcp_keys");
      if (!key) {
        return Response.json(
          { error: "Missing or invalid Muse key" },
          { status: 401, headers: { "WWW-Authenticate": "Bearer" } },
        );
      }
      return handleMcp(request, env, ctx, key.userId);
    }
    if (pathname.startsWith("/v1/")) return handleApp(request, env, url);
    return failure(404, "Not found");
  },

  async scheduled(_controller, env) {
    await deleteExpired(env.DB);
  },
} satisfies ExportedHandler<PushEnv>;
