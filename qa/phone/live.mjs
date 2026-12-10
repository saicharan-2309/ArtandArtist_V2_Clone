// Typing and online status between the emulator (A, signed in there) and
// this PC (B), in the chat <conversation>. Screenshots go to qa/phone/out.
//   node qa/phone/live.mjs <conversation>
import fs from 'node:fs';
import { execSync } from 'node:child_process';
import { createRequire } from 'node:module';
const require = createRequire(new URL('../security/', import.meta.url));
const { createClient } = require('@supabase/supabase-js');

const env = Object.fromEntries(fs.readFileSync('ops/secrets.env', 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
const app = JSON.parse(fs.readFileSync('mobile/env/prod.json', 'utf8'));
const { A, B } = JSON.parse(fs.readFileSync('qa/phone/out/accounts.json', 'utf8'));
const conv = process.argv[2];
const UA = { 'User-Agent': 'art-and-artist-check/1.0' };
const clerkH = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', ...UA };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const adb = (c) => execSync(`adb -s 192.168.100.2:5557 ${c}`);
const shot = (name) => fs.writeFileSync(`qa/phone/out/${name}.png`, adb('exec-out screencap -p'));

async function token() {
  const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: clerkH, body: JSON.stringify({ user_id: B.uid }) })).json()).token;
  const j = await (await fetch('https://clerk.artonym.in/v1/client/sign_ins?_is_native=true', { method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...UA }, body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) })).json();
  return j.client.sessions[0].last_active_token.jwt;
}
let jwt = await token();
const db = createClient(app.SUPABASE_URL, app.SUPABASE_PUBLISHABLE_KEY, { accessToken: async () => jwt });
await db.realtime.setAuth(jwt);
const join = (topic, cfg, setup = () => {}) => new Promise((res) => {
  const ch = db.channel(topic, { config: { private: true, ...cfg } });
  setup(ch);
  ch.subscribe((s) => { if (s === 'SUBSCRIBED' || s === 'CHANNEL_ERROR') res({ ch, s }); });
});
const results = [];
const check = (ok, what, d = '') => { results.push(ok); console.log(`${ok ? 'ok    ' : 'FAILED'} ${what}${!ok && d ? `  (${d})` : ''}`); };

// B comes online; the phone shows it.
const me = await join(`online:${B.pid}`, { presence: { key: B.pid, enabled: true } });
await me.ch.track({ person: B.pid });
await wait(5000);
shot('live-online');
console.log('       screenshot: B online');

// B types; the phone shows "typing…".
let heard = null;
const chat = await join(`chat:${conv}`, { broadcast: { self: false } }, (ch) => ch.on('broadcast', { event: 'typing' }, (m) => { heard = m.payload ?? m; }));
check(chat.s === 'SUBSCRIBED', 'B joins the chat', chat.s);
for (let i = 0; i < 3; i++) { await chat.ch.send({ type: 'broadcast', event: 'typing', payload: { side: B.pid, on: true } }); await wait(1000); }
shot('live-typing');
console.log('       screenshot: B typing');
await chat.ch.send({ type: 'broadcast', event: 'typing', payload: { side: B.pid, on: false } });

// A (the phone) is online, as B sees it.
let aOnline = false;
const watch = await join(`online:${A.pid}`, {}, (ch) => ch.on('presence', { event: 'sync' }, () => {
  aOnline = Object.values(ch.presenceState()).flat().some((p) => p.person === A.pid);
}));
await wait(4000);
check(aOnline, 'B sees A (the phone) online', watch.s);

// A types on the phone; B hears it.
adb('shell input tap 540 2248');
await wait(1500);
adb('shell input text hello');
await wait(4000);
shot('live-a-typing');
check(heard?.side === A.pid && heard?.on === true, 'B sees A typing on the phone', JSON.stringify(heard));
// Clear the box without sending.
for (let i = 0; i < 5; i++) adb('shell input keyevent 67');
await wait(2500);
check(heard?.on === false, 'B sees A stop when the box is emptied', JSON.stringify(heard));

// The phone goes to the background: A goes offline.
adb('shell input keyevent 3');
await wait(6000);
check(!aOnline, 'A goes offline when the app is in the background');
adb('shell am start -n in.artonym.artonym/.MainActivity');
await wait(8000);
check(aOnline, 'A is online again when the app comes back');

await db.removeAllChannels();
const failed = results.filter((x) => !x).length;
console.log(`\n${results.length - failed} of ${results.length} live checks pass${failed ? `, ${failed} FAILED` : ''}`);
process.exit(failed ? 1 : 0);
