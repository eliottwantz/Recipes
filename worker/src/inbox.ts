import { sha256 } from "./auth.ts";
import type { Recipe } from "./recipe.ts";
import type { Technique } from "./technique.ts";

const TTL_MS = 30 * 24 * 60 * 60 * 1000;
const MAX_PENDING = 100;

export type InboxItem = { kind: "recipe"; content: Recipe } | { kind: "technique"; content: Technique };
export type Kind = InboxItem["kind"];

export type EnqueueResult =
  | { status: "queued" | "already_queued"; id: string }
  | { status: "full" };

const TYPES = { recipe: "Recipe", technique: "HowTo" } as const;

/** Tells what was already sent. A link can hold a recipe and several techniques, so a technique
 * only counts as sent for the same topic. Without a link, as from a photo, only the same content
 * does: another photo on that topic is another source. */
function sourceKey(item: InboxItem): string | null {
  if (item.kind === "recipe") return item.content.url ?? null;
  return JSON.stringify(["technique", item.content.topic, item.content.url ?? item.content]);
}

export async function enqueue(db: D1Database, userId: string, item: InboxItem): Promise<EnqueueResult> {
  const now = Date.now();
  const id = crypto.randomUUID();
  const key = sourceKey(item);
  const urlHash = key ? await sha256(key) : null;
  const payload = JSON.stringify({ "@context": "https://schema.org", "@type": TYPES[item.kind], ...item.content });

  // Expired rows must not count as duplicates or towards the limit.
  const [, inserted] = await db.batch([
    db.prepare("DELETE FROM inbox WHERE user_id = ? AND expires_at <= ?").bind(userId, now),
    db
      .prepare(
        `INSERT INTO inbox (id, user_id, payload, source_url_hash, created_at, expires_at, kind)
         SELECT ?1, ?2, ?3, ?4, ?5, ?6, ?8
         WHERE (SELECT COUNT(*) FROM inbox WHERE user_id = ?2) < ?7
         ON CONFLICT (user_id, source_url_hash) DO NOTHING`,
      )
      .bind(id, userId, payload, urlHash, now, now + TTL_MS, MAX_PENDING, item.kind),
  ]);
  if (inserted!.meta.changes > 0) return { status: "queued", id };

  const existing = await db
    .prepare("SELECT id FROM inbox WHERE user_id = ? AND source_url_hash = ?")
    .bind(userId, urlHash)
    .first<{ id: string }>();
  return existing ? { status: "already_queued", id: existing.id } : { status: "full" };
}

/** Techniques are only listed on request: older versions of the app can't read an item without a
 * recipe, and one of those would keep them from importing anything. */
export async function listPending(db: D1Database, userId: string, includesTechniques: boolean) {
  const { results } = await db
    .prepare(
      `SELECT id, kind, payload FROM inbox
       WHERE user_id = ? AND expires_at > ? AND (kind = 'recipe' OR ?) ORDER BY created_at LIMIT 20`,
    )
    .bind(userId, Date.now(), includesTechniques ? 1 : 0)
    .all<{ id: string; kind: Kind; payload: string }>();
  return results.map((row) => ({ id: row.id, [row.kind]: JSON.parse(row.payload) }));
}

export async function acknowledge(db: D1Database, userId: string, id: string): Promise<void> {
  await db.prepare("DELETE FROM inbox WHERE id = ? AND user_id = ?").bind(id, userId).run();
}

export async function deleteExpired(db: D1Database): Promise<void> {
  await db.prepare("DELETE FROM inbox WHERE expires_at <= ?").bind(Date.now()).run();
}
