// The picture and title shown under a pasted link in a post, event, project
// or review. Called by the app with the person's Clerk session token. It
// fetches the page itself, so it only goes to public web addresses: never
// to the server's own network, and never with anything private attached.

const url = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;

const webOrigins = new Set([
  "https://www.artandartist.co.in",
  "https://artandartist.co.in",
  "https://app.artonym.in",
]);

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

/// Whoever the token is for (only the caller's own profile row is readable).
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

/// An address that is not on the public internet.
function isPrivate(ip: string): boolean {
  if (ip.includes(":")) {
    const v = ip.toLowerCase();
    return v === "::1" || v === "::" || v.startsWith("fc") || v.startsWith("fd") ||
      v.startsWith("fe8") || v.startsWith("fe9") || v.startsWith("fea") ||
      v.startsWith("feb") || v.startsWith("::ffff:") || v.startsWith("64:ff9b:");
  }
  const p = ip.split(".").map(Number);
  if (p.length !== 4 || p.some((n) => !Number.isInteger(n))) return true;
  const [a, b] = p;
  return a === 0 || a === 10 || a === 127 || a >= 224 ||
    (a === 100 && b >= 64 && b <= 127) ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) ||
    (a === 192 && b === 0) ||
    (a === 198 && (b === 18 || b === 19));
}

/// A public web address, or null.
async function check(raw: string): Promise<URL | null> {
  let u: URL;
  try {
    u = new URL(raw);
  } catch {
    return null;
  }
  if (u.protocol !== "https:" && u.protocol !== "http:") return null;
  if (u.username || u.password) return null;
  if (u.port && u.port !== "80" && u.port !== "443") return null;
  const host = u.hostname.toLowerCase();
  if (
    !host.includes(".") || host.endsWith(".local") || host.endsWith(".internal") ||
    host === "localhost" || /^[\d.]+$/.test(host) || host.startsWith("[")
  ) return null;
  for (const type of ["A", "AAAA"] as const) {
    try {
      const found = await Deno.resolveDns(host, type);
      if (found.some((ip) => isPrivate(String(ip)))) return null;
    } catch {
      // No record of this kind.
    }
  }
  return u;
}

/// The first part of a page (up to 256 KB), following up to three redirects
/// that each pass the same check.
async function page(start: URL): Promise<{ html: string; at: URL } | null> {
  let at = start;
  for (let hop = 0; hop < 4; hop++) {
    const res = await fetch(at, {
      redirect: "manual",
      signal: AbortSignal.timeout(5000),
      headers: {
        "User-Agent": "ArtonymLinkPreview/1.0",
        Accept: "text/html,application/xhtml+xml",
        "Accept-Language": "en",
      },
    });
    if (res.status >= 300 && res.status < 400) {
      const next = res.headers.get("location");
      if (!next) return null;
      const safe = await check(new URL(next, at).toString());
      if (!safe) return null;
      at = safe;
      continue;
    }
    if (!res.ok) return null;
    const type = res.headers.get("content-type") ?? "";
    if (!type.includes("html")) return null;
    const reader = res.body?.getReader();
    if (!reader) return null;
    const parts: Uint8Array[] = [];
    let size = 0;
    while (size < 262144) {
      const { done, value } = await reader.read();
      if (done || !value) break;
      parts.push(value);
      size += value.length;
    }
    reader.cancel().catch(() => {});
    const all = new Uint8Array(size);
    let off = 0;
    for (const part of parts) {
      all.set(part, off);
      off += part.length;
    }
    return { html: new TextDecoder("utf-8", { fatal: false }).decode(all), at };
  }
  return null;
}

function decode(s: string): string {
  return s
    .replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#0?39;/g, "'")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&nbsp;/g, " ")
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/\s+/g, " ").trim();
}

/// What the page says about itself in its <meta> tags.
function tags(html: string): Record<string, string> {
  const out: Record<string, string> = {};
  const head = html.slice(0, 200000);
  for (const m of head.matchAll(/<meta\s+[^>]*>/gi)) {
    const tag = m[0];
    const key = /(?:property|name)\s*=\s*["']([^"']+)["']/i.exec(tag)?.[1]
      ?.toLowerCase();
    const val = /content\s*=\s*"([^"]*)"|content\s*=\s*'([^']*)'/i.exec(tag);
    const content = val?.[1] ?? val?.[2];
    if (key && content && !(key in out)) out[key] = decode(content);
  }
  const title = /<title[^>]*>([\s\S]*?)<\/title>/i.exec(head)?.[1];
  if (title) out["<title>"] = decode(title);
  return out;
}

/// YouTube and Vimeo put their tags too deep in a huge page to read part of
/// it; each has an official lookup for the title and picture instead.
async function oembed(u: URL) {
  const host = u.hostname.toLowerCase().replace(/^(www|m)\./, "");
  const api = host === "youtube.com" || host === "youtu.be"
    ? "https://www.youtube.com/oembed"
    : host === "vimeo.com"
    ? "https://vimeo.com/api/oembed.json"
    : null;
  if (!api) return null;
  const res = await fetch(`${api}?format=json&url=${encodeURIComponent(u.toString())}`, {
    signal: AbortSignal.timeout(5000),
    headers: { "User-Agent": "ArtonymLinkPreview/1.0" },
  });
  if (!res.ok) return null;
  const j = (await res.json()) as {
    title?: string;
    thumbnail_url?: string;
    provider_name?: string;
  };
  const image = j.thumbnail_url?.startsWith("https://") ? j.thumbnail_url : "";
  if (!j.title && !image) return null;
  return {
    url: u.toString(),
    title: (j.title ?? "").slice(0, 200),
    site: (j.provider_name ?? host).slice(0, 80),
    description: "",
    image,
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
  if (!(await caller(req))) return new Response("Sign in first", { status: 401 });
  const body = (await req.json().catch(() => ({}))) as { url?: string };
  if (typeof body.url !== "string" || body.url.length > 2000) {
    return Response.json({ error: "bad_url" }, { status: 400 });
  }
  const start = await check(body.url);
  if (!start) return Response.json({ error: "bad_url" }, { status: 400 });
  try {
    const rich = await oembed(start).catch(() => null);
    if (rich) {
      return Response.json(rich, {
        headers: { "Cache-Control": "private, max-age=3600" },
      });
    }
    const got = await page(start);
    if (!got) return Response.json({ error: "no_preview" });
    const t = tags(got.html);
    const title = t["og:title"] ?? t["twitter:title"] ?? t["<title>"] ?? "";
    let image = t["og:image"] ?? t["twitter:image"] ?? "";
    try {
      const abs = image ? new URL(image, got.at) : null;
      image = abs && abs.protocol === "https:" ? abs.toString() : "";
    } catch {
      image = "";
    }
    if (!title && !image) return Response.json({ error: "no_preview" });
    return Response.json(
      {
        url: got.at.toString(),
        title: title.slice(0, 200),
        site: (t["og:site_name"] ?? got.at.hostname.replace(/^www\./, ""))
          .slice(0, 80),
        description: (t["og:description"] ?? t["description"] ?? "").slice(0, 240),
        image,
      },
      { headers: { "Cache-Control": "private, max-age=3600" } },
    );
  } catch {
    return Response.json({ error: "no_preview" });
  }
}
