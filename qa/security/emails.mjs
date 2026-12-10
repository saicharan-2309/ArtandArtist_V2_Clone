// Emails on production (the emails migration and supabase/functions/email),
// with throwaway accounts that are deleted at the end. Nothing is delivered:
// two accounts get addresses under .invalid, the third keeps its test address,
// which the rules never email. Checks what gets queued and when, that members
// can't reach the outbox or the email functions, and the unsubscribe links.
//   node qa/security/emails.mjs          (from the repo root)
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


import { execSync } from 'node:child_process';
const results = [];
const check = (ok, what, detail = '') => { results.push(ok); console.log(`${ok ? 'ok    ' : 'FAILED'} ${what}${!ok && detail ? `  (${detail})` : ''}`); };
const sql = (q) => JSON.parse(execSync(`npx.cmd supabase db query --linked --yes -o json "${q.replace(/"/g, '\\"')}"`, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })).rows;
const rpc = (who, name, body = {}) => fetch(`${URL_}/rest/v1/rpc/${name}`, { method: 'POST', headers: who.h, body: JSON.stringify(body) });
const outbox = (who, kind) => sql(`select status, send_after > now() as later, data from private.email_outbox where person_id = '${who.pid}'${kind ? ` and kind = '${kind}'` : ''} order by id`);
const F = `${URL_}/functions/v1/email`;

let A, B, T;
try {
  [A, B, T] = [await account('ea'), await account('eb'), await account('et')];
  // A and B get addresses that are never delivered (.invalid), so the rules
  // apply to them; T keeps its test address, which must never be emailed.
  for (const [who, tag] of [[A, 'a'], [B, 'b']]) {
    sql(`update public.people_private set email = 'qa-mail-${tag}-${Date.now()}@example.invalid' where person_id = '${who.pid}'`);
  }

  for (const who of [A, B, T]) sql(`update public.people set name = 'Mail Tester', onboarded_at = now() where id = '${who.pid}'`);
  check(outbox(A, 'welcome').length === 1, 'finishing sign-up queues a welcome email');
  check(outbox(T, 'welcome').length === 0, 'test addresses are never emailed');

  // Members can't touch the outbox or the email functions.
  let r = await fetch(`${URL_}/rest/v1/email_outbox?select=*`, { headers: A.h });
  check(!r.ok || (await r.json()).length === 0, "a member can't read the outbox", r.status);
  for (const name of ['emails_due', 'email_done', 'email_unsubscribe', 'queue_message_emails']) {
    r = await rpc(A, name, name === 'email_done' ? { email_id: 1, ok: true } : name === 'email_unsubscribe' ? { person: B.pid, which: 'all' } : {});
    check(!r.ok, `a member can't call ${name}`, r.status);
  }
  r = await fetch(F, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
  check(r.status === 403, "the email function refuses callers without its secret", r.status);

  // Activity: B is invited to A's house; the email waits 15 minutes.
  const houseId = await (await rpc(A, 'create_house', { house_name: 'Mail Test House (deleted)', house_city: 'Chennai', house_about: '', house_makes: [], house_website: null, my_title: null })).json();
  r = await rpc(A, 'add_house_member', { house: houseId, person: B.pid, member_title: 'Editor', can_issue: false });
  const act = outbox(B, 'activity');
  check(act.length === 1 && act[0].later, 'an invitation queues an activity email for 15 minutes later', `${r.status} ${JSON.stringify(act)}`);

  // Unread messages: one email, not repeated within 12 hours.
  const conv = await (await rpc(A, 'start_conversation', { with_person: B.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null })).json();
  r = await fetch(`${URL_}/rest/v1/messages`, { method: 'POST', headers: { ...A.h, Prefer: 'return=minimal' },
    body: JSON.stringify({ id: crypto.randomUUID().replaceAll('-', ''), conversation_id: conv, sender_id: A.pid, body: 'hello' }) });
  sql(`update public.messages set created_at = now() - interval '40 minutes' where conversation_id = '${conv}'`);
  sql(`select private.queue_message_emails()`);
  sql(`select private.queue_message_emails()`);
  const msg = outbox(B, 'messages');
  check(msg.length === 1 && msg[0].data.messages === 1 && msg[0].data.senders[0] === 'Mail Tester', 'unread messages queue one email (sender named, no text)', JSON.stringify(msg));
  check(outbox(A, 'messages').length === 0, "the sender isn't emailed about their own message");
  check(!JSON.stringify(msg).includes('hello'), 'the message text is not in the email');

  // Switched off: no email.
  sql(`delete from private.email_outbox where person_id = '${B.pid}' and kind = 'messages'`);
  r = await fetch(`${URL_}/rest/v1/person_settings`, { method: 'POST', headers: { ...B.h, Prefer: 'resolution=merge-duplicates,return=minimal' },
    body: JSON.stringify({ person_id: B.pid, email_messages: false }) });
  sql(`select private.queue_message_emails()`);
  check(r.ok && outbox(B, 'messages').length === 0, "with 'unread messages' emails off, none is queued", r.status);

  // Unsubscribe links: a real one works, a changed one doesn't.
  const pv = await (await fetch(F, { method: 'POST', headers: { 'x-cron-secret': env.EMAIL_SECRET, 'Content-Type': 'application/json' }, body: JSON.stringify({ preview: true, person: A.pid }) })).json();
  const link = pv.find((e) => e.kind === 'activity').text.match(/https:\S+k=activity\S+/)[0];
  r = await fetch(link.replace(/t=[^&]+/, 't=forged'));
  check(r.status === 400, 'a forged unsubscribe link is refused', r.status);
  r = await fetch(link);
  const off = sql(`select email_activity from public.person_settings where person_id = '${A.pid}'`)[0];
  check(r.ok && off?.email_activity === false, 'the unsubscribe link turns activity emails off', `${r.status} ${JSON.stringify(off)}`);
  r = await fetch(link, { method: 'POST', body: 'List-Unsubscribe=One-Click' });
  check(r.ok, "mail apps' one-click unsubscribe works", r.status);

  // Deletion: the email is queued with the date.
  await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
    body: JSON.stringify({ profile_id: A.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() + 30 * 864e5).toISOString() }) });
  const del = outbox(A, 'deletion');
  check(del.length === 1 && del[0].data.on, 'asking to delete the account queues the deletion email with its date', JSON.stringify(del));
} finally {
  for (const who of [A, B, T].filter(Boolean)) {
    const convs = await (await fetch(`${URL_}/rest/v1/conversation_parties?select=conversation_id&person_id=eq.${who.pid}`, { headers: svc })).json();
    for (const x of convs) await fetch(`${URL_}/rest/v1/conversations?id=eq.${x.conversation_id}`, { method: 'DELETE', headers: svc });
    await fetch(`${URL_}/rest/v1/houses?name=eq.${encodeURIComponent('Mail Test House (deleted)')}`, { method: 'DELETE', headers: svc });
    await fetch(`${URL_}/rest/v1/data_requests`, { method: 'POST', headers: { ...svc, Prefer: 'return=minimal' },
      body: JSON.stringify({ profile_id: who.uid, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() }) });
    const p = await fetch(`${URL_}/rest/v1/rpc/purge_account`, { method: 'POST', headers: svc, body: JSON.stringify({ account: who.uid }) });
    const k = await fetch(`https://api.clerk.com/v1/users/${who.uid}`, { method: 'DELETE', headers: clerkH });
    console.log(`cleaned ${who.uid}: data ${p.status}, sign-in ${k.status}`);
    if (p.status !== 204 || k.status !== 200) process.exitCode = 1;
  }
  const left = sql(`select count(*) as n from private.email_outbox o where not exists (select 1 from public.people p where p.id = o.person_id)`)[0].n;
  console.log(`outbox rows left for deleted people: ${left}`);
}
const failed = results.filter((x) => !x).length;
console.log(`\n${results.length - failed} of ${results.length} email checks pass${failed ? `, ${failed} FAILED` : ''}`);
process.exit(process.exitCode || failed ? 1 : 0);
