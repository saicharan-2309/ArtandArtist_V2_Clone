// Throwaway people for testing on the emulator, on production, hidden from
// search and search engines. A signs in on the phone (Clerk test mode: an
// address with +clerk_test takes the code 424242); B is driven from this PC.
//   node qa/phone/accounts.mjs create     -> qa/phone/out/accounts.json
//   node qa/phone/accounts.mjs delete     (always run afterwards)
import fs from 'node:fs';

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const URL_ = app.SUPABASE_URL;
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };
const legal = fs.readFileSync('mobile/lib/features/settings/legal_text.dart', 'utf8').match(/legalVersion = '([^']+)'/)[1];


/// A signed-up person nobody can find: hidden from search and search engines.
async function person(first, phone = false) {
  const u = await (await fetch('https://api.clerk.com/v1/users', { method: 'POST', headers: clerkH,
    body: JSON.stringify({ email_address: [`webtest-${first.toLowerCase()}${Date.now().toString(36)}${phone ? '+clerk_test' : ''}@artonym.in`], first_name: first, last_name: 'Tester', skip_password_requirement: true }) })).json();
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
  return { uid: u.id, pid, email: u.email_addresses[0].email_address, jwt: h.Authorization.slice(7) };
}


const file = 'qa/phone/out/accounts.json';
fs.mkdirSync('qa/phone/out', { recursive: true });
if (process.argv[2] === 'create') {
  const A = await person('Ada', true), B = await person('Bo');
  const h = { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${A.jwt}`, 'Content-Type': 'application/json' };
  const conv = await (await fetch(`${URL_}/rest/v1/rpc/start_conversation`, { method: 'POST', headers: h,
    body: JSON.stringify({ with_person: B.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null }) })).json();
  fs.writeFileSync(file, JSON.stringify({ A: { ...A, jwt: undefined }, B: { ...B, jwt: undefined }, conv }, null, 2));
  console.log(`A ${A.email}\nB ${B.pid}\nconversation ${conv}`);
} else if (process.argv[2] === 'delete') {
  const { A, B } = JSON.parse(fs.readFileSync(file, 'utf8'));
  for (const who of [A, B]) {
    const convs = await (await fetch(`${URL_}/rest/v1/conversation_parties?select=conversation_id&person_id=eq.${who.pid}`, { headers: svc })).json();
    for (const x of convs) {
      for (const side of [A, B]) {
        const list = await (await fetch(`${URL_}/storage/v1/object/list/chat`, { method: 'POST', headers: svc, body: JSON.stringify({ prefix: `${x.conversation_id}/${side.pid}`, limit: 100 }) })).json();
        const names = Array.isArray(list) ? list.map((f) => `${x.conversation_id}/${side.pid}/${f.name}`) : [];
        if (names.length) await fetch(`${URL_}/storage/v1/object/chat`, { method: 'DELETE', headers: svc, body: JSON.stringify({ prefixes: names }) });
      }
      await fetch(`${URL_}/rest/v1/conversations?id=eq.${x.conversation_id}`, { method: 'DELETE', headers: svc });
    }
    await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
      body: JSON.stringify({ profile_id: who.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() }) });
    const p = await fetch(`${URL_}/rest/v1/rpc/purge_account`, { method: 'POST', headers: svc, body: JSON.stringify({ account: who.uid }) });
    const k = await fetch(`https://api.clerk.com/v1/users/${who.uid}`, { method: 'DELETE', headers: clerkH });
    console.log(`cleaned ${who.uid}: data ${p.status}, sign-in ${k.status}`);
    if (p.status !== 204 || k.status !== 200) process.exitCode = 1;
  }
  fs.rmSync(file);
}
