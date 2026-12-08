// Store screenshots from the sample-mode app (made-up people only), at the
// sizes the stores ask for. Needs a sample build served by
// `node serve.mjs --offline` (build: `flutter build web --release
// --no-web-resources-cdn` without an env file).
//   node store_shots.mjs list           # sign in and list what can be tapped
//   node store_shots.mjs shoot          # take the set
// Output: out/store/apple-6.9/*.png (1290×2796) and out/store/play/*.png (1080×1920).
import { chromium } from 'playwright-core';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const OUT = fileURLToPath(new URL('out/store/', import.meta.url));
const sizes = {
  'apple-6.9': { width: 430, height: 932, scale: 3 },
  play: { width: 360, height: 640, scale: 3 },
};
const mode = process.argv[2] || 'list';

async function session(size) {
  const b = await chromium.launch({ channel: 'msedge', headless: true });
  const ctx = await b.newContext({
    viewport: { width: size.width, height: size.height },
    deviceScaleFactor: size.scale, isMobile: true, hasTouch: true, ignoreHTTPSErrors: true,
  });
  const page = await ctx.newPage();
  const sem = async () => {
    const ph = await page.$('flt-semantics-placeholder');
    if (ph) await ph.evaluate((e) => e.click());
    await page.waitForTimeout(400);
  };
  const tap = async (label, { last = false } = {}) => {
    const box = await page.$$eval('flt-semantics', (els, [w, last]) => {
      const hits = els.filter((e) => {
        const l = (e.getAttribute('aria-label') || e.textContent || '').toLowerCase();
        const r = e.getBoundingClientRect();
        return l.includes(w) && r.width > 0 && r.height > 0 && r.top >= 0 && r.top < innerHeight;
      });
      hits.sort((a, c) => a.getBoundingClientRect().width * a.getBoundingClientRect().height - c.getBoundingClientRect().width * c.getBoundingClientRect().height);
      const t = last ? hits[hits.length - 1] : hits[0];
      if (!t) return null;
      const r = t.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    }, [label.toLowerCase(), last]);
    if (!box) throw new Error(`not found: ${label}`);
    await page.mouse.click(box.x, box.y);
    await page.waitForTimeout(1800);
    await sem();
  };
  const list = async () => {
    const items = await page.$$eval('flt-semantics', (els) => els.map((e) => {
      const r = e.getBoundingClientRect();
      const l = (e.getAttribute('aria-label') || '').trim().replace(/\s+/g, ' ');
      return l && r.width > 0 && r.top >= 0 && r.top < innerHeight ? `${e.getAttribute('role') || '-'} | ${l.slice(0, 70)}` : null;
    }).filter(Boolean));
    console.log([...new Set(items)].join('\n'));
  };
  await page.goto('https://127.0.0.1:8443/');
  await page.waitForSelector('flutter-view', { state: 'attached', timeout: 90000 });
  await page.waitForTimeout(5000);
  await sem();
  return { b, page, tap, list, sem };
}

if (mode === 'list') {
  const { b, page, tap, list, sem } = await session(sizes['apple-6.9']);
  await tap('skip').catch(() => {});
  await tap('continue with google');
  await page.waitForTimeout(1500);
  await page.screenshot({ path: `${OUT}picker.png` });
  const steps = (process.argv[3] || '').split('|').filter(Boolean);
  for (const s of steps) {
    const xy = s.match(/^@(\d+),(\d+)$/);
    if (xy) { await page.mouse.click(+xy[1], +xy[2]); await page.waitForTimeout(3000); await sem(); }
    else await tap(s);
  }
  await page.screenshot({ path: `${OUT}after.png` });
  await list();
  await b.close();
} else {
  const plan = JSON.parse(process.argv[3] || '[]');
  for (const [name, size] of Object.entries(sizes)) {
    fs.mkdirSync(`${OUT}${name}`, { recursive: true });
    const { b, page, tap, sem } = await session(size);
    await tap('skip').catch(() => {});
    await tap('continue with google');
    // Kiran Varma, the first sample account in the chooser.
    await page.mouse.click(size.width * 0.29, size.height * 0.524);
    await page.waitForTimeout(6000);
    await sem();
    for (const step of plan) {
      if (step.xy) { await page.mouse.click(step.xy[0], step.xy[1]); await page.waitForTimeout(3000); await sem(); }
      // at: [share of the width, y in px from the top, or from the bottom if negative]
      if (step.at) {
        const vp = page.viewportSize();
        await page.mouse.click(step.at[0] * vp.width, step.at[1] < 0 ? vp.height + step.at[1] : step.at[1]);
        await page.waitForTimeout(3000); await sem();
      }
      if (step.tap) await tap(step.tap, { last: step.last });
      if (step.wait) { await page.waitForTimeout(step.wait); await sem(); }
      if (step.scroll) { await page.mouse.wheel(0, step.scroll); await page.waitForTimeout(900); }
      if (step.back) { await page.goBack(); await page.waitForTimeout(1500); await sem(); }
      if (step.shot) { await page.screenshot({ path: `${OUT}${name}/${step.shot}.png` }); console.log(name, step.shot); }
    }
    await b.close();
  }
}
