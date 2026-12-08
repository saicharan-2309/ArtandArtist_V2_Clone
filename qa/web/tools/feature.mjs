// Renders docs/store/feature-graphic.png (Google Play's 1024×500 feature graphic).
//   node tools/feature.mjs
import { chromium } from 'playwright-core';
import { fileURLToPath } from 'node:url';
const b = await chromium.launch({ channel: 'msedge', headless: true });
const p = await b.newPage({ viewport: { width: 1024, height: 500 } });
await p.goto(new URL('feature.html', import.meta.url).href);
await p.waitForTimeout(500);
await p.screenshot({ path: fileURLToPath(new URL('../../../docs/store/feature-graphic.png', import.meta.url)) });
await b.close();
console.log('wrote docs/store/feature-graphic.png');
