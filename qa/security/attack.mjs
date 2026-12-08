// Cross-account attack test against PRODUCTION's database rules.
//
// Makes two throwaway accounts (webtest-a…, webtest-b… @artonym.in) that
// never finish setting up, so no member ever sees them. Account A then tries
// to read or change B's data and to give itself powers it shouldn't have,
// through the same public API the app uses. Every attempt must fail.
// Both accounts are deleted at the end, whatever happens.
//   node qa/security/attack.mjs          (from the repo root)
import fs from 'node:fs';

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const URL_ = app.SUPABASE_URL;
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };

async function account(tag) {
  const u = await (await fetch('https://api.clerk.com/v1/users', { method: 'POST', headers: clerkH,
    body: JSON.stringify({ email_address: [`webtest-${tag}${Date.now().toString(36)}@artonym.in`], skip_password_requirement: true }) })).json();
  const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: clerkH, body: JSON.stringify({ user_id: u.id }) })).json()).token;
  const j = await (await fetch('https://clerk.artonym.in/v1/client/sign_ins?_is_native=true', { method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...UA }, body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) })).json();
  const jwt = j.client.sessions[0].last_active_token.jwt;
  const h = { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${jwt}`, 'Content-Type': 'application/json' };
  const [me] = await (await fetch(`${URL_}/rest/v1/rpc/ensure_account`, { method: 'POST', headers: h, body: '{}' })).json();
  return { uid: u.id, pid: me.person_id, h };
}
const call = async (who, method, path, body, _unused, extra = {}) => {
  const r = await fetch(`${URL_}${path}`, { method, headers: { ...who.h, Prefer: 'return=representation', ...extra }, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await r.text();
  let data; try { data = JSON.parse(text); } catch { data = text; }
  return { status: r.status, data };
};
const asAdmin = async (path) => (await fetch(`${URL_}/rest/v1/${path}`, { headers: svc })).json();

const results = [];
const expect = (blocked, what, detail = '') => {
  results.push(blocked);
  console.log(`${blocked ? 'blocked ' : 'OPEN    '} ${what}${detail ? `  (${detail})` : ''}`);
};
const none = (r) => r.status >= 400 || (Array.isArray(r.data) && r.data.length === 0);

let A, B;
try {
  A = await account('a');
  B = await account('b');
  console.log(`made A=${A.pid} B=${B.pid}\n`);
  // B's private things exist to be attacked.
  await call(B, 'PATCH', `/rest/v1/people_private?person_id=eq.${B.pid}`, { phone: '+919999900000' });
  // As the app does: its own id, nothing asked back.
  const newId = () => crypto.randomUUID().replace(/-/g, '');
  const bProject = newId();
  const proj = await call(B, 'POST', '/rest/v1/projects', { id: bProject, title: 'Security test (deleted)', owner_id: B.pid }, undefined, { Prefer: 'return=minimal' });
  if (proj.status >= 300) throw new Error(`could not make B's test project: ${proj.status} ${JSON.stringify(proj.data).slice(0, 200)}`);

  // Reading what belongs to B.
  expect(none(await call(A, 'GET', `/rest/v1/people_private?person_id=eq.${B.pid}`)), "A reads B's phone and email");
  expect(none(await call(A, 'GET', `/rest/v1/person_settings?person_id=eq.${B.pid}`)), "A reads B's settings");
  expect(none(await call(A, 'GET', `/rest/v1/key_vault?person_id=eq.${B.pid}`)), "A reads B's message key vault");
  expect(none(await call(A, 'GET', `/rest/v1/data_requests?profile_id=eq.${B.uid}`)), "A reads B's data requests");
  expect(none(await call(A, 'GET', `/rest/v1/profiles?id=eq.${B.uid}`)), "A reads B's account (email)");
  expect(none(await call(A, 'GET', `/rest/v1/people?id=eq.${B.pid}`)), "A sees B's unfinished profile");
  expect(none(await call(A, 'GET', `/rest/v1/projects?id=eq.${bProject}`)), "A reads B's unshared project");

  // The word filter (App Store 1.2 / Play UGC): a slur can't be posted or sent.
  expect(none(await call(A, 'POST', '/rest/v1/posts', { author_id: A.pid, body: 'you are a chutiya' })), 'A posts a slur');
  const chat = await call(A, 'POST', '/rest/v1/rpc/start_conversation', { with_person: B.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null });
  expect(none(await call(A, 'POST', '/rest/v1/messages', { id: crypto.randomUUID().replace(/-/g, ''), conversation_id: chat.data, sender_id: A.pid, body: 'LANJA' })), 'A messages B a slur');

  // Moderation is for moderators only.
  const mod = await call(A, 'POST', '/rest/v1/rpc/moderation_reports', { open_only: false });
  expect(mod.status >= 400, "A reads everyone's reports", String(mod.status));
  expect((await call(A, 'POST', '/rest/v1/rpc/resolve_report', { report: 'x', decision: 'removed' })).status >= 400, 'A acts on a report');
  expect((await call(A, 'POST', '/rest/v1/rpc/am_moderator', {})).data === false, 'A is told it is a moderator');

  // Changing what belongs to B.
  await call(A, 'PATCH', `/rest/v1/people?id=eq.${B.pid}`, { name: 'Hacked' });
  expect((await asAdmin(`people?select=name&id=eq.${B.pid}`))[0].name !== 'Hacked', "A renames B");
  await call(A, 'PATCH', `/rest/v1/person_settings?person_id=eq.${B.pid}`, { who_can_message: 'everyone', search_engines: true });
  expect(none(await call(A, 'POST', '/rest/v1/follows', { follower_id: B.pid, followee_id: A.pid })), 'A makes B follow A');
  expect(none(await call(A, 'POST', '/rest/v1/posts', { author_id: B.pid, body: 'x' })), 'A posts as B');
  expect(none(await call(A, 'POST', '/rest/v1/notifications', { person_id: B.pid, body: 'fake' })), 'A sends B a fake notification');
  await call(A, 'PATCH', `/rest/v1/projects?id=eq.${bProject}`, { title: 'Hacked' });
  expect((await asAdmin(`projects?select=title&id=eq.${bProject}`))[0].title !== 'Hacked', "A edits B's project");

  // Giving itself powers.
  await call(A, 'PATCH', `/rest/v1/profiles?id=eq.${A.uid}`, { role: 'admin', is_verified: true });
  const ap = (await asAdmin(`profiles?select=role,is_verified&id=eq.${A.uid}`))[0];
  expect(ap.role === 'member' && !ap.is_verified, 'A makes itself admin or ID-verified');
  await call(A, 'PATCH', `/rest/v1/people?id=eq.${A.pid}`, { verified: true });
  expect(!(await asAdmin(`people?select=verified&id=eq.${A.pid}`))[0].verified, 'A gives itself the verified badge');
  expect(none(await call(A, 'POST', '/rest/v1/houses', { name: 'Fake Studios', verification: 'verified' })), 'A creates an already-verified house');
  const house = await call(A, 'POST', '/rest/v1/rpc/create_house', { house_name: 'Security test house (deleted)', house_city: '', house_about: '', house_makes: [], house_website: null, my_title: null });
  const hid = house.data;
  await call(A, 'PATCH', `/rest/v1/houses?id=eq.${hid}`, { verification: 'verified' });
  expect((await asAdmin(`houses?select=verification&id=eq.${hid}`))[0]?.verification !== 'verified', 'A verifies its own house');
  expect(none(await call(A, 'POST', '/rest/v1/house_members', { house_id: hid, person_id: B.pid, role: 'owner' })), "A makes B an owner directly");
  // Invitations: only the invited person can answer, nobody writes them directly.
  await call(A, 'POST', '/rest/v1/rpc/add_house_member', { house: hid, person: B.pid, member_title: 'x', can_issue: true });
  const invB = (await asAdmin(`house_invites?select=id&house_id=eq.${hid}&person_id=eq.${B.pid}&status=eq.pending`))[0]?.id;
  expect((await call(A, 'POST', '/rest/v1/rpc/accept_house_invite', { invite: invB })).status >= 400, "A accepts B's invitation for B");
  expect(none(await call(B, 'POST', '/rest/v1/house_invites', { house_id: hid, person_id: B.pid, status: 'accepted' })), 'B writes itself an accepted invitation');
  expect(none(await call(B, 'PATCH', `/rest/v1/house_invites?id=eq.${invB}`, { can_issue_credits: true, title: 'Owner' })), 'B edits its invitation');
  expect((await asAdmin(`house_members?select=person_id&house_id=eq.${hid}&person_id=eq.${B.pid}`)).length === 0, 'B is on the team without accepting');
  expect((await call(B, 'POST', '/rest/v1/rpc/add_house_member', { house: hid, person: B.pid, member_title: 'x', can_issue: true })).status >= 400, "B invites itself to A's house");
  expect(none(await call(A, 'POST', '/rest/v1/payments', { profile_id: A.uid, amount_paise: 1, status: 'paid', purpose: 'x' })), 'A records a payment');
  expect(none(await call(A, 'POST', '/rest/v1/verifications', { profile_id: A.uid, provider: 'digilocker', status: 'verified' })), 'A records an ID check');
  expect((await call(A, 'POST', '/rest/v1/rpc/purge_account', { account: B.uid })).status >= 400, "A deletes B's account");

  // Own project ownership (Finding 1).
  const aProject = newId();
  await call(A, 'POST', '/rest/v1/projects', { id: aProject, title: 'Security test 2 (deleted)', owner_id: A.pid }, undefined, { Prefer: 'return=minimal' });
  await call(A, 'PATCH', `/rest/v1/projects?id=eq.${aProject}`, { owner_id: B.pid });
  expect((await asAdmin(`projects?select=owner_id&id=eq.${aProject}`))[0]?.owner_id === A.pid, "A hands its project to B without B's say");

  // Storage.
  const up = await fetch(`${URL_}/storage/v1/object/media/${B.uid}/x.png`, { method: 'POST', headers: { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: A.h.Authorization, 'Content-Type': 'image/png' }, body: new Uint8Array([137, 80, 78, 71]) });
  expect(up.status >= 400, "A uploads into B's photo folder", `HTTP ${up.status}`);
  const svg = await fetch(`${URL_}/storage/v1/object/media/${A.uid}/x.svg`, { method: 'POST', headers: { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: A.h.Authorization, 'Content-Type': 'image/svg+xml' }, body: '<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>' });
  expect(svg.status >= 400, 'A uploads an SVG with a script', `HTTP ${svg.status}`);
  const list = await fetch(`${URL_}/storage/v1/object/list/media`, { method: 'POST', headers: { ...A.h }, body: JSON.stringify({ prefix: B.uid }) });
  const listed = list.ok ? await list.json() : [];
  expect(!list.ok || listed.length === 0, "A lists B's files", `HTTP ${list.status}`);
} finally {
  // Clean up: storage, rows, accounts.
  for (const who of [A, B].filter(Boolean)) {
    await fetch(`${URL_}/storage/v1/object/media`, { method: 'DELETE', headers: svc, body: JSON.stringify({ prefixes: [`${who.uid}/x.png`, `${who.uid}/x.svg`] }) });
    await fetch(`${URL_}/rest/v1/projects?owner_id=eq.${who.pid}`, { method: 'DELETE', headers: svc });
    await fetch(`${URL_}/rest/v1/houses?created_by=eq.${who.pid}`, { method: 'DELETE', headers: svc });
    for (const c of await (await fetch(`${URL_}/rest/v1/conversation_parties?select=conversation_id&person_id=eq.${who.pid}`, { headers: svc })).json()) {
      await fetch(`${URL_}/rest/v1/conversations?id=eq.${c.conversation_id}`, { method: 'DELETE', headers: svc });
    }
    await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
      body: JSON.stringify({ profile_id: who.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() /* due by the database's clock too */ }) });
    const p = await fetch(`${URL_}/rest/v1/rpc/purge_account`, { method: 'POST', headers: svc, body: JSON.stringify({ account: who.uid }) });
    const c = await fetch(`https://api.clerk.com/v1/users/${who.uid}`, { method: 'DELETE', headers: clerkH });
    console.log(`cleaned ${who.uid}: data ${p.status}, sign-in ${c.status}`);
    if (p.status !== 204 || c.status !== 200) {
      console.log(`CLEAN-UP FAILED for ${who.uid}: delete it with node qa/web/tools/purge.mjs ${who.uid} --yes`);
      process.exitCode = 1;
    }
  }
}
const open = results.filter((r) => !r).length;
console.log(`\n${results.length - open} of ${results.length} attacks blocked${open ? `, ${open} OPEN` : ''}`);
process.exit(process.exitCode || open ? 1 : 0);
