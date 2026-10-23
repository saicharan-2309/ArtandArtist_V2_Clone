// Removes photos nothing points to any more (see the media cleanup
// migration). Called nightly by the database with CRON_SECRET; it asks
// orphan_media() which files those are and deletes them through the
// storage service.

const url = Deno.env.get("SUPABASE_URL")!;
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const headers = {
  apikey: key,
  Authorization: `Bearer ${key}`,
  "Content-Type": "application/json",
};

Deno.serve(async (req) => {
  if (req.headers.get("x-cron-secret") !== Deno.env.get("CRON_SECRET")) {
    return new Response("Forbidden", { status: 403 });
  }
  let removed = 0;
  // A few rounds of up to 500, in case a lot built up.
  for (let round = 0; round < 10; round++) {
    const res = await fetch(`${url}/rest/v1/rpc/orphan_media`, {
      method: "POST",
      headers,
      body: JSON.stringify({ max_rows: 500 }),
    });
    if (!res.ok) {
      return Response.json(
        { removed, error: `listing failed: ${res.status}` },
        { status: 500 },
      );
    }
    const names = (await res.json()) as string[];
    if (names.length === 0) break;
    const del = await fetch(`${url}/storage/v1/object/media`, {
      method: "DELETE",
      headers,
      body: JSON.stringify({ prefixes: names }),
    });
    if (!del.ok) {
      return Response.json(
        { removed, error: `delete failed: ${del.status}` },
        { status: 500 },
      );
    }
    removed += names.length;
    if (names.length < 500) break;
  }
  return Response.json({ removed });
});
