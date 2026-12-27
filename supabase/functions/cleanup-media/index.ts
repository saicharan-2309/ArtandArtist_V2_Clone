// Removes photos, and chat photos and videos, nothing points to any more
// (see the media cleanup and chat media migrations). Called nightly by the
// database with CRON_SECRET; it asks orphan_media() and orphan_chat_media()
// which files those are and deletes them through the storage service.

const url = Deno.env.get("SUPABASE_URL")!;
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const headers = {
  apikey: key,
  Authorization: `Bearer ${key}`,
  "Content-Type": "application/json",
};

/** Deletes what [listing] names from [bucket], in rounds of up to 500. */
async function sweep(listing: string, bucket: string) {
  let removed = 0;
  // A few rounds, in case a lot built up.
  for (let round = 0; round < 10; round++) {
    const res = await fetch(`${url}/rest/v1/rpc/${listing}`, {
      method: "POST",
      headers,
      body: JSON.stringify({ max_rows: 500 }),
    });
    if (!res.ok) return { removed, error: `${listing} failed: ${res.status}` };
    const names = (await res.json()) as string[];
    if (names.length === 0) break;
    const del = await fetch(`${url}/storage/v1/object/${bucket}`, {
      method: "DELETE",
      headers,
      body: JSON.stringify({ prefixes: names }),
    });
    if (!del.ok) return { removed, error: `delete in ${bucket} failed: ${del.status}` };
    removed += names.length;
    if (names.length < 500) break;
  }
  return { removed };
}

/** Compares two secrets in time that does not depend on where they differ. */
function safeEqual(a: string | null | undefined, b: string | null | undefined): boolean {
  if (a == null || b == null) return false;
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (!safeEqual(req.headers.get("x-cron-secret"), Deno.env.get("CRON_SECRET"))) {
    return new Response("Forbidden", { status: 403 });
  }
  // Public photos, then chat photos and videos (the chat media migration).
  const photos = await sweep("orphan_media", "media");
  const chat = await sweep("orphan_chat_media", "chat");
  const error = photos.error ?? chat.error;
  return Response.json(
    { removed: photos.removed, removed_chat: chat.removed, ...(error ? { error } : {}) },
    { status: error ? 500 : 200 },
  );
});
