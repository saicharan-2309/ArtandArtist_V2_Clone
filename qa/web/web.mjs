// Drives the web app in a real browser, one step after another. The browser
// profile is kept between runs (a sign-in stays), like a visitor's browser.
//
//   node web.mjs open [url] | list | tap "label" | type "text" | key Enter |
//     xy X Y | rclick X Y | hover X Y | wheel X Y dy | field N | wait ms |
//     shot name | url | title | console | ticket | mark
//
// Settings (environment):
//   LIVE=1      the real site (www.artandartist.co.in); otherwise the local
//               server (serve.mjs) reached as https://app.artonym.in
//   PROFILE=x   which saved browser profile (out/profiles/x)
//   W=1440 H=900  window size        BROWSER=edge|firefox|webkit
//   ZOOM=2      page zoom (device scale)
// Screenshots go to out/shots/<name>.png.
import { chromium, firefox, webkit } from 'playwright-core';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const OUT = fileURLToPath(new URL('out/', import.meta.url));
const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const LIVE = process.env.LIVE === '1';
const HOME = LIVE ? 'https://www.artandartist.co.in/' : 'https://app.artonym.in/';
const BROWSER = process.env.BROWSER || 'edge';
fs.mkdirSync(`${OUT}shots`, { recursive: true });

const engine = { edge: chromium, firefox, webkit }[BROWSER];
const options = {
  headless: process.env.HEADED !== '1',
  viewport: { width: +(process.env.W || 1440), height: +(process.env.H || 900) },
  deviceScaleFactor: +(process.env.ZOOM || 1),
  ignoreHTTPSErrors: true,
};
if (BROWSER === 'edge') {
  options.channel = 'msedge';
  if (!LIVE) options.args = ['--host-resolver-rules=MAP app.artonym.in:443 127.0.0.1:8443'];
}
const profile = `${OUT}profiles/${process.env.PROFILE || 'default'}-${BROWSER}`;
const ctx = await engine.launchPersistentContext(profile, options);
const page = ctx.pages()[0] ?? (await ctx.newPage());
// Firefox and WebKit can't map a name to this computer: they use
// localhost, which suits sample-mode builds (production sign-in needs Edge
// or LIVE=1).
const target = (u) => (BROWSER !== 'edge' && !LIVE ? u.replace('https://app.artonym.in', 'https://localhost:8443') : u);

const logs = [];
page.on('console', (m) => logs.push(`${m.type()}: ${m.text()}`.slice(0, 300)));
page.on('response', async (r) => {
  if (r.status() >= 400) logs.push(`HTTP ${r.status()} ${r.request().method()} ${r.url().split('?')[0]} :: ${(await r.text().catch(() => '')).slice(0, 160)}`);
});
page.on('pageerror', (e) => logs.push(`PAGEERROR: ${e.message}`.slice(0, 300)));

// Flutter builds its accessibility tree once asked; then labels can be found.
const semantics = async () => {
  const ph = await page.$('flt-semantics-placeholder');
  if (ph) {
    await ph.evaluate((e) => e.click());
    await page.waitForTimeout(500);
  }
};
const open = async (url) => {
  await page.goto(target(url));
  await page.waitForSelector('flutter-view', { state: 'attached', timeout: 90000 }).catch(() => console.log('no flutter-view yet'));
  await page.waitForTimeout(4000);
  await semantics();
};

const args = process.argv.slice(2);
let started = false;
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === 'open') {
    const url = args[i + 1]?.startsWith('http') ? args[++i] : HOME;
    await open(url);
    started = true;
    continue;
  }
  if (!started) {
    await open(HOME);
    started = true;
  }
  if (a === 'list') {
    const items = await page.$$eval('flt-semantics', (els) =>
      els.map((e) => {
        const r = e.getBoundingClientRect();
        const l = (e.getAttribute('aria-label') || e.textContent || '').trim().replace(/\s+/g, ' ');
        return l && r.width > 0 ? `${e.getAttribute('role') || ''} ${l.slice(0, 80)} @${Math.round(r.x + r.width / 2)},${Math.round(r.y + r.height / 2)}` : null;
      }).filter(Boolean));
    console.log([...new Set(items)].join('\n'));
  } else if (a === 'tap') {
    const want = args[++i].toLowerCase();
    // The smallest labelled element containing the text, clicked with the mouse.
    const ok = await page.$$eval('flt-semantics', (els, w) => {
      const hits = els.filter((e) => {
        const l = (e.getAttribute('aria-label') || e.textContent || '').toLowerCase();
        const r = e.getBoundingClientRect();
        return l.includes(w) && r.width > 0 && r.height > 0;
      });
      hits.sort((x, y) => {
        const rx = x.getBoundingClientRect(), ry = y.getBoundingClientRect();
        return rx.width * rx.height - ry.width * ry.height;
      });
      const t = hits.find((e) => ['button', 'link', 'checkbox', 'tab', 'textbox', 'radio', 'switch', 'menuitem'].includes(e.getAttribute('role'))) || hits[0];
      if (!t) return null;
      const r = t.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    }, want);
    if (ok) await page.mouse.click(ok.x, ok.y);
    console.log(ok ? `tapped ${want}` : `NOT FOUND: ${want}`);
    await page.waitForTimeout(1200);
    await semantics();
  } else if (a === 'xy') {
    await page.mouse.click(+args[++i], +args[++i]);
    await page.waitForTimeout(1200);
    await semantics();
  } else if (a === 'rclick') {
    await page.mouse.click(+args[++i], +args[++i], { button: 'right' });
    await page.waitForTimeout(1200);
  } else if (a === 'hover') {
    await page.mouse.move(+args[++i], +args[++i]);
    await page.waitForTimeout(1200);
    console.log('cursor:', await page.evaluate(() => getComputedStyle(document.querySelector('flutter-view')).cursor));
  } else if (a === 'wheel') {
    await page.mouse.move(+args[++i], +args[++i]);
    await page.mouse.wheel(0, +args[++i]);
    await page.waitForTimeout(900);
  } else if (a === 'field') {
    const n = +args[++i];
    const ins = await page.$$('input, textarea');
    if (ins[n]) await ins[n].click();
    await page.waitForTimeout(300);
  } else if (a === 'type') {
    await page.keyboard.type(args[++i], { delay: 40 });
    await page.waitForTimeout(600);
  } else if (a === 'key') {
    await page.keyboard.press(args[++i]);
    await page.waitForTimeout(1000);
  } else if (a === 'wait') {
    await page.waitForTimeout(+args[++i]);
    await semantics();
  } else if (a === 'shot') {
    await page.screenshot({ path: `${OUT}shots/${args[++i]}.png` });
    console.log('shot', args[i]);
  } else if (a === 'url') console.log('url:', page.url());
  else if (a === 'title') console.log('title:', await page.title());
  else if (a === 'mark') logs.push('----- MARK -----');
  else if (a === 'console') console.log(logs.join('\n') || '(no console output)');
  else if (a === 'ticket') {
    // Signs a production test person in (webtest-…@artonym.in), the way the
    // site does after an emailed code. The person is made once per profile;
    // delete it afterwards with tools/testuser.mjs delete.
    const env = Object.fromEntries(fs.readFileSync(`${ROOT}ops/secrets.env`, 'utf8').split(/\r?\n/)
      .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]));
    const H = { Authorization: `Bearer ${env.CLERK_SECRET_KEY}`, 'Content-Type': 'application/json', 'User-Agent': 'art-and-artist-check/1.0' };
    const idFile = `${OUT}testuser.txt`;
    let id = fs.existsSync(idFile) ? fs.readFileSync(idFile, 'utf8').trim() : '';
    if (!id) {
      const u = await (await fetch('https://api.clerk.com/v1/users', { method: 'POST', headers: H,
        body: JSON.stringify({ email_address: [`webtest-${Date.now().toString(36)}@artonym.in`], first_name: 'Web', last_name: 'Tester', skip_password_requirement: true }) })).json();
      id = u.id;
      fs.writeFileSync(idFile, id);
    }
    const tk = (await (await fetch('https://api.clerk.com/v1/sign_in_tokens', { method: 'POST', headers: H, body: JSON.stringify({ user_id: id }) })).json()).token;
    const res = await page.evaluate(async (tk) => {
      const store = JSON.parse(localStorage.getItem('clerk_sdk') || '{}');
      const key = Object.keys(store).find((k) => k.startsWith('_clerkClient_Token_'));
      const r = await fetch('/api/clerk/v1/client/sign_ins?_is_native=true', { method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded', Authorization: key ? store[key] : '' },
        body: new URLSearchParams({ strategy: 'ticket', ticket: tk }) });
      const auth = r.headers.get('authorization');
      if (auth && key) { store[key] = auth; localStorage.setItem('clerk_sdk', JSON.stringify(store)); }
      return `${r.status} ${(await r.json()).response?.status ?? ''} | had token: ${!!key}`;
    }, tk);
    console.log('ticket sign-in:', res);
    await page.reload();
    await page.waitForTimeout(6000);
    await semantics();
  } else console.log('unknown step:', a);
}
await ctx.close();
