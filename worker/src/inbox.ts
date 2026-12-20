import { sha256 } from "./auth.ts";
import type { Recipe } from "./recipe.ts";

const TTL_MS = 30 * 24 * 60 * 60 * 1000;
const MAX_PENDING = 100;

export type EnqueueResult =
  | { status: "queued" | "already_queued"; id: string }
  | { status: "full" };

export async function enqueue(db: D1Database, userId: string, recipe: Recipe): Promise<EnqueueResult> {
  const now = Date.now();
  const id = crypto.randomUUID();
  const urlHash = recipe.url ? await sha256(recipe.url) : null;
  const payload = JSON.stringify({ "@context": "https://schema.org", "@type": "Recipe", ...recipe });

  // Expired rows must not count as duplicates or towards the limit.
  const [, inserted] = await db.batch([
    db.prepare("DELETE FROM inbox WHERE user_id = ? AND expires_at <= ?").bind(userId, now),
    db
      .prepare(
        `INSERT INTO inbox (id, user_id, payload, source_url_hash, created_at, expires_at)
         SELECT ?1, ?2, ?3, ?4, ?5, ?6
         WHERE (SELECT COUNT(*) FROM inbox WHERE user_id = ?2) < ?7
         ON CONFLICT (user_id, source_url_hash) DO NOTHING`,
      )
      .bind(id, userId, payload, urlHash, now, now + TTL_MS, MAX_PENDING),
  ]);
  if (inserted!.meta.changes > 0) return { status: "queued", id };

  const existing = await db
    .prepare("SELECT id FROM inbox WHERE user_id = ? AND source_url_hash = ?")
    .bind(userId, urlHash)
    .first<{ id: string }>();
  return existing ? { status: "already_queued", id: existing.id } : { status: "full" };
}

export async function listPending(db: D1Database, userId: string) {
  const { results } = await db
    .prepare("SELECT id, payload FROM inbox WHERE user_id = ? AND expires_at > ? ORDER BY created_at LIMIT 20")
    .bind(userId, Date.now())
    .all<{ id: string; payload: string }>();
  return results.map((row) => ({ id: row.id, recipe: JSON.parse(row.payload) as Recipe }));
}

export async function acknowledge(db: D1Database, userId: string, id: string): Promise<void> {
  await db.prepare("DELETE FROM inbox WHERE id = ? AND user_id = ?").bind(id, userId).run();
}

export async function deleteExpired(db: D1Database): Promise<void> {
  await db.prepare("DELETE FROM inbox WHERE expires_at <= ?").bind(Date.now()).run();
}
