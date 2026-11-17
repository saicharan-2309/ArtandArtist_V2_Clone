// The parts of Settings → Account the app can't do with its own sign-in:
// the phones signed in to the account (and signing them out), saving a
// phone number or email just verified with Clerk, and a copy of the
// person's data. Called by the app with its Clerk session token; the
// caller is whoever that token is for.

const url = Deno.env.get("SUPABASE_URL")!;
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const clerkKey = Deno.env.get("CLERK_SECRET_KEY")!;
const db = {
  apikey: key,
  Authorization: `Bearer ${key}`,
  "Content-Type": "application/json",
};
const clerkHeaders = {
  Authorization: `Bearer ${clerkKey}`,
  "Content-Type": "application/json",
  "User-Agent": "artonym-account/1.0",
};

/// The account the token is for: the database checks the token, and only
/// the caller's own profile row is readable with it.
async function caller(req: Request): Promise<string | null> {
  const auth = req.headers.get("Authorization");
  if (!auth?.startsWith("Bearer ")) return null;
  const res = await fetch(`${url}/rest/v1/profiles?select=id`, {
    headers: { apikey: anon, Authorization: auth },
  });
  if (!res.ok) return null;
  const rows = (await res.json()) as { id: string }[];
  return rows[0]?.id ?? null;
}

async function clerk(path: string, method = "GET") {
  const res = await fetch(`https://api.clerk.com/v1${path}`, {
    method,
    headers: clerkHeaders,
  });
  if (!res.ok) throw new Error(`clerk ${path}: ${res.status}`);
  return res.json();
}

async function rows(path: string) {
  const res = await fetch(`${url}/rest/v1/${path}`, { headers: db });
  if (!res.ok) throw new Error(`${path.split("?")[0]}: ${res.status}`);
  return res.json();
}

type Session = {
  id: string;
  user_id: string;
  last_active_at: number;
  latest_activity?: {
    device_type?: string;
    browser_name?: string;
    is_mobile?: boolean;
    city?: string;
    country?: string;
  } | null;
};

async function sessions(account: string): Promise<Session[]> {
  return (await clerk(
    `/sessions?user_id=${account}&status=active&limit=50`,
  )) as Session[];
}

/// Everything about the person, as one file.
async function exportData(account: string) {
  const [person] = await rows(`people?account_id=eq.${account}&select=*`);
  const me = person?.id as string | undefined;
  const of = (table: string, column = "person_id") =>
    me ? rows(`${table}?${column}=eq.${me}&select=*`) : Promise.resolve([]);
  const [
    privateDetails,
    settings,
    agreements,
    posts,
    comments,
    likes,
    follows,
    followers,
    saved,
    interests,
    eventInterest,
    reviews,
    credits,
    projects,
    roles,
    messages,
  ] = await Promise.all([
    of("people_private"),
    of("person_settings"),
    of("consents"),
    of("posts", "author_id"),
    of("post_comments"),
    of("post_likes"),
    of("follows", "follower_id"),
    of("follows"),
    of("saved_items"),
    of("interests"),
    of("event_interest"),
    of("reviews"),
    of("project_people"),
    of("projects", "owner_id"),
    of("roles", "author_id"),
    // Message text is stored encrypted; message_text opens it.
    me
      ? rows(`messages?sender_id=eq.${me}&select=*,text:message_text`)
      : Promise.resolve([]),
  ]);
  return {
    exported_at: new Date().toISOString(),
    profile: person ?? null,
    private_details: privateDetails,
    settings,
    agreements,
    posts,
    comments,
    likes,
    following: follows,
    followers,
    saved,
    interest_sent: interests,
    events: eventInterest,
    reviews,
    credits,
    projects,
    roles,
    messages_sent: (messages as Record<string, unknown>[]).map((m) => ({
      id: m.id,
      conversation_id: m.conversation_id,
      body: m.text ?? null,
      reply_to: m.reply_to,
      unsent_at: m.unsent_at,
      created_at: m.created_at,
    })),
  };
}

/// Saves the file where only a signed link reaches it, for an hour.
async function exportLink(account: string) {
  const data = await exportData(account);
  const path = `${account}/art-and-artist-data.json`;
  const up = await fetch(`${url}/storage/v1/object/exports/${path}`, {
    method: "POST",
    headers: { ...db, "Content-Type": "application/json", "x-upsert": "true" },
    body: JSON.stringify(data, null, 2),
  });
  if (!up.ok) throw new Error(`upload: ${up.status}`);
  const sign = await fetch(`${url}/storage/v1/object/sign/exports/${path}`, {
    method: "POST",
    headers: db,
    body: JSON.stringify({ expiresIn: 3600 }),
  });
  if (!sign.ok) throw new Error(`sign: ${sign.status}`);
  const { signedURL } = (await sign.json()) as { signedURL: string };
  return `${url}/storage/v1${signedURL}&download=art-and-artist-data.json`;
}

/// Copies the verified primary email and phone from Clerk to the database.
async function syncContact(account: string) {
  type Ident = {
    id: string;
    email_address?: string;
    phone_number?: string;
    verification?: { status?: string } | null;
  };
  const user = (await clerk(`/users/${account}`)) as {
    primary_email_address_id: string | null;
    primary_phone_number_id: string | null;
    email_addresses: Ident[];
    phone_numbers: Ident[];
  };
  const verified = (list: Ident[], id: string | null) =>
    list.find((i) => i.id === id && i.verification?.status === "verified");
  const email = verified(user.email_addresses, user.primary_email_address_id)
    ?.email_address?.toLowerCase();
  const phone = verified(user.phone_numbers, user.primary_phone_number_id)
    ?.phone_number;
  const [person] = await rows(`people?account_id=eq.${account}&select=id`);
  if (!person) throw new Error("no person");
  const res = await fetch(`${url}/rest/v1/people_private?on_conflict=person_id`, {
    method: "POST",
    headers: { ...db, Prefer: "resolution=merge-duplicates" },
    body: JSON.stringify({
      person_id: person.id,
      ...(email ? { email } : {}),
      ...(phone
        ? { phone, phone_verified_at: new Date().toISOString() }
        : { phone: null, phone_verified_at: null }),
    }),
  });
  if (!res.ok) throw new Error(`people_private: ${res.status}`);
  return { email: email ?? null, phone: phone ?? null };
}

/// The web app's own addresses: a browser may call this only from them
/// (the phone apps aren't browsers and don't ask).
const webOrigins = new Set([
  "https://www.artandartist.co.in",
  "https://artandartist.co.in",
  "https://app.artonym.in",
]);

/// Lets the web app read the answer (CORS); nothing for other sites.
function cors(req: Request): Record<string, string> {
  const origin = req.headers.get("Origin");
  if (!origin || !webOrigins.has(origin)) return { Vary: "Origin" };
  return {
    "Access-Control-Allow-Origin": origin,
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers":
      "authorization, apikey, content-type, x-client-info, x-region, x-supabase-api-version",
    "Access-Control-Max-Age": "600",
    Vary: "Origin",
  };
}

Deno.serve(async (req) => {
  const allow = cors(req);
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: allow });
  }
  const res = await handle(req);
  for (const [k, v] of Object.entries(allow)) res.headers.set(k, v);
  return res;
});

async function handle(req: Request): Promise<Response> {
  const account = await caller(req);
  if (!account) return new Response("Sign in first", { status: 401 });
  const body = (await req.json().catch(() => ({}))) as {
    action?: string;
    session?: string;
    keep?: string;
  };
  try {
    switch (body.action) {
      case "devices": {
        const list = await sessions(account);
        return Response.json(
          list
            .sort((a, b) => b.last_active_at - a.last_active_at)
            .map((s) => ({
              id: s.id,
              last_active_at: new Date(s.last_active_at).toISOString(),
              // The app's own requests show as the "Dart" browser: no name
              // to give, so the app says "Art and Artist app".
              device: s.latest_activity?.device_type ||
                (s.latest_activity?.browser_name === "Dart"
                  ? null
                  : s.latest_activity?.browser_name) ||
                null,
              mobile: s.latest_activity?.is_mobile ?? null,
              city: s.latest_activity?.city || null,
              country: s.latest_activity?.country || null,
            })),
        );
      }
      case "sign_out": {
        // Only the caller's own sessions: one, or all but the one kept.
        if (!body.session && !body.keep) {
          return new Response("Name a session", { status: 400 });
        }
        const list = await sessions(account);
        const out = list.filter((s) =>
          body.session ? s.id === body.session : s.id !== body.keep
        );
        for (const s of out) await clerk(`/sessions/${s.id}/revoke`, "POST");
        return Response.json({ signed_out: out.length });
      }
      case "sync_contact":
        return Response.json(await syncContact(account));
      case "export":
        return Response.json({ url: await exportLink(account) });
      default:
        return new Response("Unknown action", { status: 400 });
    }
  } catch (e) {
    console.log(`account ${body.action} failed: ${e}`);
    return new Response("Failed", { status: 500 });
  }
}
