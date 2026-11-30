// Public pages: /person/:id, /org/:id, /opportunity/:id and /project/:id.
//
// The web app draws everything on a canvas, so search engines and link
// previews (WhatsApp, LinkedIn, X) can't read it. For these four kinds of
// page this serves the app's index.html with the page's own title,
// description, preview image and a plain HTML card of the public details,
// read from the database's public_card function (supabase/migrations/
// 20261130000000_public_cards.sql). Everything else stays members-only.
// The card also shows while the app loads; web/boot.js removes it when the
// app's first frame is drawn.
export const config = { runtime: 'edge' };

const SITE = 'https://www.artandartist.co.in';
const KINDS = {
  person: 'person',
  org: 'house',
  opportunity: 'role',
  project: 'project',
};

export default async function handler(req) {
  const url = new URL(req.url);
  const path = url.searchParams.get('kind') ?? '';
  const id = url.searchParams.get('id') ?? '';
  const kind = KINDS[path];
  const shell = await fetch(new URL('/index.html', url), {
    headers: { 'x-page': '1' },
  });
  let html = await shell.text();
  if (!shell.ok) return new Response(html, { status: shell.status });

  let card = null;
  if (kind && /^[A-Za-z0-9_-]{1,64}$/.test(id)) {
    card = await read(kind, id).catch(() => null);
  }
  const page = card ? describe(card, `${SITE}/${path}/${id}`) : null;
  if (page) {
    html = html
      .replace(/<title>[^<]*<\/title>/, '')
      .replace(/<meta name="description"[^>]*>/, '')
      .replace(/<!--og-->[\s\S]*?<!--\/og-->/, '')
      .replace('</head>', `${head(page)}\n</head>`)
      .replace(/<div id="aa-boot"[\s\S]*?<!--\/aa-boot-->/, body(page));
  } else {
    // Gone, private or members-only: the app explains; search engines skip it.
    html = html.replace(
      '</head>',
      '  <meta name="robots" content="noindex">\n</head>',
    );
  }
  return new Response(html, {
    status: 200,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      // Shared caches keep a page for five minutes; browsers always ask.
      'cache-control': 'public, max-age=0, s-maxage=300, stale-while-revalidate=600',
    },
  });
}

async function read(kind, id) {
  const base = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_PUBLISHABLE_KEY;
  if (!base || !key) return null;
  const res = await fetch(`${base}/rest/v1/rpc/public_card`, {
    method: 'POST',
    headers: { apikey: key, 'content-type': 'application/json' },
    body: JSON.stringify({ kind, ref: id }),
  });
  if (!res.ok) return null;
  return res.json();
}

function photo(stored) {
  if (!stored) return null;
  if (/^https:\/\//.test(stored)) return stored;
  return `${process.env.SUPABASE_URL}/storage/v1/object/public/media/${stored
    .split('/')
    .map(encodeURIComponent)
    .join('/')}`;
}

const join = (parts, sep = ' · ') => parts.filter((p) => p).join(sep);

// The title, description, image and card lines for one public card.
function describe(c, canonical) {
  switch (c.kind) {
    case 'person': {
      const what = c.headline || c.craft;
      return {
        canonical,
        title: join([c.name, join([what, c.city && `in ${c.city}`], ' ')], ' – '),
        description:
          c.summary ||
          `${c.name}${what ? `, ${what}` : ''}${c.city ? ` in ${c.city}` : ''}. See their work and credits on Art and Artist.`,
        image: photo(c.photo),
        round: true,
        heading: c.name,
        verified: c.verified,
        lines: [what, c.city],
        summary: c.summary,
        cta: `See ${c.name.split(' ')[0]}'s work and credits`,
        ld: {
          '@type': 'Person',
          name: c.name,
          jobTitle: what || undefined,
          address: c.city ? { '@type': 'PostalAddress', addressLocality: c.city } : undefined,
          image: photo(c.photo) || undefined,
          url: canonical,
        },
      };
    }
    case 'house':
      return {
        canonical,
        title: join([c.name, join(['Production house', c.city && `in ${c.city}`], ' ')], ' – '),
        description:
          c.summary || `${c.name}, a production house${c.city ? ` in ${c.city}` : ''}, on Art and Artist.`,
        image: photo(c.cover) || photo(c.logo),
        round: false,
        heading: c.name,
        verified: c.verified,
        lines: ['Production house', c.city],
        summary: c.summary,
        cta: `See ${c.name}'s projects and open roles`,
        ld: {
          '@type': 'Organization',
          name: c.name,
          description: c.summary || undefined,
          logo: photo(c.logo) || undefined,
          address: c.city ? { '@type': 'PostalAddress', addressLocality: c.city } : undefined,
          url: canonical,
        },
      };
    case 'role': {
      const by = c.house || c.by;
      const kind = { crew: 'Crew role', casting: 'Casting call', collab: 'Collaboration' }[c.type] ?? 'Role';
      return {
        canonical,
        title: join([c.title, join([c.project, c.city])], ' – '),
        description: `${kind}: ${c.title}${c.project ? ` on ${c.project}` : ''}${by ? `, posted by ${by}` : ''}${c.city ? ` in ${c.city}` : ''}.${c.open ? ' Open now on Art and Artist.' : ' This role has closed.'}`,
        image: photo(c.image),
        round: false,
        heading: c.title,
        lines: [join([kind, c.project]), join([by, c.city, c.dates])],
        badge: c.open ? 'Open' : 'Closed',
        cta: c.open ? 'See the role and send your interest' : 'See similar open roles',
      };
    }
    case 'project':
      return {
        canonical,
        title: join([c.year ? `${c.title} (${c.year})` : c.title, c.format], ' – '),
        description:
          c.summary || `${c.title}${c.format ? `, ${c.format}` : ''}${c.house ? ` from ${c.house}` : ''}, on Art and Artist.`,
        image: photo(c.poster),
        round: false,
        heading: c.title,
        lines: [join([c.format, c.year]), join([c.house, c.stage])],
        summary: c.summary,
        cta: 'See the cast, crew and credits',
        ld: {
          '@type': 'CreativeWork',
          name: c.title,
          description: c.summary || undefined,
          dateCreated: c.year || undefined,
          image: photo(c.poster) || undefined,
          producer: c.house ? { '@type': 'Organization', name: c.house } : undefined,
          url: canonical,
        },
      };
  }
  return null;
}

const esc = (s) =>
  String(s ?? '').replace(/[&<>"']/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[ch]);

function head(p) {
  const title = `${p.title} | Art and Artist`;
  const desc = p.description.replace(/\s+/g, ' ').trim().slice(0, 300);
  const image = p.image || `${SITE}/og.png`;
  const tags = [
    `<title>${esc(title)}</title>`,
    `<meta name="description" content="${esc(desc)}">`,
    `<link rel="canonical" href="${esc(p.canonical)}">`,
    `<meta property="og:site_name" content="Art and Artist">`,
    `<meta property="og:type" content="${p.ld?.['@type'] === 'Person' ? 'profile' : 'website'}">`,
    `<meta property="og:title" content="${esc(p.title)}">`,
    `<meta property="og:description" content="${esc(desc)}">`,
    `<meta property="og:url" content="${esc(p.canonical)}">`,
    `<meta property="og:image" content="${esc(image)}">`,
    `<meta name="twitter:card" content="${p.image && !p.round ? 'summary_large_image' : 'summary'}">`,
  ];
  if (p.ld) {
    const ld = JSON.stringify({ '@context': 'https://schema.org', ...p.ld }).replace(/</g, '\\u003c');
    tags.push(`<script type="application/ld+json">${ld}</script>`);
  }
  return tags.map((t) => `  ${t}`).join('\n');
}

function body(p) {
  const img = p.image
    ? `<img class="aa-img${p.round ? ' aa-round' : ''}" src="${esc(p.image)}" alt="" width="96" height="96">`
    : '';
  const lines = p.lines
    .filter((l) => l)
    .map((l, i) => `<p class="${i ? 'aa-sub' : 'aa-lead'}">${esc(l)}</p>`)
    .join('');
  return `<div id="aa-boot" class="aa-page">
    <header class="aa-top"><a href="/" class="aa-brand"><img src="icons/Icon-192.png" alt="" width="28" height="28">Art and Artist</a></header>
    <main class="aa-card">
      ${img}
      <h1>${esc(p.heading)}${p.verified ? ' <span class="aa-tick" title="Verified">✓</span>' : ''}${p.badge ? ` <span class="aa-badge">${esc(p.badge)}</span>` : ''}</h1>
      ${lines}
      ${p.summary ? `<p class="aa-summary">${esc(p.summary)}</p>` : ''}
      <p class="aa-cta">${esc(p.cta)} on Art and Artist.</p>
      <p class="aa-loading" aria-live="polite">Opening the app…</p>
    </main>
  </div><!--/aa-boot-->`;
}
