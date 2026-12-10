// Photos and videos in chats, on production, with three throwaway accounts
// that never finish signing up: A and B share a chat, C doesn't. Files are
// private to the chat, each person writes only to their own folder, and a
// message can only point at its sender's files in that chat. Everything is
// deleted at the end.
//   node qa/security/chat_media.mjs          (from the repo root)
import fs from 'node:fs';

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const URL_ = app.SUPABASE_URL;
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function account(tag) {
  const u = await (await fetch('https://api.clerk.com/v1/users', { method: 'POST', headers: clerkH,
    body: JSON.stringify({ email_address: [`webtest-${tag}${Date.now().toString(36)}@artonym.in`], skip_password_requirement: true }) })).json();
  const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: clerkH, body: JSON.stringify({ user_id: u.id }) })).json()).token;
  const j = await (await fetch('https://clerk.artonym.in/v1/client/sign_ins?_is_native=true', { method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...UA }, body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) })).json();
  const jwt = j.client.sessions[0].last_active_token.jwt;
  const h = { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${jwt}`, 'Content-Type': 'application/json' };
  const [me] = await (await fetch(`${URL_}/rest/v1/rpc/ensure_account`, { method: 'POST', headers: h, body: '{}' })).json();
  return { uid: u.id, pid: me.person_id, h, jwt };
}


const results = [];
const check = (ok, what, detail = '') => { results.push(ok); console.log(`${ok ? 'ok    ' : 'FAILED'} ${what}${!ok && detail ? `  (${detail})` : ''}`); };

// A tiny real JPEG (1×1).
const jpeg = Buffer.from('/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=', 'base64');
const upload = (who, path, bytes = jpeg, type = 'image/jpeg', upsert = false) => fetch(`${URL_}/storage/v1/object/chat/${path}`, {
  method: 'POST', headers: { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${who.jwt}`, 'Content-Type': type, ...(upsert ? { 'x-upsert': 'true' } : {}) }, body: bytes });
const sign = (who, path) => fetch(`${URL_}/storage/v1/object/sign/chat/${path}`, {
  method: 'POST', headers: { ...who.h }, body: JSON.stringify({ expiresIn: 60 }) });
const send = (who, conv, media, body = '📷 Photo') => fetch(`${URL_}/rest/v1/messages`, { method: 'POST',
  headers: { ...who.h, Prefer: 'return=minimal' },
  body: JSON.stringify({ id: crypto.randomUUID().replaceAll('-', ''), conversation_id: conv, sender_id: who.pid, body, media }) });

let A, B, C;
try {
  [A, B, C] = [await account('ma'), await account('mb'), await account('mc')];
  const start = (x, y) => fetch(`${URL_}/rest/v1/rpc/start_conversation`, { method: 'POST', headers: x.h,
    body: JSON.stringify({ with_person: y.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null }) }).then((r) => r.json());
  const conv = await start(A, B);
  const other = await start(A, C);
  const mine = `${conv}/${A.pid}/p1.jpg`;

  let r = await upload(A, mine);
  check(r.ok, 'A uploads a photo into their own folder of the chat', r.status);
  r = await upload(A, `${conv}/${B.pid}/fake.jpg`);
  check(!r.ok, "A can't upload into B's folder", r.status);
  r = await upload(C, `${conv}/${C.pid}/in.jpg`);
  check(!r.ok, "an outsider can't upload into the chat", r.status);
  r = await upload(A, `${conv}/${A.pid}/page.html`, Buffer.from('<script>alert(1)</script>'), 'text/html');
  check(!r.ok, "a web page can't be uploaded as chat media", r.status);
  r = await upload(A, mine, jpeg, 'image/jpeg', true);
  check(!r.ok, "a sent file can't be replaced", r.status);

  r = await sign(B, mine);
  const signed = r.ok ? (await r.json()).signedURL : null;
  const got = signed ? await fetch(`${URL_}/storage/v1${signed}`) : null;
  check(got?.ok && (await got.arrayBuffer()).byteLength === jpeg.length, 'B (in the chat) can open it', r.status);
  r = await sign(C, mine);
  check(!r.ok, "an outsider can't open it", r.status);
  r = await fetch(`${URL_}/storage/v1/object/public/chat/${mine}`);
  check(!r.ok, "it isn't reachable by a public link", r.status);
  r = await fetch(`${URL_}/storage/v1/object/chat`, { method: 'DELETE', headers: { ...A.h }, body: JSON.stringify({ prefixes: [mine] }) });
  const still = await sign(B, mine);
  check(still.ok, "members can't delete it (only the nightly cleanup can)", `${r.status}/${still.status}`);

  const preview = jpeg.toString('base64');
  r = await send(A, conv, { kind: 'photo', path: mine, thumb: mine, w: 1, h: 1, preview });
  check(r.ok, 'A sends a photo message', `${r.status} ${r.ok ? '' : await r.text()}`);
  r = await send(A, conv, { kind: 'photo', path: `${other}/${A.pid}/x.jpg` });
  check(!r.ok, "a message can't point at a file from another chat", r.status);
  r = await send(A, conv, { kind: 'photo', path: `${conv}/${B.pid}/x.jpg` });
  check(!r.ok, "a message can't point at someone else's file", r.status);
  r = await send(A, conv, { kind: 'script', path: mine });
  check(!r.ok, 'only photos and videos', r.status);
  r = await send(A, conv, { kind: 'photo', path: mine, preview: 'x'.repeat(9000) });
  check(!r.ok, "an oversized preview is refused", r.status);

  const rows = await (await fetch(`${URL_}/rest/v1/messages?conversation_id=eq.${conv}&select=id,media,body:message_text`, { headers: B.h })).json();
  const msg = rows.find((m) => m.media);
  check(msg?.media?.path === mine && msg.body === '📷 Photo', 'B gets the photo and the text older apps show', JSON.stringify(rows).slice(0, 120));
  r = await fetch(`${URL_}/rest/v1/rpc/unsend_message`, { method: 'POST', headers: A.h, body: JSON.stringify({ message_id: msg?.id }) });
  const after = await (await fetch(`${URL_}/rest/v1/messages?id=eq.${msg?.id}&select=media`, { headers: B.h })).json();
  check(r.ok && after[0] && after[0].media === null, 'unsending removes the photo from the message', `${r.status} ${JSON.stringify(after)}`);
} finally {
  for (const who of [A, B, C].filter(Boolean)) {
    const convs = await (await fetch(`${URL_}/rest/v1/conversation_parties?select=conversation_id&person_id=eq.${who.pid}`, { headers: svc })).json();
    for (const x of convs) {
      // The files go with the chat (the nightly cleanup would too, a day later).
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
console.log(`\n${results.length - failed} of ${results.length} chat media checks pass${failed ? `, ${failed} FAILED` : ''}`);
process.exit(process.exitCode || failed ? 1 : 0);
