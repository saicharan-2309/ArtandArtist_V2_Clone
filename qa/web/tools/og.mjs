// Renders mobile/web/og.png (the 1200×630 link-preview image) from og.html.
//   node tools/og.mjs
import { chromium } from 'playwright-core';
import { fileURLToPath } from 'node:url';
const here = (f) => fileURLToPath(new URL(f, import.meta.url));
const b = await chromium.launch({ channel: 'msedge', headless: true });
const p = await b.newPage({ viewport: { width: 1200, height: 630 } });
await p.goto(new URL('og.html', import.meta.url).href);
await p.waitForTimeout(500);
await p.screenshot({ path: here('../../../mobile/web/og.png') });
await b.close();
console.log('wrote mobile/web/og.png');
