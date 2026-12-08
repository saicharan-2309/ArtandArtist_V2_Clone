// Accessibility scan of the signed-in screens (Edge): controls a screen reader
// can't name, and whether the keyboard reaches the page. Uses the profile a
// `web.mjs … ticket` run signed in (PROFILE).
//   PROFILE=walk node a11y.mjs
import { chromium } from 'playwright-core';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const OUT = fileURLToPath(new URL('out/', import.meta.url));
const person = fs.existsSync(`${OUT}sample_person.txt`) ? fs.readFileSync(`${OUT}sample_person.txt`, 'utf8').trim() : null;
const screens = ['/home', '/discover', '/inbox', '/profile', '/settings', '/saved', '/network', ...(person ? [`/person/${person}`] : [])];
const ctx = await chromium.launchPersistentContext(`${OUT}profiles/${process.env.PROFILE || 'walk'}-edge`, {
  channel: 'msedge', headless: true, viewport: { width: 1440, height: 900 }, ignoreHTTPSErrors: true,
  args: ['--host-resolver-rules=MAP app.artonym.in:443 127.0.0.1:8443'],
});
const page = ctx.pages()[0] ?? (await ctx.newPage());
let total = 0;
for (const s of screens) {
  await page.goto('https://app.artonym.in' + s);
  await page.waitForSelector('flutter-view', { state: 'attached', timeout: 90000 });
  await page.waitForTimeout(6000);
  const ph = await page.$('flt-semantics-placeholder');
  if (ph) await ph.evaluate((e) => e.click());
  await page.waitForTimeout(1000);
  const r = await page.$$eval('flt-semantics', (els) => {
    const controls = els.filter((e) => ['button', 'link', 'checkbox', 'switch', 'tab', 'textbox', 'menuitem', 'radio', 'slider'].includes(e.getAttribute('role')));
    const unnamed = controls.filter((e) => {
      const r = e.getBoundingClientRect();
      const name = (e.getAttribute('aria-label') || e.textContent || '').trim();
      return r.width > 0 && r.height > 0 && !name;
    }).map((e) => { const r = e.getBoundingClientRect(); return `${e.getAttribute('role')} @${Math.round(r.x + r.width / 2)},${Math.round(r.y + r.height / 2)} ${Math.round(r.width)}x${Math.round(r.height)}`; });
    const small = controls.filter((e) => { const r = e.getBoundingClientRect(); return r.width > 0 && (r.width < 24 || r.height < 24); }).length;
    return { controls: controls.length, unnamed, small };
  });
  total += r.unnamed.length;
  console.log(`${r.unnamed.length ? 'FIX ' : 'ok  '} ${s.padEnd(12)} ${r.controls} controls, ${r.unnamed.length} unnamed, ${r.small} smaller than 24px${r.unnamed.length ? '\n      ' + r.unnamed.slice(0, 6).join('\n      ') : ''}`);
}
await ctx.close();
console.log(total ? `\n${total} unnamed controls` : '\nevery control has a name');
