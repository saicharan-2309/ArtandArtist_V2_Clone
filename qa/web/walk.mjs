// Signed-in walk through the main screens in one browser: screenshots of
// each and any browser errors. Uses the profile a `web.mjs … ticket` run
// signed in (PROFILE), so run that first.
//   BROWSER=firefox PROFILE=walk node walk.mjs      (LIVE=1: the real site)
import { chromium, firefox, webkit } from 'playwright-core';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const OUT = fileURLToPath(new URL('out/', import.meta.url));
const BROWSER = process.env.BROWSER || 'edge';
// LIVE=1: the real site, www.artandartist.co.in.
const LIVE = process.env.LIVE === '1';
const base = LIVE ? 'https://www.artandartist.co.in' : BROWSER === 'edge' ? 'https://app.artonym.in' : 'https://localhost:8443';
const person = fs.existsSync(`${OUT}sample_person.txt`) ? fs.readFileSync(`${OUT}sample_person.txt`, 'utf8').trim() : null;
const screens = ['/home', '/discover', '/inbox', '/profile', '/settings', '/saved', '/network', ...(person ? [`/person/${person}`] : [])];

const engine = { edge: chromium, firefox, webkit }[BROWSER];
const opts = { headless: true, viewport: { width: +(process.env.W || 1440), height: +(process.env.H || 900) }, ignoreHTTPSErrors: true };
if (BROWSER === 'edge') Object.assign(opts, { channel: 'msedge', args: LIVE ? [] : ['--host-resolver-rules=MAP app.artonym.in:443 127.0.0.1:8443'] });
const ctx = await engine.launchPersistentContext(`${OUT}profiles/${process.env.PROFILE || 'walk'}-${BROWSER}`, opts);
const page = ctx.pages()[0] ?? (await ctx.newPage());
let errors = [];
page.on('pageerror', (e) => errors.push(`PAGEERROR ${e.message}`.slice(0, 200)));
page.on('console', (m) => { if (m.type() === 'error' && !/status of 403/.test(m.text())) errors.push(m.text().slice(0, 200)); });
page.on('response', (r) => { if (r.status() >= 400 && !/_vercel|sentry.io/.test(r.url())) errors.push(`HTTP ${r.status()} ${r.url().split('?')[0]}`); });

let bad = 0;
for (const s of screens) {
  errors = [];
  await page.goto(base + s);
  await page.waitForSelector('flutter-view', { state: 'attached', timeout: 90000 });
  await page.waitForTimeout(7000);
  const name = `walk-${BROWSER}-${s.replace(/\W+/g, '_').replace(/^_|_$/g, '') || 'root'}`;
  await page.screenshot({ path: `${OUT}shots/${name}.png` });
  console.log(`${errors.length ? 'ERR ' : 'ok  '} ${s}  (${name}.png)${errors.length ? '\n      ' + [...new Set(errors)].slice(0, 4).join('\n      ') : ''}`);
  if (errors.length) bad++;
}
await ctx.close();
process.exit(bad ? 1 : 0);
