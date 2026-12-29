import { createExecutionContext, waitOnExecutionContext } from "cloudflare:test";
import { env as testEnv } from "cloudflare:workers";
import { exportJWK, exportPKCS8, generateKeyPair, SignJWT } from "jose";
import { afterEach, beforeAll, expect, test, vi } from "vitest";
import worker from "../src/index.ts";
import type { PushEnv } from "../src/push.ts";

const env = { ...testEnv } as unknown as PushEnv;
const apple = await generateKeyPair("RS256");
const deviceToken = "ab".repeat(32);

const recipe = {
  "@context": "https://schema.org",
  "@type": "Recipe",
  name: "Roasted Chestnuts",
  url: "https://www.youtube.com/watch?v=mOhLiYJCwss",
  recipeIngredient: ["Fresh chestnuts", "Salt"],
  recipeInstructions: [{ "@type": "HowToStep", text: "Roast them." }, "Eat."],
  cookTime: "PT40M",
  recipeCuisine: "French",
  keywords: ["winter", "snack"],
  nutrition: { "@type": "NutritionInformation", calories: "180 kcal", sodiumContent: "2 mg" },
};

/** From https://www.youtube.com/watch?v=wui_K72jtp8: tips, without ingredients or servings. */
const technique = {
  "@context": "https://schema.org",
  "@type": "HowTo",
  topic: "cuire-saumon-poele",
  name: "Saumon à la peau croustillante",
  description: "Une peau sèche dans une poêle chaude devient croustillante.",
  steps: [{ "@type": "HowToStep", text: "Séchez la peau." }, "Posez le filet côté peau."],
  mistakes: ["Retourner le filet trop tôt"],
  parameters: [{ "@type": "PropertyValue", name: "Cuisson", value: "La peau se décolle toute seule" }],
  appliesTo: ["saumon"],
  tool: ["Poêle"],
  url: "https://www.youtube.com/watch?v=wui_K72jtp8",
};

let pushes: { url: string; headers: Headers; body: any }[] = [];
let pushReply = () => new Response(null, { status: 200 });

beforeAll(async () => {
  env.APNS_PRIVATE_KEY = await exportPKCS8((await generateKeyPair("ES256", { extractable: true })).privateKey);
  const jwk = { ...(await exportJWK(apple.publicKey)), kid: "apple", alg: "RS256", use: "sig" };
  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const request = new Request(input as RequestInfo, init as RequestInit);
    if (request.url === "https://appleid.apple.com/auth/keys") return Response.json({ keys: [jwk] });
    if (new URL(request.url).hostname.endsWith("push.apple.com")) {
      pushes.push({ url: request.url, headers: request.headers, body: await request.json() });
      return pushReply();
    }
    throw new Error(`Unexpected request to ${request.url}`);
  });
});

afterEach(() => {
  pushes = [];
  pushReply = () => new Response(null, { status: 200 });
});

async function call(method: string, path: string, token?: string, body?: unknown, headers = {}) {
  const ctx = createExecutionContext();
  const response = await worker.fetch(
    new Request(`https://recipes.example${path}`, {
      method,
      headers: {
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        "Content-Type": "application/json",
        ...headers,
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    }) as any,
    env,
    ctx,
  );
  const text = await response.text();
  await waitOnExecutionContext(ctx);
  return { status: response.status, text, json: () => JSON.parse(text) };
}

const identity = (sub: string, audience = env.APPLE_BUNDLE_ID) =>
  new SignJWT()
    .setProtectedHeader({ alg: "RS256", kid: "apple" })
    .setIssuer("https://appleid.apple.com")
    .setAudience(audience)
    .setSubject(sub)
    .setIssuedAt()
    .setExpirationTime("5m")
    .sign(apple.privateKey);

async function signIn(sub = crypto.randomUUID()) {
  const app = (await call("POST", "/v1/sessions", undefined, { identityToken: await identity(sub) })).json().token;
  const mcp = (await call("POST", "/v1/mcp-key", app)).json().key;
  return { app, mcp, sub };
}

async function rpc(key: string, method: string, params: unknown = {}) {
  const response = await call("POST", "/mcp", key, { jsonrpc: "2.0", id: 1, method, params }, {
    Accept: "application/json, text/event-stream",
  });
  const data = response.text.match(/^data: (.*)$/m)?.[1] ?? response.text;
  return { status: response.status, body: JSON.parse(data) };
}

const create = async (key: string, args: unknown, name = "create_recipe") =>
  (await rpc(key, "tools/call", { name, arguments: args })).body;
const teach = async (key: string, args: unknown) => create(key, args, "create_technique");

/** What the app gets, and what versions of it without techniques do. */
const inbox = async (token: string) => (await call("GET", "/v1/inbox?include=techniques", token)).json().items;
const oldInbox = async (token: string) => (await call("GET", "/v1/inbox", token)).json().items;

test("a recipe goes from Muse to the app and is deleted once acknowledged", async () => {
  const user = await signIn();
  await call("PUT", "/v1/device", user.app, { token: deviceToken, environment: "development" });

  const tools = (await rpc(user.mcp, "tools/list")).body.result.tools;
  expect(tools.map((tool: any) => tool.name)).toEqual(["create_recipe", "create_technique"]);

  const result = (await create(user.mcp, recipe)).result;
  expect(result.structuredContent.status).toBe("queued");
  const id = result.structuredContent.id;

  expect(pushes).toHaveLength(1);
  expect(pushes[0]!.url).toBe(`https://api.sandbox.push.apple.com/3/device/${deviceToken}`);
  expect(pushes[0]!.headers.get("apns-topic")).toBe(env.APPLE_BUNDLE_ID);
  expect(pushes[0]!.body).toMatchObject({ inboxId: id, aps: { alert: { "title-loc-key": "New recipe", body: recipe.name } } });

  expect(await inbox(user.app)).toEqual([{ id, recipe }]);
  expect((await call("DELETE", `/v1/inbox/${id}`, user.app)).status).toBe(204);
  expect(await inbox(user.app)).toEqual([]);
});

test("a technique goes from Muse to the app and is deleted once acknowledged", async () => {
  const user = await signIn();
  await call("PUT", "/v1/device", user.app, { token: deviceToken, environment: "development" });

  const { id, status } = (await teach(user.mcp, technique)).result.structuredContent;
  expect(status).toBe("queued");
  expect(pushes[0]!.body).toMatchObject({
    inboxId: id,
    aps: { alert: { "title-loc-key": "New technique", body: technique.name } },
  });

  expect(await inbox(user.app)).toEqual([{ id, technique }]);
  expect((await call("DELETE", `/v1/inbox/${id}`, user.app)).status).toBe(204);
  expect(await inbox(user.app)).toEqual([]);
});

test("versions of the app without techniques only get the recipes", async () => {
  const user = await signIn();
  await teach(user.mcp, technique);
  const { id } = (await create(user.mcp, recipe)).result.structuredContent;
  expect(await oldInbox(user.app)).toEqual([{ id, recipe }]);
  expect(await inbox(user.app)).toHaveLength(2);
});

test("one link can hold a recipe and several techniques, each queued once", async () => {
  const user = await signIn();
  const statuses = [
    await create(user.mcp, { ...recipe, url: technique.url }),
    await teach(user.mcp, technique),
    await teach(user.mcp, { ...technique, topic: "secher-poisson" }),
    // Another video on the same technique, which the app merges.
    await teach(user.mcp, { ...technique, url: "https://example.com/saumon" }),
    await teach(user.mcp, technique),
  ].map((response) => response.result.structuredContent.status);
  expect(statuses).toEqual(["queued", "queued", "queued", "queued", "already_queued"]);
  expect(await inbox(user.app)).toHaveLength(4);
});

test("a photo of a technique is queued without a link or an author", async () => {
  const user = await signIn();
  const { url, ...photo } = { ...technique, topic: "abaisser-tailler-pate", appliesTo: ["pâte"] };
  // Another sheet on the same technique is another source, but resending the same one isn't.
  const other = { ...photo, steps: ["Farinez le plan de travail."] };
  const statuses = [await teach(user.mcp, photo), await teach(user.mcp, other), await teach(user.mcp, photo)].map(
    (response) => response.result.structuredContent.status,
  );
  expect(statuses).toEqual(["queued", "queued", "already_queued"]);
  expect((await inbox(user.app)).map((item: any) => item.technique)).toEqual([photo, other]);
});

test("invalid techniques are refused with an explanation", async () => {
  const user = await signIn();
  const message = JSON.stringify(await teach(user.mcp, { ...technique, topic: "Cuire le saumon à la poêle", steps: [] }));
  expect(message).toContain("Must be a slug");
  expect(message).toContain("At least one step is required");
  // Ingredients aren't part of a technique, so a recipe can't be passed off as one.
  await teach(user.mcp, { ...technique, recipeIngredient: ["1 saumon"], recipeYield: "4" });
  expect(await inbox(user.app)).toEqual([{ id: expect.any(String), technique }]);
});

test("the same link is only queued once", async () => {
  const user = await signIn();
  const first = (await create(user.mcp, recipe)).result.structuredContent;
  const second = (await create(user.mcp, recipe)).result.structuredContent;
  expect(second).toEqual({ id: first.id, status: "already_queued" });
  expect(await inbox(user.app)).toHaveLength(1);
});

test("invalid recipes are refused with an explanation", async () => {
  const user = await signIn();
  const message = JSON.stringify(await create(user.mcp, { ...recipe, recipeIngredient: [], cookTime: "40 min" }));
  expect(message).toContain("At least one ingredient is required");
  expect(message).toContain("ISO 8601");
  expect(await inbox(user.app)).toEqual([]);
});

test("users cannot see or delete each other's recipes", async () => {
  const [alice, bob] = [await signIn(), await signIn()];
  const { id } = (await create(alice.mcp, recipe)).result.structuredContent;
  expect(await inbox(bob.app)).toEqual([]);
  await call("DELETE", `/v1/inbox/${id}`, bob.app);
  expect(await inbox(alice.app)).toHaveLength(1);
});

test("each kind of token only works on its own side", async () => {
  const user = await signIn();
  expect((await call("GET", "/v1/inbox", user.mcp)).status).toBe(401);
  expect((await call("POST", "/mcp", user.app, {})).status).toBe(401);
  expect((await call("POST", "/mcp", undefined, {})).status).toBe(401);
  expect((await call("GET", "/v1/inbox")).status).toBe(401);
});

test("a new Muse key replaces the old one", async () => {
  const user = await signIn();
  const replacement = (await call("POST", "/v1/mcp-key", user.app)).json().key;
  expect((await call("POST", "/mcp", user.mcp, {})).status).toBe(401);
  expect((await rpc(replacement, "tools/list")).status).toBe(200);
});

test("identity tokens for another app or with a bad signature are refused", async () => {
  const other = await identity("someone", "com.example.other");
  expect((await call("POST", "/v1/sessions", undefined, { identityToken: other })).status).toBe(401);
  const forged = (await identity("someone")).slice(0, -8) + "AAAAAAAA";
  expect((await call("POST", "/v1/sessions", undefined, { identityToken: forged })).status).toBe(401);
});

test("signing in again keeps the same account", async () => {
  const user = await signIn();
  await create(user.mcp, recipe);
  const again = await call("POST", "/v1/sessions", undefined, { identityToken: await identity(user.sub) });
  expect(await inbox(again.json().token)).toHaveLength(1);
});

test("devices from older builds that say sandbox are sent to the development server", async () => {
  const user = await signIn();
  await call("PUT", "/v1/device", user.app, { token: deviceToken, environment: "sandbox" });
  await create(user.mcp, recipe);
  expect(pushes[0]!.url).toBe(`https://api.sandbox.push.apple.com/3/device/${deviceToken}`);
  const device = await env.DB.prepare("SELECT environment FROM devices").first<{ environment: string }>();
  expect(device!.environment).toBe("development");
});

test("dead device tokens are forgotten", async () => {
  const user = await signIn();
  await call("PUT", "/v1/device", user.app, { token: deviceToken, environment: "production" });
  pushReply = () => Response.json({ reason: "Unregistered" }, { status: 410 });
  await create(user.mcp, recipe);
  await create(user.mcp, { ...recipe, url: "https://example.com/other" });
  expect(pushes).toHaveLength(1);
});

test("deleting the account removes everything", async () => {
  const user = await signIn();
  await create(user.mcp, recipe);
  expect((await call("DELETE", "/v1/account", user.app)).status).toBe(204);
  expect((await call("GET", "/v1/inbox", user.app)).status).toBe(401);
  expect((await call("POST", "/mcp", user.mcp, {})).status).toBe(401);
  const left = await env.DB.prepare(
    "SELECT COUNT(*) AS n FROM inbox WHERE user_id NOT IN (SELECT id FROM users)",
  ).first<{ n: number }>();
  expect(left!.n).toBe(0);
});

test("expired recipes are neither listed nor kept", async () => {
  const user = await signIn();
  await create(user.mcp, recipe);
  await env.DB.prepare("UPDATE inbox SET expires_at = 1").run();
  expect(await inbox(user.app)).toEqual([]);
  expect((await create(user.mcp, recipe)).result.structuredContent.status).toBe("queued");
  await env.DB.prepare("UPDATE inbox SET expires_at = 1").run();
  await worker.scheduled({} as any, env);
  expect((await env.DB.prepare("SELECT COUNT(*) AS n FROM inbox").first<{ n: number }>())!.n).toBe(0);
});

test("oversized requests are refused", async () => {
  const user = await signIn();
  expect((await call("POST", "/mcp", user.mcp, { filler: "x".repeat(300_000) })).status).toBe(413);
});
