// Discover's people lists on production (migration 20261213000000): someone
// who turned off "Show me in search" isn't listed, in Discover or "People
// near you", and the list is for signed-in people only. Two signed-up
// people nobody can find; the one being listed lives in a made-up city and
// is visible only for a moment. Everything is deleted at the end.
//   node qa/security/discover.mjs          (from the repo root)
import fs from 'node:fs';

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const URL_ = app.SUPABASE_URL;
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };
const legal = fs.readFileSync('mobile/lib/features/settings/legal_text.dart', 'utf8').match(/legalVersion = '([^']+)'/)[1];

async function person(first) {
  const u = await (await fetch('https://api.clerk.com/v1/users', { method: 'POST', headers: clerkH,
    body: JSON.stringify({ email_address: [`webtest-${first.toLowerCase()}${Date.now().toString(36)}@artonym.in`], first_name: first, last_name: 'Tester', skip_password_requirement: true }) })).json();
  const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: clerkH, body: JSON.stringify({ user_id: u.id }) })).json()).token;
  const j = await (await fetch('https://clerk.artonym.in/v1/client/sign_ins?_is_native=true', { method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...UA }, body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) })).json();
  const jwt = j.client.sessions[0].last_active_token.jwt;
  const h = { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${jwt}`, 'Content-Type': 'application/json' };
  const [me] = await (await fetch(`${URL_}/rest/v1/rpc/ensure_account`, { method: 'POST', headers: h, body: '{}' })).json();
  const pid = me.person_id;
  const ok = (r) => { if (!r.ok) throw new Error(`set-up failed: ${r.status} ${r.url}`); };
  ok(await fetch(`${URL_}/rest/v1/person_settings`, { method: 'POST', headers: { ...h, Prefer: 'resolution=merge-duplicates,return=minimal' },
    body: JSON.stringify({ person_id: pid, show_in_search: false, search_engines: false }) }));
  ok(await fetch(`${URL_}/rest/v1/consents`, { method: 'POST', headers: { ...h, Prefer: 'resolution=ignore-duplicates,return=minimal' },
    body: JSON.stringify([['terms', legal], ['privacy', legal], ['guidelines', legal], ['age', 'confirmed']].map(([document, version]) => ({ person_id: pid, document, version }))) }));
  ok(await fetch(`${URL_}/rest/v1/people?id=eq.${pid}`, { method: 'PATCH', headers: { ...h, Prefer: 'return=minimal' },
    body: JSON.stringify({ name: `${first} Tester`, onboarded_at: new Date().toISOString() }) }));
  return { uid: u.id, pid, h, jwt, name: `${first} Tester` };
}

const results = [];
const check = (ok, what, detail = '') => { results.push(!!ok); console.log(`${ok ? 'ok    ' : 'FAILED'} ${what}${!ok && detail ? `  (${detail})` : ''}`); };
const list = async (who, params) => {
  const r = await fetch(`${URL_}/rest/v1/rpc/discover_people`, { method: 'POST', headers: who.h, body: JSON.stringify(params) });
  return r.ok ? r.json() : { status: r.status };
};
const setting = (who, values) => fetch(`${URL_}/rest/v1/person_settings`, { method: 'POST',
  headers: { ...who.h, Prefer: 'resolution=merge-duplicates,return=minimal' }, body: JSON.stringify({ person_id: who.pid, ...values }) });
const city = `QA Testcity ${Date.now().toString(36)}`;
let A, H;
try {
  A = await person('Ana');
  H = await person('Hari');
  await fetch(`${URL_}/rest/v1/people?id=eq.${H.pid}`, { method: 'PATCH', headers: { ...H.h, Prefer: 'return=minimal' }, body: JSON.stringify({ city }) });

  let rows = await list(A, { max_results: 50 });
  check(Array.isArray(rows) && rows.length > 0, 'the list gives real people', JSON.stringify(rows).slice(0, 120));
  check(Array.isArray(rows) && !rows.some((p) => p.id === H.pid), 'someone hidden from search is not listed');
  check(Array.isArray(rows) && !rows.some((p) => p.id === A.pid), 'the viewer is not listed');
  check(Array.isArray(rows) && rows.every((p) => !('details' in p) && !('detail_visibility' in p)), 'private profile details are not given');
  check(Array.isArray(rows) && rows.every((p) => 'experience' in p && 'open_to_travel' in p), 'experience and travel are given for the filters');
  rows = await list(A, { near: city });
  check(Array.isArray(rows) && rows.length === 0, 'someone hidden from search is not "near you"', JSON.stringify(rows));

  await setting(H, { show_in_search: true });
  rows = await list(A, { near: city });
  check(Array.isArray(rows) && rows.length === 1 && rows[0].id === H.pid, 'once shown in search, they are "near you"', JSON.stringify(rows));
  await fetch(`${URL_}/rest/v1/follows`, { method: 'POST', headers: { ...A.h, Prefer: 'return=minimal' }, body: JSON.stringify({ follower_id: A.pid, person_id: H.pid }) });
  rows = await list(A, { near: city });
  check(Array.isArray(rows) && rows.length === 0, 'someone the viewer follows is not "near you"', JSON.stringify(rows));
  await setting(H, { show_in_search: false });

  const one = await list(A, { max_results: 1, skip: 0 });
  const two = await list(A, { max_results: 1, skip: 1 });
  check(one.length === 1 && two.length === 1 && one[0].id !== two[0].id, 'pages move on');
  const big = await list(A, { max_results: 500 });
  check(Array.isArray(big) && big.length <= 50, 'at most 50 at a time');
  const anon = await fetch(`${URL_}/rest/v1/rpc/discover_people`, { method: 'POST',
    headers: { apikey: app.SUPABASE_PUBLISHABLE_KEY, 'Content-Type': 'application/json' }, body: '{}' });
  check(!anon.ok, 'signed-out visitors can\'t list people', anon.status);
} finally {
  for (const who of [A, H].filter(Boolean)) {
    await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
      body: JSON.stringify({ profile_id: who.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() }) });
    const p = await fetch(`${URL_}/rest/v1/rpc/purge_account`, { method: 'POST', headers: svc, body: JSON.stringify({ account: who.uid }) });
    const k = await fetch(`https://api.clerk.com/v1/users/${who.uid}`, { method: 'DELETE', headers: clerkH });
    console.log(`cleaned ${who.uid}: data ${p.status}, sign-in ${k.status}`);
    if (p.status !== 204 || k.status !== 200) process.exitCode = 1;
  }
}
const failed = results.filter((x) => !x).length;
console.log(`\n${results.length - failed} of ${results.length} discover list checks pass${failed ? `, ${failed} FAILED` : ''}`);
process.exit(process.exitCode || failed ? 1 : 0);
