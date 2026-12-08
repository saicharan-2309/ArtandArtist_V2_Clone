// Keyboard check: presses Tab through a signed-in page and lists where the
// focus goes, then checks that the top bar can be reached and used with
// Enter. Uses the profile a `web.mjs … ticket` run signed in (PROFILE).
//   PROFILE=walk node keys.mjs [/home]
import { chromium } from 'playwright-core';
import { fileURLToPath } from 'node:url';

const OUT = fileURLToPath(new URL('out/', import.meta.url));
const path = process.argv[2] || '/home';
const ctx = await chromium.launchPersistentContext(`${OUT}profiles/${process.env.PROFILE || 'walk'}-edge`, {
  channel: 'msedge', headless: true, viewport: { width: 1440, height: 900 }, ignoreHTTPSErrors: true,
  args: ['--host-resolver-rules=MAP app.artonym.in:443 127.0.0.1:8443'],
});
const page = ctx.pages()[0] ?? (await ctx.newPage());
await page.goto('https://app.artonym.in' + path);
await page.waitForSelector('flutter-view', { state: 'attached', timeout: 90000 });
await page.waitForTimeout(8000);
const ph = await page.$('flt-semantics-placeholder');
if (ph) await ph.evaluate((e) => e.click());
await page.waitForTimeout(800);

const focused = () => page.evaluate(() => {
  const a = document.activeElement;
  if (!a || a === document.body) return '(nothing)';
  return (a.getAttribute('aria-label') || a.textContent || a.tagName).trim().replace(/\s+/g, ' ').slice(0, 50);
});
const seen = [];
for (let i = 0; i < 60; i++) {
  await page.keyboard.press('Tab');
  await page.waitForTimeout(200);
  seen.push(await focused());
}
seen.forEach((s, i) => console.log(`${String(i + 1).padStart(2)}. ${s}`));
const unique = new Set(seen);
console.log(`\n${unique.size} different places reached in 60 presses`);
const bar = ['Home', 'Discover', 'Messages', 'Notifications', 'Me', 'Create'];
console.log('top bar reached:', bar.filter((b) => seen.some((s) => s.startsWith(b))).join(', ') || 'none');

// Enter on Discover in the top bar moves there.
let found = false;
for (let i = 0; i < 80 && !found; i++) {
  if ((await focused()).startsWith('Discover')) found = true;
  else { await page.keyboard.press('Tab'); await page.waitForTimeout(120); }
}
if (found) {
  await page.keyboard.press('Enter');
  await page.waitForTimeout(2500);
}
console.log('Enter on Discover:', found ? page.url() : 'Discover never focused');
await ctx.close();
