import { createRemoteJWKSet, jwtVerify } from "jose";

const appleKeys = createRemoteJWKSet(new URL("https://appleid.apple.com/auth/keys"));

/** Verifies a Sign in with Apple identity token and returns Apple's stable user ID. */
export async function verifyAppleIdentity(identityToken: string, bundleId: string): Promise<string | null> {
  try {
    const { payload } = await jwtVerify(identityToken, appleKeys, {
      issuer: "https://appleid.apple.com",
      audience: bundleId,
      algorithms: ["RS256"],
      requiredClaims: ["sub", "exp"],
    });
    return payload.sub ?? null;
  } catch (error) {
    console.warn("Rejected Apple identity token", error instanceof Error ? error.message : error);
    return null;
  }
}

export async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return new Uint8Array(digest).toHex();
}

/** The prefix makes it obvious which of the two kinds of token someone pasted. */
export function newToken(kind: "app" | "mcp"): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return `recipes_${kind}_${bytes.toBase64({ alphabet: "base64url", omitPadding: true })}`;
}

function bearer(request: Request): string | null {
  return request.headers.get("Authorization")?.match(/^Bearer\s+(\S+)$/i)?.[1] ?? null;
}

/** App sessions and Muse keys live in separate tables, so neither works in place of the other. */
export async function authenticate(
  request: Request,
  db: D1Database,
  table: "sessions" | "mcp_keys",
): Promise<{ userId: string; tokenHash: string } | null> {
  const token = bearer(request);
  if (!token) return null;
  const tokenHash = await sha256(token);
  const row = await db
    .prepare(`SELECT user_id FROM ${table} WHERE token_hash = ?`)
    .bind(tokenHash)
    .first<{ user_id: string }>();
  return row ? { userId: row.user_id, tokenHash } : null;
}
