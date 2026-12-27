// Sends Art and Artist's emails through Resend (see the emails migration).
//
// Called every 10 minutes by the database with EMAIL_SECRET: it asks
// emails_due() what to send, writes each email and sends it from
// artandartist.co.in, then reports back with email_done(). Without a
// RESEND_API_KEY nothing is sent (and queued emails expire after 2 days).
//
// Also answers unsubscribe links (?u=<person>&k=<kind>&t=<signature>),
// opened in a browser or sent by the mail app's one-click unsubscribe.
// The signature is an HMAC with EMAIL_SECRET, so links can't be forged.
//
// POST {"preview": true} with the secret returns every email, written for
// a sample person (or {"person": id}, whose unsubscribe links then work),
// without sending anything.

const url = Deno.env.get("SUPABASE_URL")!;
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const secret = Deno.env.get("EMAIL_SECRET") ?? "";
const resendKey = Deno.env.get("RESEND_API_KEY") ?? "";
const from = Deno.env.get("EMAIL_FROM") ??
  "Art and Artist <hello@artandartist.co.in>";
const SITE = "https://www.artandartist.co.in";
const SUPPORT = "support@artonym.in";

const db = {
  apikey: key,
  Authorization: `Bearer ${key}`,
  "Content-Type": "application/json",
};

type Due = {
  id: number;
  person_id: string;
  kind: "welcome" | "activity" | "messages" | "deletion";
  email: string | null;
  name: string;
  data: Record<string, unknown>;
  items: { text: string; type: string; id: string }[] | null;
};

type Email = { subject: string; html: string; text: string };

// ---- Unsubscribe links -----------------------------------------------------

async function sign(person: string, kind: string): Promise<string> {
  const k = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const mac = new Uint8Array(
    await crypto.subtle.sign(
      "HMAC",
      k,
      new TextEncoder().encode(`${person}:${kind}`),
    ),
  );
  return btoa(String.fromCharCode(...mac.slice(0, 16)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function unsubscribeLink(person: string, kind: string) {
  const t = await sign(person, kind);
  return `${url}/functions/v1/email?u=${encodeURIComponent(person)}&k=${kind}&t=${t}`;
}

// ---- Writing -----------------------------------------------------------------

const esc = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");

const first = (name: string) => (name || "there").trim().split(/\s+/)[0];

/// Where an activity item opens (as phone notifications do).
function pathFor(type: string, id: string): string {
  if (!id) return "/home";
  switch (type) {
    case "project":
    case "house_project":
      return `/project/${id}`;
    case "person":
      return `/person/${id}`;
    case "event":
      return `/event/${id}`;
    case "role":
      return `/opportunity/${id}`;
    default:
      return "/home";
  }
}

function layout(o: {
  heading: string;
  paragraphs: string[];
  list?: { text: string; href: string }[];
  button: { label: string; href: string };
  why: string;
  unsubscribe?: string;
}): { html: string; text: string } {
  const p = o.paragraphs.map((x) =>
    `<p style="margin:0 0 14px;font-size:16px;line-height:1.5;color:#1f2328">${x}</p>`
  ).join("");
  const list = o.list?.length
    ? `<ul style="margin:0 0 18px;padding-left:20px">${
      o.list.map((i) =>
        `<li style="margin:0 0 8px;font-size:16px;line-height:1.45"><a href="${i.href}" style="color:#1f2328">${esc(i.text)}</a></li>`
      ).join("")
    }</ul>`
    : "";
  const off = o.unsubscribe
    ? ` <a href="${o.unsubscribe}" style="color:#6b7280">Turn these emails off</a>, or change them in Settings → Notifications.`
    : "";
  const html = `<!doctype html><html><body style="margin:0;background:#f3f2ef;font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif">
<div style="max-width:560px;margin:0 auto;padding:28px 20px">
<div style="font-size:17px;font-weight:700;color:#1f2328;margin:0 0 18px">Art and Artist</div>
<div style="background:#ffffff;border-radius:14px;padding:28px 26px">
<h1 style="margin:0 0 16px;font-size:22px;line-height:1.3;color:#1f2328">${o.heading}</h1>
${p}${list}
<a href="${o.button.href}" style="display:inline-block;background:#1f2328;color:#ffffff;text-decoration:none;font-weight:600;font-size:15px;padding:12px 22px;border-radius:999px">${o.button.label}</a>
</div>
<p style="margin:18px 4px 0;font-size:12px;line-height:1.5;color:#6b7280">${o.why}${off}
Questions: <a href="mailto:${SUPPORT}" style="color:#6b7280">${SUPPORT}</a>.<br>
Artonym Private Limited, Kukatpally, Hyderabad 500075, India.</p>
</div></body></html>`;
  const strip = (s: string) => s.replace(/<[^>]+>/g, "").replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"');
  const text = [
    strip(o.heading),
    "",
    ...o.paragraphs.map(strip),
    ...(o.list ?? []).map((i) => `- ${i.text}: ${i.href}`),
    "",
    `${o.button.label}: ${o.button.href}`,
    "",
    strip(o.why) + (o.unsubscribe ? ` Turn these emails off: ${o.unsubscribe}` : ""),
    `Questions: ${SUPPORT}`,
  ].join("\n");
  return { html, text };
}

async function write(d: Due): Promise<Email> {
  const hi = esc(first(d.name));
  switch (d.kind) {
    case "welcome":
      return {
        subject: `Welcome to Art and Artist, ${first(d.name)}`,
        ...layout({
          heading: `Welcome, ${hi}`,
          paragraphs: [
            "Art and Artist is where film people find each other, work together and keep a true record of their work.",
            "A few things to do first: add your work and a showreel to your profile, accept the credits productions send you, and show interest in roles that fit your craft.",
          ],
          button: { label: "Open Art and Artist", href: `${SITE}/home` },
          why: "You're getting this because you just joined Art and Artist.",
        }),
      };
    case "activity": {
      const items = (d.items ?? []).filter((i) => i.text);
      const one = items.length === 1;
      return {
        subject: one ? items[0].text : `${items.length} updates on Art and Artist`,
        ...layout({
          heading: one ? "Something needs you" : `${items.length} things need you`,
          paragraphs: [`Hi ${hi}, here's what happened on Art and Artist:`],
          list: items.map((i) => ({ text: i.text, href: SITE + pathFor(i.type, i.id) })),
          button: { label: "Open Art and Artist", href: `${SITE}/home` },
          why: "You're getting this because you haven't seen these in the app yet.",
          unsubscribe: await unsubscribeLink(d.person_id, "activity"),
        }),
      };
    }
    case "messages": {
      const n = Number(d.data.messages ?? 1);
      const senders = ((d.data.senders as string[]) ?? []).filter(Boolean);
      const who = senders.length === 0
        ? "Someone"
        : senders.length === 1
        ? senders[0]
        : `${senders.slice(0, -1).join(", ")} and ${senders.at(-1)}`;
      return {
        subject: n === 1
          ? `${who} sent you a message`
          : `${n} unread messages from ${who}`,
        ...layout({
          heading: n === 1 ? "You have a new message" : `You have ${n} unread messages`,
          paragraphs: [
            `Hi ${hi}, ${esc(who)} ${n === 1 ? "sent you a message" : "sent you messages"} on Art and Artist.`,
            "Messages stay private to the chat, so they aren't in this email.",
          ],
          button: { label: "Read them", href: `${SITE}/inbox` },
          why: "You're getting this because you have unread messages.",
          unsubscribe: await unsubscribeLink(d.person_id, "messages"),
        }),
      };
    }
    case "deletion": {
      const on = new Date(String(d.data.on ?? Date.now() + 30 * 864e5));
      const date = on.toLocaleDateString("en-IN", {
        day: "numeric",
        month: "long",
        year: "numeric",
        timeZone: "Asia/Kolkata",
      });
      return {
        subject: `Your Art and Artist account will be deleted on ${date}`,
        ...layout({
          heading: "Your account is being deleted",
          paragraphs: [
            `Hi ${hi}, your account is now hidden from everyone, and it will be deleted for good on <b>${date}</b>.`,
            "Changed your mind? Sign in before then and it comes back as it was.",
            `If you didn't ask for this, sign in now to keep your account and write to ${SUPPORT}.`,
          ],
          button: { label: "Sign in to keep it", href: SITE },
          why: "You're getting this because your account was set to be deleted.",
        }),
      };
    }
  }
}

// ---- Sending -----------------------------------------------------------------

async function send(d: Due, e: Email): Promise<string | null> {
  const headers: Record<string, string> = {};
  if (d.kind === "activity" || d.kind === "messages") {
    const link = await unsubscribeLink(d.person_id, d.kind);
    headers["List-Unsubscribe"] = `<${link}>`;
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click";
  }
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${resendKey}`,
      "Content-Type": "application/json",
      // The same email is never sent twice, even if a run is retried.
      "Idempotency-Key": `art-and-artist-email-${d.id}`,
    },
    body: JSON.stringify({
      from,
      to: [d.email],
      reply_to: SUPPORT,
      subject: e.subject,
      html: e.html,
      text: e.text,
      headers,
    }),
  });
  if (res.ok) return null;
  return `resend ${res.status}: ${(await res.text()).slice(0, 200)}`;
}

async function rpc(name: string, body: unknown) {
  const res = await fetch(`${url}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: db,
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`${name}: ${res.status} ${await res.text()}`);
  const text = await res.text();
  return text ? JSON.parse(text) : null;
}

async function run() {
  if (!resendKey) return { sent: 0, note: "no RESEND_API_KEY: nothing sent" };
  const due = (await rpc("emails_due", { max_rows: 50 })) as Due[];
  let sent = 0;
  const failed: string[] = [];
  for (const d of due) {
    let problem: string | null = null;
    try {
      problem = d.email ? await send(d, await write(d)) : "no address";
    } catch (e) {
      problem = String(e).slice(0, 200);
    }
    await rpc("email_done", { email_id: d.id, ok: problem === null, problem });
    if (problem) failed.push(`${d.kind}: ${problem}`);
    else sent++;
    // Resend allows a couple of emails a second.
    await new Promise((r) => setTimeout(r, 600));
  }
  return { sent, failed };
}

async function preview(person = "sample") {
  const sample = (kind: Due["kind"], extra: Partial<Due> = {}): Due => ({
    id: 0,
    person_id: person,
    kind,
    email: "someone@example.com",
    name: "Asha Rao",
    data: {},
    items: null,
    ...extra,
  });
  const all = [
    sample("welcome"),
    sample("activity", {
      items: [
        { text: "Konark Pictures issued you a credit on Neela Akasham.", type: "project", id: "p1" },
        { text: "Vaish showed interest in your role: Cinematographer.", type: "interest", id: "i1" },
      ],
    }),
    sample("messages", { data: { messages: 3, chats: 2, senders: ["Vaish", "Konark Pictures"] } }),
    sample("deletion", { data: { on: new Date(Date.now() + 30 * 864e5).toISOString() } }),
  ];
  return Promise.all(all.map(async (d) => ({ kind: d.kind, ...(await write(d)) })));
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

// ---- Requests ------------------------------------------------------------------

async function unsubscribe(req: Request, q: URLSearchParams) {
  const person = q.get("u") ?? "";
  const kind = q.get("k") ?? "";
  const ok = ["activity", "messages", "news", "all"].includes(kind) &&
    person.length > 0 && safeEqual(q.get("t") ?? "", await sign(person, kind));
  if (!ok) {
    return new Response("This link isn't valid. Change your emails in Settings → Notifications.", {
      status: 400,
      headers: { "Content-Type": "text/plain; charset=utf-8" },
    });
  }
  await rpc("email_unsubscribe", { person, which: kind });
  const what = kind === "messages"
    ? "emails about unread messages"
    : kind === "activity"
    ? "emails about credits, interest and invitations"
    : "these emails";
  // One-click unsubscribe (a POST from the mail app) only needs a 200.
  return new Response(
    req.method === "POST"
      ? "ok"
      : `Done: you won't get ${what} from Art and Artist any more.\n\nYou can turn them back on in the app: Settings → Notifications.`,
    { headers: { "Content-Type": "text/plain; charset=utf-8" } },
  );
}

Deno.serve(async (req) => {
  const q = new URL(req.url).searchParams;
  if (q.has("u")) return unsubscribe(req, q);
  if (!secret || !safeEqual(req.headers.get("x-cron-secret"), secret)) {
    return new Response("Forbidden", { status: 403 });
  }
  try {
    const body = await req.json().catch(() => ({}));
    if (body?.preview) {
      return Response.json(await preview(String(body.person ?? "sample")));
    }
    // {"test": "someone@example.com"}: the four sample emails, to that
    // address only, marked as tests.
    if (typeof body?.test === "string") {
      if (!resendKey) return Response.json({ error: "no RESEND_API_KEY" }, { status: 500 });
      const stamp = Date.now();
      const results = [];
      for (const [i, e] of (await preview()).entries()) {
        const d = { id: `test-${stamp}-${i}`, person_id: "sample", kind: e.kind, email: body.test } as unknown as Due;
        results.push({ kind: e.kind, problem: await send(d, { ...e, subject: `[Test] ${e.subject}` }) });
        await new Promise((r) => setTimeout(r, 600));
      }
      return Response.json(results);
    }
    return Response.json(await run());
  } catch (e) {
    return Response.json({ error: String(e).slice(0, 300) }, { status: 500 });
  }
});
