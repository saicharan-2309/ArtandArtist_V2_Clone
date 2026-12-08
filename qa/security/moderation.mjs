// Moderation end to end on production, with throwaway accounts that never
// finish signing up (invisible to members): R reports M's profile twice;
// M, made a moderator for the test, sees both reports with names, warns
// once and dismisses once; R is thanked and M is warned. M is taken off
// the moderator list and both accounts are deleted at the end.
//   node qa/security/moderation.mjs          (from the repo root)
import fs from 'node:fs';
import { execSync } from 'node:child_process';

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const URL_ = app.SUPABASE_URL;
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };
// The query is one double-quoted argument (it holds only single quotes).
const sql = (q) => execSync(`npx.cmd supabase db query --remote --yes -o json "${q}"`, { encoding: 'utf8' });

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
const rpc = async (who, f, body) => {
  const r = await fetch(`${URL_}/rest/v1/rpc/${f}`, { method: 'POST', headers: who.h, body: JSON.stringify(body) });
  const t = await r.text();
  let data; try { data = JSON.parse(t); } catch { data = t; }
  return { ok: r.ok, status: r.status, data };
};
const results = [];
const works = (ok, what, detail = '') => { results.push(ok); console.log(`${ok ? 'works ' : 'BROKEN'} ${what}${!ok && detail ? `  (${detail})` : ''}`); };

let R, M;
try {
  R = await account('mr');
  M = await account('mm');
  sql(`insert into private.moderators (person_id) values ('${M.pid}')`);
  works((await rpc(M, 'am_moderator', {})).data === true, 'a moderator is recognised');

  for (const reason of ['Spam or scam', 'Something else']) {
    const r = await fetch(`${URL_}/rest/v1/reports`, { method: 'POST', headers: { ...R.h, Prefer: 'return=minimal' },
      body: JSON.stringify({ reporter_id: R.pid, subject: 'Test profile', target_type: 'person', target_id: M.pid, reason, details: 'moderation test', item_type: null, item_id: null }) });
    works(r.ok, `a member reports a profile (${reason})`, String(r.status));
  }
  const list = await rpc(M, 'moderation_reports', { open_only: true });
  const mine = Array.isArray(list.data) ? list.data.filter((x) => x.reporter_id === R.pid) : [];
  works(list.ok && mine.length === 2 && mine.every((x) => x.reporter_name && x.target_name), 'the moderator sees both reports, with names', JSON.stringify(list.data).slice(0, 160));

  const warn = await rpc(M, 'resolve_report', { report: mine[0]?.id, decision: 'warned', moderator_note: 'test' });
  const dismiss = await rpc(M, 'resolve_report', { report: mine[1]?.id, decision: 'dismissed' });
  works(warn.ok && dismiss.ok, 'the moderator warns once and dismisses once', `${warn.status} ${dismiss.status} ${JSON.stringify(warn.data).slice(0, 120)}`);
  const remove = await rpc(M, 'resolve_report', { report: mine[0]?.id, decision: 'removed' });
  works(!remove.ok, "'remove' is refused when there's nothing to remove");

  const open = await rpc(M, 'moderation_reports', { open_only: true });
  works(open.ok && !open.data.some((x) => x.reporter_id === R.pid), 'closed reports leave the open list');
  const notesR = await (await fetch(`${URL_}/rest/v1/notifications?select=body&person_id=eq.${R.pid}`, { headers: R.h })).json();
  const notesM = await (await fetch(`${URL_}/rest/v1/notifications?select=body&person_id=eq.${M.pid}`, { headers: M.h })).json();
  works(notesR.filter((n) => /thanks for your report/.test(n.body)).length === 2, 'the reporter is thanked for each report');
  works(notesM.some((n) => /was reported/.test(n.body)), 'the reported person is warned');
} finally {
  if (M) sql(`delete from private.moderators where person_id = '${M.pid}'`);
  for (const who of [R, M].filter(Boolean)) {
    await fetch(`${URL_}/rest/v1/reports?reporter_id=eq.${who.pid}`, { method: 'DELETE', headers: svc });
    await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
      body: JSON.stringify({ profile_id: who.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() }) });
    const p = await fetch(`${URL_}/rest/v1/rpc/purge_account`, { method: 'POST', headers: svc, body: JSON.stringify({ account: who.uid }) });
    const c = await fetch(`https://api.clerk.com/v1/users/${who.uid}`, { method: 'DELETE', headers: clerkH });
    console.log(`cleaned ${who.uid}: data ${p.status}, sign-in ${c.status}`);
    if (p.status !== 204 || c.status !== 200) process.exitCode = 1;
  }
}
const broken = results.filter((r) => !r).length;
console.log(`\n${results.length - broken} of ${results.length} moderation steps work${broken ? `, ${broken} BROKEN` : ''}`);
process.exit(process.exitCode || broken ? 1 : 0);
