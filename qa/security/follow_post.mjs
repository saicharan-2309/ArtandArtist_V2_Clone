// Build 40 on production: "started following you", "shared a new post"
// (and their switches), and documents in chats. Three signed-up people
// nobody can find (hidden from search); everything is deleted at the end.
//   node qa/security/follow_post.mjs          (from the repo root)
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
const post = (url, who, body, prefer = 'return=minimal') => fetch(`${URL_}/rest/v1/${url}`, { method: 'POST', headers: { ...who.h, Prefer: prefer }, body: JSON.stringify(body) });
const follow = (who, whom) => post('follows', who, { follower_id: who.pid, person_id: whom.pid });
const unfollow = (who, whom) => fetch(`${URL_}/rest/v1/follows?follower_id=eq.${who.pid}&person_id=eq.${whom.pid}`, { method: 'DELETE', headers: who.h });
const setting = (who, values) => post('person_settings', who, { person_id: who.pid, ...values }, 'resolution=merge-duplicates,return=minimal');
const notes = async (who) => (await fetch(`${URL_}/rest/v1/notifications?person_id=eq.${who.pid}&select=id,actor_person_id,actor_label,body,detail,target_type,target_id&order=created_at`, { headers: who.h })).json();
const write = async (who, body) => {
  const r = await post('posts', who, { author_id: who.pid, body }, 'return=representation');
  const rows = await r.json();
  return r.ok ? rows[0].id : `failed ${r.status} ${JSON.stringify(rows)}`;
};

let A, B, C;
try {
  [A, B, C] = [await person('Asha'), await person('Bala'), await person('Chitra')];

  // Follows ------------------------------------------------------------------
  let r = await follow(B, A);
  check(r.ok, 'Bala can follow Asha', r.status);
  let n = (await notes(A)).filter((x) => x.actor_person_id === B.pid);
  check(n.length === 1 && n[0].body === ' started following you.' && n[0].target_type === 'person' && n[0].target_id === B.pid,
    'Asha is told "Bala Tester started following you." (opens Bala)', JSON.stringify(n));
  check(n[0]?.actor_label === 'Bala Tester', 'the notification names Bala', n[0]?.actor_label);

  await follow(A, B);
  n = (await notes(B)).filter((x) => x.actor_person_id === A.pid);
  check(n.length === 1 && n[0].body.startsWith(' followed you back'), 'Bala is told Asha "followed you back"', JSON.stringify(n));

  await unfollow(B, A);
  await follow(B, A);
  n = (await notes(A)).filter((x) => x.actor_person_id === B.pid);
  check(n.length === 1, 'unfollowing and following again says it only once a week', n.length);

  await setting(C, { notify_follows: false });
  await follow(A, C);
  n = (await notes(C)).filter((x) => x.actor_person_id === A.pid);
  check(n.length === 0, 'with "New followers" off, Chitra is not told', n.length);

  r = await post('blocks', A, { blocker_id: A.pid, blocked_id: C.pid });
  check(r.ok, 'Asha can block Chitra', r.status);
  await follow(C, A);
  n = (await notes(A)).filter((x) => x.actor_person_id === C.pid);
  check(n.length === 0, 'someone Asha blocked following her makes no notification', n.length);
  await fetch(`${URL_}/rest/v1/blocks?blocker_id=eq.${A.pid}&blocked_id=eq.${C.pid}`, { method: 'DELETE', headers: A.h });

  r = await fetch(`${URL_}/rest/v1/notifications`, { method: 'POST', headers: { ...C.h, Prefer: 'return=minimal' },
    body: JSON.stringify({ person_id: A.pid, actor_label: 'Fake', body: ' started following you.', target_type: 'person' }) });
  check(!r.ok, 'nobody can write a notification themselves', r.status);

  // Posts --------------------------------------------------------------------
  // Followers of Bala now: Asha (follows him) and Chitra (follows him next).
  await follow(C, B);
  await setting(A, { notify_posts: false });
  const first = await write(B, 'First day   on set\nof the new short.');
  check(!first.startsWith('failed'), 'Bala can post', first);
  n = (await notes(C)).filter((x) => x.target_type === 'post');
  check(n.length === 1 && n[0].target_id === first && n[0].body === ' shared a new post.' && n[0].detail === 'First day on set of the new short.',
    'Chitra (following Bala) is told "Bala Tester shared a new post." with a preview, opening the post', JSON.stringify(n));
  n = (await notes(A)).filter((x) => x.target_type === 'post');
  check(n.length === 0, 'with "Posts from people you follow" off, Asha is not told', n.length);
  n = (await notes(B)).filter((x) => x.target_type === 'post');
  check(n.length === 0, 'Bala is not told about his own post', n.length);

  const second = await write(B, 'And a second one.');
  n = (await notes(C)).filter((x) => x.target_type === 'post');
  check(n.length === 1, 'a second post within the hour, while the first is unread, says nothing more', n.length);

  await fetch(`${URL_}/rest/v1/posts?id=eq.${first}`, { method: 'DELETE', headers: B.h });
  n = (await notes(C)).filter((x) => x.target_type === 'post');
  check(n.length === 0, 'deleting a post takes its notifications with it', n.length);
  await fetch(`${URL_}/rest/v1/posts?id=eq.${second}`, { method: 'DELETE', headers: B.h });

  await setting(A, { notify_posts: true });
  const third = await write(C, '');
  // An empty post is refused by the posts rules or simply says "a new post".
  if (!third.startsWith('failed')) await fetch(`${URL_}/rest/v1/posts?id=eq.${third}`, { method: 'DELETE', headers: C.h });

  // Documents in chats --------------------------------------------------------
  const conv = await (await fetch(`${URL_}/rest/v1/rpc/start_conversation`, { method: 'POST', headers: A.h,
    body: JSON.stringify({ with_person: B.pid, with_house: null, as_house: null, kind: 'direct', label: '', detail: '', ref_id: null, media_path: null }) })).json();
  const pdf = Buffer.from('%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n');
  const up = (path, bytes, type) => fetch(`${URL_}/storage/v1/object/chat/${path}`, { method: 'POST',
    headers: { apikey: app.SUPABASE_PUBLISHABLE_KEY, Authorization: `Bearer ${A.jwt}`, 'Content-Type': type }, body: bytes });
  const path = `${conv}/${A.pid}/d1.pdf`;
  r = await up(path, pdf, 'application/pdf');
  check(r.ok, 'a PDF can be uploaded to Asha\'s folder of the chat', r.status);
  r = await up(`${conv}/${A.pid}/d2.docx`, pdf, 'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
  check(r.ok, 'a Word document can be uploaded', r.status);
  r = await up(`${conv}/${A.pid}/x.exe`, pdf, 'application/x-msdownload');
  check(!r.ok, 'a program (.exe) is refused', r.status);
  r = await up(`${conv}/${A.pid}/x.html`, Buffer.from('<script>1</script>'), 'text/html');
  check(!r.ok, 'a web page is still refused', r.status);

  const id = crypto.randomUUID().replaceAll('-', '');
  r = await post('messages', A, { id, conversation_id: conv, sender_id: A.pid, body: '📄 Script draft.pdf',
    media: { kind: 'file', path, name: 'Script draft.pdf', size: pdf.length } });
  check(r.ok, 'a message can carry the document, with its name and size', r.status);
  const got = await (await fetch(`${URL_}/rest/v1/messages?id=eq.${id}&select=media,body:message_text`, { headers: B.h })).json();
  check(got[0]?.media?.kind === 'file' && got[0]?.media?.name === 'Script draft.pdf' && got[0]?.body === '📄 Script draft.pdf',
    'Bala gets it (older apps see "📄 Script draft.pdf")', JSON.stringify(got));
  const s = await fetch(`${URL_}/storage/v1/object/sign/chat/${path}`, { method: 'POST', headers: B.h, body: JSON.stringify({ expiresIn: 60 }) });
  const signed = s.ok ? (await s.json()).signedURL : null;
  const file = signed ? await fetch(`${URL_}/storage/v1${signed}&download=Script%20draft.pdf`) : null;
  check(file?.ok && (file.headers.get('content-disposition') ?? '').includes('Script draft.pdf'),
    'Bala can open it by a private link that names the file', file?.status);
  r = await post('messages', A, { id: crypto.randomUUID().replaceAll('-', ''), conversation_id: conv, sender_id: A.pid, body: 'x',
    media: { kind: 'file', path, name: 'n'.repeat(300) } });
  check(!r.ok, 'a file name over 200 characters is refused', r.status);
} finally {
  for (const who of [A, B, C].filter(Boolean)) {
    const convs = await (await fetch(`${URL_}/rest/v1/conversation_parties?select=conversation_id&person_id=eq.${who.pid}`, { headers: svc })).json();
    for (const x of convs) {
      for (const side of [A, B, C].filter(Boolean)) {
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
}
const failed = results.filter((x) => !x).length;
console.log(`\n${results.length - failed} of ${results.length} follow, post and document checks pass${failed ? `, ${failed} FAILED` : ''}`);
process.exit(process.exitCode || failed ? 1 : 0);
