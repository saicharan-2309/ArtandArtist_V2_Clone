// Typing and online status on production's Realtime, with three throwaway
// accounts that never finish signing up (invisible to members): A and B share
// a chat, C doesn't. A and B see each other type and come online; C can
// listen to neither; with "Show when I'm online" off, B can't appear online.
// All three are deleted at the end.
//   node qa/security/realtime.mjs          (from the repo root)
import fs from 'node:fs';
import { createClient } from '@supabase/supabase-js';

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
  const client = createClient(URL_, app.SUPABASE_PUBLISHABLE_KEY, { accessToken: async () => jwt });
  await client.realtime.setAuth(jwt);
  return { uid: u.id, pid: me.person_id, h, client };
}

/// Joins a private channel; resolves 'SUBSCRIBED' or the refusal.
function join(who, topic, setup = () => {}) {
  const ch = who.client.channel(topic, { config: {
    private: true,
    broadcast: { self: false },
    // Online channels carry presence (it must be on when joining).
    ...(topic.startsWith('online:') ? { presence: { key: who.pid, enabled: true } } : {}),
  } });
  setup(ch);
  return new Promise((resolve) => {
    const t = setTimeout(() => resolve({ ch, status: 'TIMED_OUT' }), 12000);
    ch.subscribe((status, err) => {
      if (status === 'SUBSCRIBED' || status === 'CHANNEL_ERROR') { clearTimeout(t); resolve({ ch, status, err }); }
    });
  });
}

const results = [];
const check = (ok, what, detail = '') => { results.push(ok); console.log(`${ok ? 'ok    ' : 'FAILED'} ${what}${!ok && detail ? `  (${detail})` : ''}`); };

let A, B, C;
try {
  [A, B, C] = [await account('ra'), await account('rb'), await account('rc')];
  const conv = await (await fetch(`${URL_}/rest/v1/rpc/start_conversation`, { method: 'POST', headers: A.h,
    body: JSON.stringify({ with_person: B.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null }) })).json();

  // Typing.
  let heard = null;
  const a = await join(A, `chat:${conv}`);
  const b = await join(B, `chat:${conv}`, (ch) => ch.on('broadcast', { event: 'typing' }, (m) => { heard = m.payload; }));
  check(a.status === 'SUBSCRIBED' && b.status === 'SUBSCRIBED', 'both people in a chat join its typing channel', `${a.status}/${b.status}`);
  await a.ch.send({ type: 'broadcast', event: 'typing', payload: { from: A.pid } });
  await wait(2500);
  check(heard?.from === A.pid, 'B sees A typing');
  const c = await join(C, `chat:${conv}`);
  check(c.status !== 'SUBSCRIBED', "an outsider can't join someone else's chat channel", c.status);

  // Online.
  let seen = false;
  const watch = await join(A, `online:${B.pid}`, (ch) => ch.on('presence', { event: 'sync' }, () => {
    seen = Object.values(ch.presenceState()).flat().some((p) => p.person === B.pid);
  }));
  check(watch.status === 'SUBSCRIBED', "A may watch B's online status (they share a chat)", watch.status);
  const mine = await join(B, `online:${B.pid}`);
  const tr = await mine.ch.track({ person: B.pid });
  await wait(3000);
  check(seen, 'A sees B come online', `join ${mine.status}, track ${tr}, A sees ${JSON.stringify(watch.ch.presenceState())}`);
  const spy = await join(C, `online:${B.pid}`);
  check(spy.status !== 'SUBSCRIBED', "an outsider can't watch B's online status", spy.status);
  const fake = await join(A, `online:${B.pid}`);
  const r = await fake.ch.track({ person: B.pid });
  check(r !== 'ok', "A can't mark B as online", r);

  // "Show when I'm online" off.
  await mine.ch.untrack();
  await fetch(`${URL_}/rest/v1/person_settings?person_id=eq.${B.pid}`, { method: 'PATCH', headers: { ...B.h, Prefer: 'return=minimal' }, body: JSON.stringify({ show_online: false }) });
  seen = false;
  await mine.ch.unsubscribe();
  const again = await join(B, `online:${B.pid}`);
  const tracked = await again.ch.track({ person: B.pid });
  await wait(3000);
  check(tracked !== 'ok' || !seen, "with 'Show when I'm online' off, B doesn't appear online", String(tracked));
  const peek = await join(B, `online:${A.pid}`);
  check(peek.status !== 'SUBSCRIBED', "with it off, B can't see whether A is online either", peek.status);
} finally {
  for (const who of [A, B, C].filter(Boolean)) {
    await who.client.removeAllChannels();
    const convs = await (await fetch(`${URL_}/rest/v1/conversation_parties?select=conversation_id&person_id=eq.${who.pid}`, { headers: svc })).json();
    for (const x of convs) await fetch(`${URL_}/rest/v1/conversations?id=eq.${x.conversation_id}`, { method: 'DELETE', headers: svc });
    await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
      body: JSON.stringify({ profile_id: who.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() }) });
    const p = await fetch(`${URL_}/rest/v1/rpc/purge_account`, { method: 'POST', headers: svc, body: JSON.stringify({ account: who.uid }) });
    const k = await fetch(`https://api.clerk.com/v1/users/${who.uid}`, { method: 'DELETE', headers: clerkH });
    console.log(`cleaned ${who.uid}: data ${p.status}, sign-in ${k.status}`);
    if (p.status !== 204 || k.status !== 200) process.exitCode = 1;
  }
}
const failed = results.filter((x) => !x).length;
console.log(`\n${results.length - failed} of ${results.length} realtime checks pass${failed ? `, ${failed} FAILED` : ''}`);
process.exit(process.exitCode || failed ? 1 : 0);
