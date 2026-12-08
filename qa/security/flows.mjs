// The other half of attack.mjs: the normal things members do that the
// database rules touch must still work. Two throwaway accounts that never
// finish setting up (invisible to members), deleted at the end.
//   node qa/security/flows.mjs          (from the repo root)
import fs from 'node:fs';

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const URL_ = app.SUPABASE_URL;
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };
const newId = () => crypto.randomUUID().replace(/-/g, '');

async function account(tag) {
  const u = await (await fetch('https://api.clerk.com/v1/users', { method: 'POST', headers: clerkH,
    body: JSON.stringify({ email_address: [`webtest-${tag}${Date.now().toString(36)}@artonym.in`], skip_password_requirement: true }) })).json();
  const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: clerkH, body: JSON.stringify({ user_id: u.id }) })).json()).token;
  const j = await (await fetch('https://clerk.artonym.in/v1/client/sign_ins?_is_native=true', { method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...UA }, body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) })).json();
  const h = { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${j.client.sessions[0].last_active_token.jwt}`, 'Content-Type': 'application/json' };
  const [me] = await (await fetch(`${URL_}/rest/v1/rpc/ensure_account`, { method: 'POST', headers: h, body: '{}' })).json();
  return { uid: u.id, pid: me.person_id, h };
}
const call = async (who, method, path, body) => {
  const r = await fetch(`${URL_}${path}`, { method, headers: { ...who.h, Prefer: 'return=minimal' }, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await r.text();
  let data; try { data = JSON.parse(text); } catch { data = text; }
  return { status: r.status, ok: r.status < 300, data };
};
const admin = async (path) => (await fetch(`${URL_}/rest/v1/${path}`, { headers: svc })).json();

const results = [];
const works = (ok, what, detail = '') => {
  results.push(ok);
  console.log(`${ok ? 'works ' : 'BROKEN'} ${what}${detail && !ok ? `  (${detail})` : ''}`);
};

let A, B;
try {
  A = await account('fa');
  B = await account('fb');

  const house = await call(A, 'POST', '/rest/v1/rpc/create_house', { house_name: 'Flow test house (deleted)', house_city: 'Chennai', house_about: '', house_makes: [], house_website: null, my_title: null });
  const hid = house.data;
  works(house.ok && typeof hid === 'string', 'create a production house', JSON.stringify(house.data).slice(0, 120));
  const edit = await call(A, 'PATCH', `/rest/v1/houses?id=eq.${hid}`, { about: 'Edited' });
  works(edit.ok && (await admin(`houses?select=about&id=eq.${hid}`))[0]?.about === 'Edited', 'edit the house');

  // Team invitations: B is invited, isn't on the team until B accepts.
  const inv = await call(A, 'POST', '/rest/v1/rpc/add_house_member', { house: hid, person: B.pid, member_title: 'Line Producer', can_issue: false });
  const onTeamEarly = (await admin(`house_members?select=person_id&house_id=eq.${hid}&person_id=eq.${B.pid}`)).length;
  works(inv.ok && onTeamEarly === 0, 'invite someone to the team (not on it yet)', `${inv.status} early=${onTeamEarly}`);
  const pending = await call(A, 'POST', '/rest/v1/rpc/house_team_invites', { house: hid });
  works(pending.ok && pending.data.some((r) => r.person_id === B.pid), 'owner sees the invitation as pending');
  const mineInv = await (await fetch(`${URL_}/rest/v1/house_invites?select=id,status&person_id=eq.${B.pid}`, { headers: B.h })).json();
  const note = await (await fetch(`${URL_}/rest/v1/notifications?select=target_type,target_id&person_id=eq.${B.pid}`, { headers: B.h })).json();
  works(mineInv.length === 1 && note.some((n) => n.target_type === 'house_invite' && n.target_id === mineInv[0].id), 'the person gets the invitation');
  const acc = await call(B, 'POST', '/rest/v1/rpc/accept_house_invite', { invite: mineInv[0]?.id });
  const onTeam = (await admin(`house_members?select=title&house_id=eq.${hid}&person_id=eq.${B.pid}`))[0];
  works(acc.ok && onTeam?.title === 'Line Producer', 'accept and join the team', `${acc.status} ${JSON.stringify(acc.data).slice(0, 100)}`);
  const rem = await call(A, 'POST', '/rest/v1/rpc/remove_house_member', { house: hid, person: B.pid });
  works(rem.ok && (await admin(`house_members?select=person_id&house_id=eq.${hid}&person_id=eq.${B.pid}`)).length === 0, 'owner removes a team member');
  await call(A, 'POST', '/rest/v1/rpc/add_house_member', { house: hid, person: B.pid, member_title: 'Editor', can_issue: false });
  const second = await (await fetch(`${URL_}/rest/v1/house_invites?select=id&person_id=eq.${B.pid}&status=eq.pending`, { headers: B.h })).json();
  const dec = await call(B, 'POST', '/rest/v1/rpc/decline_house_invite', { invite: second[0]?.id });
  works(dec.ok && (await admin(`house_members?select=person_id&house_id=eq.${hid}&person_id=eq.${B.pid}`)).length === 0, 'decline an invitation');
  await call(A, 'POST', '/rest/v1/rpc/add_house_member', { house: hid, person: B.pid, member_title: 'Editor', can_issue: false });
  await call(A, 'POST', '/rest/v1/rpc/remove_house_member', { house: hid, person: B.pid });
  const third = await admin(`house_invites?select=status&house_id=eq.${hid}&person_id=eq.${B.pid}&order=created_at.desc&limit=1`);
  works(third[0]?.status === 'withdrawn', 'owner withdraws an invitation');

  // A house project, the way the app makes one (sync.dart createProject).
  const pid = newId();
  const p1 = await call(A, 'POST', '/rest/v1/projects', { id: pid, title: 'Flow test project (deleted)', owner_id: A.pid, shared: false });
  const p2 = await call(A, 'POST', '/rest/v1/project_houses', { project_id: pid, house_id: hid, is_lead: true });
  const p3 = await call(A, 'PATCH', `/rest/v1/projects?id=eq.${pid}`, { owner_id: null });
  const owner = (await admin(`projects?select=owner_id&id=eq.${pid}`))[0];
  works(p1.ok && p2.ok && p3.ok && owner && owner.owner_id === null, 'make a house project (it moves to the house)', `${p1.status}/${p2.status}/${p3.status} owner=${owner?.owner_id}`);
  const p4 = await call(A, 'PATCH', `/rest/v1/projects?id=eq.${pid}`, { logline: 'Edited', stage: 'Pre-production' });
  works(p4.ok && (await admin(`projects?select=logline&id=eq.${pid}`))[0]?.logline === 'Edited', 'edit the project as a house member');

  // A personal project stays with its owner.
  const own = newId();
  await call(A, 'POST', '/rest/v1/projects', { id: own, title: 'Flow test personal (deleted)', owner_id: A.pid });
  await call(A, 'PATCH', `/rest/v1/projects?id=eq.${own}`, { owner_id: null });
  works((await admin(`projects?select=owner_id&id=eq.${own}`))[0]?.owner_id === A.pid, "a personal project can't be orphaned by mistake");

  // Messages.
  const conv = await call(A, 'POST', '/rest/v1/rpc/start_conversation', { with_person: B.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null });
  works(conv.ok && typeof conv.data === 'string', 'start a chat', JSON.stringify(conv.data).slice(0, 120));
  const msg = await call(A, 'POST', '/rest/v1/messages', { id: newId(), conversation_id: conv.data, sender_id: A.pid, body: 'flow test' });
  works(msg.ok, 'send a message', JSON.stringify(msg.data).slice(0, 160));
  const read = await call(B, 'PATCH', `/rest/v1/conversation_parties?conversation_id=eq.${conv.data}&person_id=eq.${B.pid}`, { last_read_at: new Date().toISOString() });
  works(read.ok, 'mark a chat read', String(read.status));

  // Notifications and search.
  const n = await call(B, 'PATCH', `/rest/v1/notifications?person_id=eq.${B.pid}&read_at=is.null`, { read_at: new Date().toISOString() });
  works(n.ok, 'mark notifications read', String(n.status));
  const s = await call(A, 'POST', '/rest/v1/rpc/search_people', { q: 'a', max_results: 5, skip: 0 });
  works(s.ok && Array.isArray(s.data), 'search people', String(s.status));
  const sr = await call(A, 'POST', '/rest/v1/rpc/search_roles', { q: 'a', max_results: 5, skip: 0 });
  works(sr.ok && Array.isArray(sr.data), 'search roles', String(sr.status));
} finally {
  for (const who of [A, B].filter(Boolean)) {
    await fetch(`${URL_}/rest/v1/projects?owner_id=eq.${who.pid}`, { method: 'DELETE', headers: svc });
    const hs = await admin(`houses?select=id&created_by=eq.${who.pid}`);
    for (const h of hs) {
      await fetch(`${URL_}/rest/v1/projects?id=in.(${(await admin(`project_houses?select=project_id&house_id=eq.${h.id}`)).map((r) => r.project_id).join(',') || 'none'})`, { method: 'DELETE', headers: svc });
      await fetch(`${URL_}/rest/v1/houses?id=eq.${h.id}`, { method: 'DELETE', headers: svc });
    }
    const convs = await admin(`conversation_parties?select=conversation_id&person_id=eq.${who.pid}`);
    for (const c of convs) await fetch(`${URL_}/rest/v1/conversations?id=eq.${c.conversation_id}`, { method: 'DELETE', headers: svc });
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
const broken = results.filter((r) => !r).length;
console.log(`\n${results.length - broken} of ${results.length} normal actions work${broken ? `, ${broken} BROKEN` : ''}`);
process.exit(process.exitCode || broken ? 1 : 0);
