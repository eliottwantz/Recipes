import { importPKCS8, SignJWT } from "jose";
import type { InboxItem, Kind } from "./inbox.ts";

export interface PushEnv {
  DB: D1Database;
  APPLE_TEAM_ID: string;
  APPLE_BUNDLE_ID: string;
  APNS_KEY_ID: string;
  APNS_PRIVATE_KEY: string;
}

type Device = { token: string; environment: "development" | "production" };

/** Apple's documentation still names the development server's host after its older name, sandbox. */
const HOSTS = {
  development: "https://api.sandbox.push.apple.com",
  production: "https://api.push.apple.com",
};

/** Translated by the app, which has these in its string catalog. */
const TITLES: Record<Kind, string> = { recipe: "New recipe", technique: "New technique" };

async function providerToken(env: PushEnv): Promise<string> {
  // Apple rejects tokens older than an hour and throttles ones that change more than
  // every 20 minutes, so every isolate uses the same half-hour issue time.
  const issuedAt = Math.floor(Date.now() / 1_800_000) * 1800;
  const key = await importPKCS8(env.APNS_PRIVATE_KEY, "ES256");
  return new SignJWT()
    .setProtectedHeader({ alg: "ES256", kid: env.APNS_KEY_ID })
    .setIssuer(env.APPLE_TEAM_ID)
    .setIssuedAt(issuedAt)
    .sign(key);
}

/** Tells all of a user's devices that something is waiting. Failures are logged, never thrown:
 * the app also checks its inbox whenever it opens. */
export async function notifyNewItem(env: PushEnv, userId: string, inboxId: string, { kind, content }: InboxItem) {
  try {
    const { results: devices } = await env.DB.prepare("SELECT token, environment FROM devices WHERE user_id = ?")
      .bind(userId)
      .all<Device>();
    if (devices.length === 0) return;

    const jwt = await providerToken(env);
    const body = JSON.stringify({
      aps: {
        alert: { "title-loc-key": TITLES[kind], body: content.name },
        sound: "default",
        "thread-id": "recipes",
        "content-available": 1,
      },
      inboxId,
    });
    await Promise.all(devices.map((device) => send(env, device, jwt, inboxId, body)));
  } catch (error) {
    console.error("Push failed", error);
  }
}

async function send(env: PushEnv, device: Device, jwt: string, inboxId: string, body: string) {
  const response = await fetch(`${HOSTS[device.environment]}/3/device/${device.token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${jwt}`,
      "apns-topic": env.APPLE_BUNDLE_ID,
      "apns-push-type": "alert",
      "apns-priority": "10",
      "apns-collapse-id": inboxId,
      "apns-expiration": String(Math.floor(Date.now() / 1000) + 7 * 24 * 60 * 60),
    },
    body,
  });
  if (response.ok) return;

  const { reason } = await response.json<{ reason?: string }>().catch(() => ({ reason: undefined }));
  console.error("APNs rejected a push", response.status, reason);
  if (response.status === 410 || reason === "BadDeviceToken") {
    await env.DB.prepare("DELETE FROM devices WHERE token = ?").bind(device.token).run();
  }
}
