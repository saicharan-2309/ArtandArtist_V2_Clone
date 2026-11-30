// How long until the app's first screen, on a fresh visit and a repeat
// visit, on a slow phone connection (Lighthouse's mobile profile: 1.6 Mbps
// down, 750 kbps up, 150 ms latency) and on broadband. Also what the
// visitor sees first (the loading card) and how much is downloaded.
//   node speed.mjs [https://www.artandartist.co.in/]
import { chromium } from 'playwright-core';

const url = process.argv[2] || 'https://www.artandartist.co.in/';
const profiles = {
  'slow phone': { latency: 150, downloadThroughput: (1.6 * 1024 * 1024) / 8, uploadThroughput: (750 * 1024) / 8 },
  broadband: null,
};
const browser = await chromium.launch({ channel: 'msedge', headless: true });
for (const [name, net] of Object.entries(profiles)) {
  const ctx = await browser.newContext({ viewport: { width: 412, height: 860 }, ignoreHTTPSErrors: true });
  const page = await ctx.newPage();
  const cdp = await ctx.newCDPSession(page);
  if (net) await cdp.send('Network.emulateNetworkConditions', { offline: false, ...net });
  await page.addInitScript(() => {
    window.addEventListener('flutter-first-frame', () => { window.__firstFrame = performance.now(); });
  });
  for (const visit of ['first visit', 'repeat visit']) {
    let bytes = 0;
    cdp.on('Network.loadingFinished', (e) => { bytes += e.encodedDataLength; });
    await cdp.send('Network.enable');
    await page.goto(url, { waitUntil: 'commit' });
    await page.waitForFunction(() => window.__firstFrame, null, { timeout: 180000, polling: 200 });
    const t = await page.evaluate(() => ({
      paint: performance.getEntriesByName('first-contentful-paint')[0]?.startTime ?? null,
      frame: window.__firstFrame,
    }));
    console.log(`${name.padEnd(10)} ${visit.padEnd(12)} first paint ${(t.paint / 1000).toFixed(1)}s · app ready ${(t.frame / 1000).toFixed(1)}s · downloaded ${(bytes / 1024 / 1024).toFixed(2)} MB`);
    cdp.removeAllListeners('Network.loadingFinished');
  }
  await ctx.close();
}
await browser.close();
