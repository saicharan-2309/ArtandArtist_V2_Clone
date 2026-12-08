// Permanently deletes production accounts' data the way the app's own
// "Delete account" does (a deletion request, then purge_account), e.g. test
// accounts after a check. Asks for --yes; prints what it would delete
// otherwise. Run from the repo root:
//   node qa/web/tools/purge.mjs user_abc [user_def …] [--yes]
import fs from 'node:fs';

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const svc = { apikey: env.SUPABASE_SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' };
const rest = (p, init = {}) => fetch(`${app.SUPABASE_URL}/rest/v1/${p}`, { ...init, headers: { ...svc, ...init.headers } });

const yes = process.argv.includes('--yes');
const ids = process.argv.slice(2).filter((a) => /^user_[A-Za-z0-9]+$/.test(a));
for (const id of ids) {
  const [profile] = await (await rest(`profiles?select=id,created_at&id=eq.${id}`)).json();
  if (!profile) { console.log(id, 'no such account'); continue; }
  const people = await (await rest(`people?select=id,name,onboarded_at&account_id=eq.${id}`)).json();
  console.log(id, 'made', profile.created_at.slice(0, 16), '|', people.map((p) => `${p.name}${p.onboarded_at ? '' : ' (unfinished)'}`).join(', ') || 'no profile');
  if (!yes) continue;
  const ask = await rest('data_requests', { method: 'POST', headers: { Prefer: 'return=minimal' },
    body: JSON.stringify({ profile_id: id, kind: 'delete', status: 'pending', scheduled_for: new Date(Date.now() - 10 * 60 * 1000).toISOString() /* due by the database's clock too */ }) });
  const purge = await rest('rpc/purge_account', { method: 'POST', body: JSON.stringify({ account: id }) });
  console.log('  request', ask.status, '| purged', purge.status, purge.ok ? '' : (await purge.text()).slice(0, 160));
}
if (!yes) console.log('(nothing deleted: add --yes)');
