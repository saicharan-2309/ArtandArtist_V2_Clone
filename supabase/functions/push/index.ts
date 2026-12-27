// Sends phone notifications through Firebase Cloud Messaging.
//
// The database calls this (see the push migration) with the phones to
// reach and what to say; nothing else can, since it must present the
// shared PUSH_SECRET. Firebase is reached with the service account in
// FCM_SERVICE_ACCOUNT (the JSON key, base64). Phones Firebase no longer
// knows are removed from push_tokens.

type Push = {
  token: string;
  title: string;
  body: string;
  data?: Record<string, string>;
};

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

const account: ServiceAccount = JSON.parse(
  atob(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? ""),
);

/// Why recent sends failed, for the response.
const reasons: string[] = [];

// Google access tokens last an hour; reuse one until shortly before.
let cached: { token: string; until: number } | null = null;

function base64url(bytes: Uint8Array | string): string {
  const s = typeof bytes === "string"
    ? btoa(bytes)
    : btoa(String.fromCharCode(...bytes));
  return s.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.until > now + 60) return cached.token;

  const header = base64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = base64url(JSON.stringify({
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = account.private_key
    .replace(/-----[A-Z ]+-----/g, "")
    .replace(/\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  );
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${base64url(signature)}`,
    }),
  });
  if (!res.ok) throw new Error(`Google sign-in failed: ${res.status}`);
  const json = await res.json();
  cached = { token: json.access_token, until: now + json.expires_in };
  return cached.token;
}

/// Sends one: whether it went, failed, or the phone is gone for good.
async function send(
  push: Push,
  token: string,
): Promise<"sent" | "failed" | "gone"> {
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token: push.token,
          notification: { title: push.title, body: push.body },
          data: push.data ?? {},
          android: {
            priority: "HIGH",
            notification: { channel_id: "activity", tag: push.data?.id },
          },
          // iPhone: a sound, and a conversation's alerts grouped together.
          apns: {
            payload: {
              aps: {
                sound: "default",
                ...(push.data?.id ? { "thread-id": push.data.id } : {}),
              },
            },
          },
        },
      }),
    },
  );
  if (res.ok) return "sent";
  const error = await res.text();
  console.log(`push failed (${res.status}): ${error.slice(0, 300)}`);
  const status = /"status":\s*"([A-Z_]+)"/.exec(error)?.[1] ?? "";
  reasons.push(`${res.status} ${status}`.trim());
  return res.status === 404 || error.includes("UNREGISTERED")
    ? "gone"
    : "failed";
}

async function forget(tokens: string[]) {
  if (tokens.length === 0) return;
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const list = tokens.map((t) => `"${t.replace(/"/g, "")}"`).join(",");
  await fetch(`${url}/rest/v1/push_tokens?token=in.(${list})`, {
    method: "DELETE",
    headers: { apikey: key!, Authorization: `Bearer ${key}` },
  });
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
  if (!safeEqual(req.headers.get("x-push-secret"), Deno.env.get("PUSH_SECRET"))) {
    return new Response("Forbidden", { status: 403 });
  }
  const { pushes } = (await req.json()) as { pushes: Push[] };
  if (!pushes?.length) return Response.json({ sent: 0 });

  const token = await accessToken();
  const outcomes = await Promise.all(
    pushes.map((p) => send(p, token).catch(() => "failed" as const)),
  );
  const gone = pushes.filter((_, i) => outcomes[i] === "gone").map((p) =>
    p.token
  );
  await forget(gone);
  return Response.json({
    sent: outcomes.filter((o) => o === "sent").length,
    failed: outcomes.filter((o) => o === "failed").length,
    forgotten: gone.length,
    reasons: reasons.splice(0),
  });
});
