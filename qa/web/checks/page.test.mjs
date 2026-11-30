// Tests for the public-page and sitemap functions (hosting/api), run
// without a network: the database and index.html are stand-ins.
//   node --test "qa/web/checks/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('../../../', import.meta.url));
const INDEX = fs.readFileSync(`${ROOT}mobile/web/index.html`, 'utf8');
process.env.SUPABASE_URL = 'https://db.example';
process.env.SUPABASE_PUBLISHABLE_KEY = 'pk';

let card = null;
let sitemap = [];
globalThis.fetch = async (url, init) => {
  const u = String(url);
  if (u.endsWith('/index.html')) return new Response(INDEX, { status: 200 });
  if (u.endsWith('/rpc/public_card')) {
    const body = JSON.parse(init.body);
    assert.match(body.ref, /^[A-Za-z0-9_-]+$/, 'only clean ids reach the database');
    return Response.json(card);
  }
  if (u.endsWith('/rpc/public_sitemap')) return Response.json(sitemap);
  throw new Error(`unexpected fetch ${u}`);
};
const page = (await import(new URL("../../../hosting/api/page.js", import.meta.url))).default;
const map = (await import(new URL("../../../hosting/api/sitemap.js", import.meta.url))).default;
const get = async (kind, id) => (await page(new Request(`https://site.example/api/page?kind=${kind}&id=${encodeURIComponent(id)}`))).text();

test('a profile gets its own title, description, preview and readable card', async () => {
  card = { kind: 'person', id: 'p1', name: 'Kiran Varma', headline: 'Director of Photography', city: 'Hyderabad', photo: 'u/1/a.jpg', verified: true, summary: 'Shoots features.' };
  const html = await get('person', 'p1');
  assert.match(html, /<title>Kiran Varma – Director of Photography in Hyderabad \| Art and Artist<\/title>/);
  assert.match(html, /<meta name="description" content="Shoots features.">/);
  assert.match(html, /og:image" content="https:\/\/db.example\/storage\/v1\/object\/public\/media\/u\/1\/a.jpg"/);
  assert.match(html, /<link rel="canonical" href="https:\/\/www.artandartist.co.in\/person\/p1">/);
  assert.match(html, /class="aa-card"/);
  assert.match(html, /"@type":"Person"/);
  assert.equal(html.match(/<title>/g).length, 1, 'one title');
  assert.equal(html.match(/name="description"/g).length, 1, 'one description');
  assert.ok(!html.includes('class="aa-page aa-splash"'), 'the card replaces the splash');
  assert.ok(html.includes('flutter_bootstrap.js'), 'the app still loads');
});

test('text people write cannot inject markup or scripts', async () => {
  card = { kind: 'person', id: 'p2', name: '<script>alert(1)</script>"><img src=x onerror=alert(2)>', headline: "</title><script>x()</script>", city: '&', summary: '</script><script>evil()</script>' };
  const html = await get('person', 'p2');
  assert.ok(!html.includes('<script>alert(1)'), 'name escaped');
  assert.ok(!html.includes('<img src=x'), 'attribute break-out escaped');
  assert.ok(!/<script>evil\(\)/.test(html), 'summary escaped');
  const ld = html.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1];
  assert.ok(!ld.includes('<'), 'structured data has no raw "<"');
  JSON.parse(ld);
  // Only the app's own scripts and the data block remain.
  const scripts = [...html.matchAll(/<script([^>]*)>/g)].map((m) => m[1].trim());
  assert.deepEqual(scripts.sort(), [
    'src="/_vercel/insights/script.js" defer',
    'src="/_vercel/speed-insights/script.js" defer',
    'src="boot.js"',
    'src="flutter_bootstrap.js" async',
    'src="passkey_stub.js"',
    'type="application/ld+json"',
  ].sort());
});

test('a role, a house and a project read well', async () => {
  card = { kind: 'role', id: 'r1', title: 'Gaffer', type: 'crew', city: 'Chennai', dates: 'Jan–Mar', open: true, project: 'Salt Water', house: 'Neela Akasham', image: null };
  let html = await get('opportunity', 'r1');
  assert.match(html, /<title>Gaffer – Salt Water · Chennai \| Art and Artist<\/title>/);
  assert.match(html, /Crew role: Gaffer on Salt Water, posted by Neela Akasham in Chennai. Open now/);
  assert.match(html, /og:image" content="https:\/\/www.artandartist.co.in\/og.png"/);
  card = { kind: 'house', id: 'h1', name: 'Neela Akasham', city: 'Chennai', summary: '', logo: null, cover: null, verified: false };
  html = await get('org', 'h1');
  assert.match(html, /<title>Neela Akasham – Production house in Chennai/);
  card = { kind: 'project', id: 'f1', title: 'Salt Water', year: '2026', format: 'Feature film · Tamil', summary: 'A swim.', poster: null, house: 'Neela Akasham', stage: 'Post' };
  html = await get('project', 'f1');
  assert.match(html, /<title>Salt Water \(2026\) – Feature film · Tamil/);
});

test('private, missing or odd links are kept out of search', async () => {
  card = null;
  for (const [kind, id] of [['person', 'gone'], ['person', '../../etc'], ['person', '<x>'], ['nope', 'p1']]) {
    const html = await get(kind, id);
    assert.match(html, /<meta name="robots" content="noindex">/, `${kind}/${id}`);
    assert.ok(html.includes('class="aa-page aa-splash"'), 'the plain loading screen');
  }
});

test('the sitemap lists public pages under their app addresses', async () => {
  sitemap = [{ kind: 'person', id: 'p1', updated: '2026-11-30T10:00:00Z' }, { kind: 'role', id: 'r1' }, { kind: 'house', id: 'bad id' }];
  const xml = await (await map(new Request('https://site.example/api/sitemap'))).text();
  assert.match(xml, /<loc>https:\/\/www.artandartist.co.in\/person\/p1<\/loc><lastmod>2026-11-30<\/lastmod>/);
  assert.match(xml, /<loc>https:\/\/www.artandartist.co.in\/opportunity\/r1<\/loc>/);
  assert.ok(!xml.includes('bad id'));
  assert.match(xml, /<loc>https:\/\/www.artandartist.co.in\/privacy<\/loc>/);
});
