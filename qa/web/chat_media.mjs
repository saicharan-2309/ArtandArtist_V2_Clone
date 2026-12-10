// Sends a photo in a chat through the real website build, end to end: two
// throwaway people (hidden from search and search engines) on production,
// a 3000×2000 photo with a location in it chosen in the browser, then checks
// what reached the server: a 1600-pixel photo and a small copy, both
// without the location, and a tiny preview in the message. Everything is
// deleted at the end.
//
//   node qa/web/chat_media.mjs <photo.jpg>     (from the repo root; needs a
//   fresh `flutter build web` with env/prod.json in mobile/build/web)
// Make the photo with: cd mobile && dart run tool/test_photo.dart <photo.jpg>
import { chromium } from 'playwright-core';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const OUT = fileURLToPath(new URL('out/', import.meta.url));
const photo = process.argv[2];
if (!photo || !fs.existsSync(photo)) throw new Error('usage: node qa/web/chat_media.mjs <photo.jpg>');

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const URL_ = app.SUPABASE_URL;
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };
const legal = fs.readFileSync('mobile/lib/features/settings/legal_text.dart', 'utf8').match(/legalVersion = '([^']+)'/)[1];

const results = [];
const check = (ok, what, detail = '') => { results.push(ok); console.log(`${ok ? 'ok    ' : 'FAILED'} ${what}${!ok && detail ? `  (${detail})` : ''}`); };

/// A signed-up person nobody can find: hidden from search and search engines.
async function person(first) {
  const u = await (await fetch('https://api.clerk.com/v1/users', { method: 'POST', headers: clerkH,
    body: JSON.stringify({ email_address: [`webtest-${first.toLowerCase()}${Date.now().toString(36)}@artonym.in`], first_name: first, last_name: 'Tester', skip_password_requirement: true }) })).json();
  const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: clerkH, body: JSON.stringify({ user_id: u.id }) })).json()).token;
  const j = await (await fetch('https://clerk.artonym.in/v1/client/sign_ins?_is_native=true', { method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...UA }, body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) })).json();
  const h = { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${j.client.sessions[0].last_active_token.jwt}`, 'Content-Type': 'application/json' };
  const [me] = await (await fetch(`${URL_}/rest/v1/rpc/ensure_account`, { method: 'POST', headers: h, body: '{}' })).json();
  const pid = me.person_id;
  const ok = (r) => { if (!r.ok) throw new Error(`set-up failed: ${r.status} ${r.url}`); };
  ok(await fetch(`${URL_}/rest/v1/person_settings`, { method: 'POST', headers: { ...h, Prefer: 'resolution=merge-duplicates,return=minimal' },
    body: JSON.stringify({ person_id: pid, show_in_search: false, search_engines: false }) }));
  ok(await fetch(`${URL_}/rest/v1/consents`, { method: 'POST', headers: { ...h, Prefer: 'resolution=ignore-duplicates,return=minimal' },
    body: JSON.stringify([['terms', legal], ['privacy', legal], ['guidelines', legal], ['age', 'confirmed']].map(([document, version]) => ({ person_id: pid, document, version }))) }));
  ok(await fetch(`${URL_}/rest/v1/people?id=eq.${pid}`, { method: 'PATCH', headers: { ...h, Prefer: 'return=minimal' },
    body: JSON.stringify({ name: `${first} Tester`, onboarded_at: new Date().toISOString() }) }));
  return { uid: u.id, pid, h };
}

/// A JPEG's size, read from its frame header; and whether it carries Exif.
function jpegInfo(buf) {
  let i = 2, exif = false;
  while (i < buf.length) {
    if (buf[i] !== 0xff) return null;
    const m = buf[i + 1], len = buf.readUInt16BE(i + 2);
    if (m === 0xe1 && buf.toString('latin1', i + 4, i + 8) === 'Exif') exif = true;
    if (m >= 0xc0 && m <= 0xc2) return { h: buf.readUInt16BE(i + 5), w: buf.readUInt16BE(i + 7), exif };
    i += 2 + len;
  }
  return null;
}

const server = spawn(process.execPath, ['qa/web/serve.mjs'], { stdio: 'ignore' });
let A, B, conv, ctx;
try {
  [A, B] = [await person('Ada'), await person('Bo')];
  conv = await (await fetch(`${URL_}/rest/v1/rpc/start_conversation`, { method: 'POST', headers: A.h,
    body: JSON.stringify({ with_person: B.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null }) })).json();
  // The local server, once it answers.
  process.env.NODE_TLS_REJECT_UNAUTHORIZED = '0';
  for (let i = 0; i < 60; i++) {
    if (await fetch('https://127.0.0.1:8443/').then((r) => r.ok, () => false)) break;
    await new Promise((r) => setTimeout(r, 1000));
  }
  process.env.NODE_TLS_REJECT_UNAUTHORIZED = '1';

  const profile = `${OUT}profiles/chat-media-${Date.now()}`;
  ctx = await chromium.launchPersistentContext(profile, { channel: 'msedge', headless: true, viewport: { width: 1280, height: 860 },
    ignoreHTTPSErrors: true, args: ['--host-resolver-rules=MAP app.artonym.in:443 127.0.0.1:8443'] });
  const page = ctx.pages()[0] ?? (await ctx.newPage());
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message.slice(0, 200)));
  page.on('response', (r) => { if (r.status() >= 400 && /storage|rest\/v1\/messages/.test(r.url())) errors.push(`HTTP ${r.status()} ${r.url().split('?')[0]}`); });

  // Signed in as A, the way the site does after an emailed code.
  await page.goto('https://app.artonym.in/');
  await page.waitForSelector('flutter-view', { state: 'attached', timeout: 120000 });
  await page.waitForTimeout(6000);
  const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: clerkH, body: JSON.stringify({ user_id: A.uid }) })).json()).token;
  const signed = await page.evaluate(async (tk) => {
    const store = JSON.parse(localStorage.getItem('clerk_sdk') || '{}');
    const key = Object.keys(store).find((k) => k.startsWith('_clerkClient_Token_'));
    const r = await fetch('/api/clerk/v1/client/sign_ins?_is_native=true', { method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', Authorization: key ? store[key] : '' },
      body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) });
    const auth = r.headers.get('authorization');
    if (auth && key) { store[key] = auth; localStorage.setItem('clerk_sdk', JSON.stringify(store)); }
    return r.status;
  }, tk);
  check(signed === 200, 'signed in on the website', signed);

  await page.goto(`https://app.artonym.in/conversation/${conv}`);
  await page.waitForSelector('flutter-view', { state: 'attached', timeout: 120000 });
  await page.waitForTimeout(12000);
  const ph = await page.$('flt-semantics-placeholder');
  if (ph) { await ph.evaluate((e) => e.click()); await page.waitForTimeout(800); }
  const attach = page.locator('flt-semantics').filter({ hasText: /photos or videos/i })
    .or(page.locator('flt-semantics[aria-label*="photos or videos" i]')).last();
  check(await attach.count() > 0, 'the chat has a button to send photos and videos');
  if (await attach.count() === 0) {
    await page.screenshot({ path: `${OUT}shots/chat-media-missing.png` });
    console.log(await page.$$eval('flt-semantics', (els) => [...new Set(els.map((e) => (e.getAttribute('aria-label') || e.textContent || '').trim().slice(0, 60)).filter(Boolean))].join(' | ')));
    throw new Error('no attach button');
  }

  const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15000 }), attach.click()]);
  await chooser.setFiles(photo);
  const started = Date.now();
  let msg;
  for (let i = 0; i < 40 && !msg; i++) {
    await page.waitForTimeout(1500);
    const rows = await (await fetch(`${URL_}/rest/v1/messages?conversation_id=eq.${conv}&media=not.is.null&select=id,media,body:message_text`, { headers: svc })).json();
    msg = rows[0];
  }
  check(!!msg, 'the photo was sent', errors.join(' | '));
  if (msg) {
    console.log(`       sent in ${((Date.now() - started) / 1000).toFixed(1)} s`);
    const m = msg.media;
    check(m.kind === 'photo' && m.w === 1600 && m.h === 1067, 'the message records a 1600×1067 photo', JSON.stringify({ w: m.w, h: m.h }));
    const preview = Buffer.from(m.preview ?? '', 'base64');
    check(preview.length > 0 && preview.length < 3000 && jpegInfo(preview)?.w === 24, `a tiny preview travels in the message (${preview.length} bytes)`);
    check(msg.body === '📷 Photo', 'older versions of the app see "📷 Photo"', msg.body);
    const get = async (path) => Buffer.from(await (await fetch(`${URL_}/storage/v1/object/authenticated/chat/${path}`, { headers: svc })).arrayBuffer());
    const full = await get(m.path), thumb = await get(m.thumb);
    const fi = jpegInfo(full), ti = jpegInfo(thumb);
    check(fi?.w === 1600 && fi?.h === 1067, `the stored photo is 1600×1067 (${Math.round(full.length / 1024)} KB, was ${Math.round(fs.statSync(photo).size / 1024)} KB)`, JSON.stringify(fi));
    check(ti?.w === 480, `the small copy is 480 wide (${Math.round(thumb.length / 1024)} KB)`, JSON.stringify(ti));
    check(!fi?.exif && !ti?.exif && !full.includes('TestCam') && !thumb.includes('TestCam'), 'no location or camera details reached the server');
  }
  await page.waitForTimeout(3000);
  await page.screenshot({ path: `${OUT}shots/chat-media.png` });
  console.log(`       screenshot: qa/web/out/shots/chat-media.png`);
  check(errors.length === 0, 'no errors in the browser', errors.join(' | '));
} finally {
  await ctx?.close().catch(() => {});
  server.kill();
  for (const who of [A, B].filter(Boolean)) {
    const convs = await (await fetch(`${URL_}/rest/v1/conversation_parties?select=conversation_id&person_id=eq.${who.pid}`, { headers: svc })).json();
    for (const x of convs) {
      const list = await (await fetch(`${URL_}/storage/v1/object/list/chat`, { method: 'POST', headers: svc, body: JSON.stringify({ prefix: `${x.conversation_id}/${who.pid}`, limit: 100 }) })).json();
      const names = Array.isArray(list) ? list.map((f) => `${x.conversation_id}/${who.pid}/${f.name}`) : [];
      if (names.length) await fetch(`${URL_}/storage/v1/object/chat`, { method: 'DELETE', headers: svc, body: JSON.stringify({ prefixes: names }) });
      await fetch(`${URL_}/rest/v1/conversations?id=eq.${x.conversation_id}`, { method: 'DELETE', headers: svc });
    }
    await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
      body: JSON.stringify({ profile_id: who.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() }) });
    const p = await fetch(`${URL_}/rest/v1/rpc/purge_account`, { method: 'POST', headers: svc, body: JSON.stringify({ account: who.uid }) });
    const k = await fetch(`https://api.clerk.com/v1/users/${who.uid}`, { method: 'DELETE', headers: clerkH });
    console.log(`cleaned ${who.uid}: data ${p.status}, sign-in ${k.status}`);
    if (p.status !== 204 || k.status !== 200) process.exitCode = 1;
  }
}
const failed = results.filter((x) => !x).length;
console.log(`\n${results.length - failed} of ${results.length} checks pass${failed ? `, ${failed} FAILED` : ''}`);
process.exit(process.exitCode || failed ? 1 : 0);
