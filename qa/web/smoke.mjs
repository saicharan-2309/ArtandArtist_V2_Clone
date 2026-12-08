// Release smoke test: the site answers, its pages and functions work, and the
// app starts in a real browser. Exits non-zero on any failure.
//   node smoke.mjs https://www.artandartist.co.in
//   node smoke.mjs https://127.0.0.1:8443        (serve.mjs, before a release)
import { chromium } from 'playwright-core';

const base = (process.argv[2] || 'https://www.artandartist.co.in').replace(/\/$/, '');
const local = /127\.0\.0\.1|localhost/.test(base);
if (local) process.env.NODE_TLS_REJECT_UNAUTHORIZED = '0';
const failures = [];
const check = (ok, what) => {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
  if (!ok) failures.push(what);
};
const get = async (path, init) => {
  try {
    const r = await fetch(base + path, { redirect: 'manual', ...init });
    return { status: r.status, headers: r.headers, text: await r.text() };
  } catch (e) {
    return { status: 0, headers: new Headers(), text: String(e) };
  }
};

// Pages and files.
const home = await get('/');
check(home.status === 200, 'home page answers 200');
check(/default-src 'self'/.test(home.headers.get('content-security-policy') || ''), 'security policy header is set');
check(home.headers.get('x-frame-options') === 'DENY', 'page cannot be framed');
check(home.text.includes('flutter_bootstrap.js') && home.text.includes('boot.js'), 'app start scripts are on the page');
check(home.text.includes('og:image'), 'home page has a link-preview image');
for (const p of ['/home', '/discover', '/settings']) {
  const r = await get(p);
  check(r.status === 200 && r.text.includes('flutter_bootstrap.js'), `${p} serves the app`);
}
for (const [p, want] of [['/privacy', 'Privacy Policy'], ['/terms', 'Terms'], ['/guidelines', 'uidelines'], ['/delete-account', 'elete'], ['/help', 'support@artonym.in']]) {
  const r = await get(p);
  check(r.status === 200 && r.text.includes(want), `${p} legal page`);
}
const robots = await get('/robots.txt');
check(robots.status === 200 && robots.text.includes('Sitemap:'), 'robots.txt');
const sitemap = await get('/sitemap.xml');
const locs = sitemap.text.match(/<loc>[^<]+<\/loc>/g) || [];
check(sitemap.status === 200 && locs.length >= 5, `sitemap.xml (${locs.length} addresses)`);
const og = await get('/og.png');
check(og.status === 200, 'share image');

if (!local) {
  for (const script of ['/_vercel/insights/script.js', '/_vercel/speed-insights/script.js']) {
    if (!home.text.includes(`<script src="${script}"`)) continue; // a real tag, not a comment
    const r = await get(script);
    check(r.status === 200 && !r.text.includes('<html'), `${script} loads`);
  }
  if (process.env.EXPECT_RELEASE) {
    const rel = await get('/release.txt');
    check(rel.text.trim() === process.env.EXPECT_RELEASE, `live site runs ${process.env.EXPECT_RELEASE} (found ${rel.text.trim().slice(0, 12)})`);
  }
}

// A public card, if the sitemap lists one.
const card = locs.map((l) => l.slice(5, -6)).find((u) => /\/(person|org|opportunity|project)\//.test(u));
if (card) {
  const r = await get(new URL(card).pathname);
  check(r.status === 200 && r.text.includes('class="aa-card"') && !r.text.includes('noindex'), `public card page ${new URL(card).pathname}`);
}
const gone = await get('/person/does-not-exist');
check(gone.status === 200 && gone.text.includes('noindex'), 'unknown profile is kept out of search');

// The sign-in relay reaches Clerk (and only its /v1 API).
const env = await get('/api/clerk/v1/environment?_is_native=true');
check(env.status === 200 && env.text.includes('auth_config'), 'sign-in relay reaches Clerk');
const climb = await get('/api/clerk/v1/../../admin');
check(climb.status === 404 || climb.status === 400, 'sign-in relay refuses other paths');

// The app itself starts and shows the sign-in screen, with no errors.
const browser = await chromium.launch({ channel: 'msedge', headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, ignoreHTTPSErrors: true });
const errors = [];
page.on('pageerror', (e) => errors.push(e.message));
page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
const started = Date.now();
await page.goto(base + '/');
const drawn = await page.waitForFunction(() => !document.getElementById('aa-boot'), null, { timeout: 60000 }).then(() => true, () => false);
const seconds = ((Date.now() - started) / 1000).toFixed(1);
check(drawn, `app draws its first screen (${seconds}s)`);
await page.waitForTimeout(3000);
const ph = await page.$('flt-semantics-placeholder');
if (ph) await ph.evaluate((e) => e.click());
await page.waitForTimeout(800);
const labels = await page.$$eval('flt-semantics', (els) => els.map((e) => e.getAttribute('aria-label') || e.textContent || '').join(' | '));
check(/Continue with Google/.test(labels), 'sign-in screen offers Google sign-in');
check(errors.length === 0, `no browser errors${errors.length ? ': ' + errors.slice(0, 3).join(' / ') : ''}`);
await browser.close();

console.log(failures.length ? `\n${failures.length} check(s) failed` : '\nall checks passed');
process.exit(failures.length ? 1 : 0);
