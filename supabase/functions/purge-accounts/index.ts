// Deletes accounts 30 days after the person asked (see the account purge
// migration). Called nightly by the database with CRON_SECRET. For each
// account due: the sign-in at Clerk, their files in storage, then their
// data in the database. A step that fails leaves the account for the next
// night; nothing is half-deleted in the database.

const url = Deno.env.get("SUPABASE_URL")!;
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const clerkKey = Deno.env.get("CLERK_SECRET_KEY")!;
const db = {
  apikey: key,
  Authorization: `Bearer ${key}`,
  "Content-Type": "application/json",
};

async function rpc(name: string, body: unknown) {
  const res = await fetch(`${url}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: db,
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`${name}: ${res.status} ${await res.text()}`);
  return res.status === 204 ? null : res.json();
}

/// Every file under `<account>/` in a bucket.
async function removeFolder(bucket: string, account: string) {
  for (;;) {
    const list = await fetch(`${url}/storage/v1/object/list/${bucket}`, {
      method: "POST",
      headers: db,
      body: JSON.stringify({ prefix: `${account}/`, limit: 1000 }),
    });
    if (!list.ok) throw new Error(`list ${bucket}: ${list.status}`);
    const names = ((await list.json()) as { name: string }[]).map(
      (o) => `${account}/${o.name}`,
    );
    if (names.length === 0) return;
    const del = await fetch(`${url}/storage/v1/object/${bucket}`, {
      method: "DELETE",
      headers: db,
      body: JSON.stringify({ prefixes: names }),
    });
    if (!del.ok) throw new Error(`delete ${bucket}: ${del.status}`);
  }
}

async function deleteSignIn(account: string) {
  const res = await fetch(`https://api.clerk.com/v1/users/${account}`, {
    method: "DELETE",
    headers: {
      Authorization: `Bearer ${clerkKey}`,
      "User-Agent": "artonym-purge/1.0",
    },
  });
  // Already gone counts as done.
  if (!res.ok && res.status !== 404) {
    throw new Error(`clerk: ${res.status}`);
  }
}

Deno.serve(async (req) => {
  if (req.headers.get("x-cron-secret") !== Deno.env.get("CRON_SECRET")) {
    return new Response("Forbidden", { status: 403 });
  }
  const due = (await rpc("accounts_due_for_deletion", {})) as string[];
  const done: string[] = [];
  const failed: string[] = [];
  for (const account of due) {
    try {
      await deleteSignIn(account);
      await removeFolder("media", account);
      await removeFolder("documents", account);
      await removeFolder("exports", account);
      await rpc("purge_account", { account });
      done.push(account);
    } catch (e) {
      console.log(`purge failed for an account: ${e}`);
      failed.push(account);
    }
  }
  return Response.json({ deleted: done.length, failed: failed.length });
});
