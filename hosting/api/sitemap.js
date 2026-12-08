// /sitemap.xml: every public card's address (public_sitemap in
// supabase/migrations/20261130000000_public_cards.sql), plus the home page
// and the legal pages, for search engines.
export const config = { runtime: 'edge' };

const SITE = 'https://www.artandartist.co.in';
const PATHS = { person: 'person', house: 'org', role: 'opportunity', project: 'project' };
const FIXED = ['/', '/privacy', '/terms', '/guidelines', '/delete-account', '/help'];

export default async function handler() {
  let rows = [];
  try {
    const res = await fetch(`${process.env.SUPABASE_URL}/rest/v1/rpc/public_sitemap`, {
      method: 'POST',
      headers: {
        apikey: process.env.SUPABASE_PUBLISHABLE_KEY,
        'content-type': 'application/json',
      },
      body: '{}',
    });
    if (res.ok) rows = await res.json();
  } catch {
    // The fixed pages still go out.
  }
  const urls = [
    ...FIXED.map((p) => `<url><loc>${SITE}${p}</loc></url>`),
    ...rows
      .filter((r) => PATHS[r.kind] && /^[A-Za-z0-9_-]{1,64}$/.test(r.id))
      .map(
        (r) =>
          `<url><loc>${SITE}/${PATHS[r.kind]}/${r.id}</loc>${
            r.updated ? `<lastmod>${new Date(r.updated).toISOString().slice(0, 10)}</lastmod>` : ''
          }</url>`,
      ),
  ];
  const xml = `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.join('\n')}\n</urlset>\n`;
  return new Response(xml, {
    headers: {
      'content-type': 'application/xml; charset=utf-8',
      'cache-control': 'public, max-age=0, s-maxage=3600',
    },
  });
}
