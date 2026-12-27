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

/// Asks Apple to revoke [token], signed with the Sign in with Apple key.
async function appleRevoke(
  token: string,
  team: string,
  keyId: string,
  clientId: string,
  pem: string,
): Promise<Response> {
  // Apple's client secret: a short-lived ES256 token signed with the key.
  const b64url = (b: Uint8Array | string) =>
    btoa(typeof b === "string" ? b : String.fromCharCode(...b))
      .replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");
  const der = Uint8Array.from(
    atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")),
    (c) => c.charCodeAt(0),
  );
  const signingKey = await crypto.subtle.importKey(
    "pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"],
  );
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: "ES256", kid: keyId }));
  const body = b64url(JSON.stringify({
    iss: team, iat: now, exp: now + 300,
    aud: "https://appleid.apple.com", sub: clientId,
  }));
  const sig = new Uint8Array(await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" }, signingKey,
    new TextEncoder().encode(`${head}.${body}`),
  ));
  const secret = `${head}.${body}.${b64url(sig)}`;

  return await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientId,
      client_secret: secret,
      token,
      token_type_hint: "access_token",
    }),
  });
}

/// Sign in with Apple: Apple asks apps to revoke the person's Apple tokens
/// when their account is deleted (App Store guideline 5.1.1(v)). Runs only
/// once the Sign in with Apple key is set as secrets (APPLE_TEAM_ID,
/// APPLE_KEY_ID, APPLE_SERVICES_ID: the Services ID Clerk uses, and
/// APPLE_PRIVATE_KEY: the .p8 contents). Best effort: a refusal is logged
/// and the deletion goes ahead.
async function revokeApple(account: string) {
  const team = Deno.env.get("APPLE_TEAM_ID");
  const keyId = Deno.env.get("APPLE_KEY_ID");
  const clientId = Deno.env.get("APPLE_SERVICES_ID");
  const pem = Deno.env.get("APPLE_PRIVATE_KEY");
  if (!team || !keyId || !clientId || !pem) return;
  const tokens = await fetch(
    `https://api.clerk.com/v1/users/${account}/oauth_access_tokens/oauth_apple`,
    {
      headers: {
        Authorization: `Bearer ${clerkKey}`,
        "User-Agent": "artonym-purge/1.0",
      },
    },
  );
  if (!tokens.ok) return; // no Apple sign-in on this account
  const list = (await tokens.json()) as { token?: string }[];
  const token = list.find((t) => t.token)?.token;
  if (!token) return;

  const res = await appleRevoke(token, team, keyId, clientId, pem);
  if (!res.ok) console.log(`Apple revoke refused: ${res.status}`);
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
  // {"check":"apple"}: proves the Apple key works, without touching any
  // account. Apple answers 200 to an unknown token when the key and IDs
  // are right, and 400 invalid_client when they aren't. Reports status only.
  const body = await req.json().catch(() => ({}));
  if (body?.check === "apple") {
    const team = Deno.env.get("APPLE_TEAM_ID");
    const keyId = Deno.env.get("APPLE_KEY_ID");
    const clientId = Deno.env.get("APPLE_SERVICES_ID");
    const pem = Deno.env.get("APPLE_PRIVATE_KEY");
    if (!team || !keyId || !clientId || !pem) {
      return Response.json({ apple: "secrets missing" });
    }
    try {
      const res = await appleRevoke("check-not-a-real-token", team, keyId, clientId, pem);
      const text = await res.text();
      const error = /"error"\s*:\s*"([a-z_]+)"/.exec(text)?.[1] ?? null;
      return Response.json({ apple: res.status, error });
    } catch (e) {
      return Response.json({ apple: "key could not be used", error: String(e).slice(0, 80) });
    }
  }
  const due = (await rpc("accounts_due_for_deletion", {})) as string[];
  const done: string[] = [];
  const failed: string[] = [];
  for (const account of due) {
    try {
      await revokeApple(account).catch((e) =>
        console.log(`Apple revoke failed: ${e}`)
      );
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
