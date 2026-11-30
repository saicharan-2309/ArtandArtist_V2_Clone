// A local stand-in for the live site (Vercel), for checks before a release.
// Serves mobile/build/web over HTTPS on port 8443 with hosting/vercel.json's
// headers and rewrites, and runs the functions in hosting/api the way
// Vercel does (the Clerk relay, the public pages and the sitemap).
//
//   node serve.mjs            # the public pages read production's public cards
//   node serve.mjs --offline  # no database (sample-mode builds)
//
// The browser checks reach it as https://app.artonym.in (web.mjs maps that
// name to this computer), so Clerk's production sign-in works as it does live.
import https from 'node:https';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const WEB = path.join(ROOT, 'mobile/build/web');
const OUT = fileURLToPath(new URL('out/', import.meta.url));
const site = JSON.parse(fs.readFileSync(path.join(ROOT, 'hosting/vercel.json'), 'utf8'));

// The functions read the same settings as on Vercel.
process.env.NODE_TLS_REJECT_UNAUTHORIZED = '0'; // they fetch index.html from this server
if (!process.argv.includes('--offline')) {
  const env = JSON.parse(fs.readFileSync(path.join(ROOT, 'mobile/env/prod.json'), 'utf8'));
  process.env.SUPABASE_URL = env.SUPABASE_URL;
  process.env.SUPABASE_PUBLISHABLE_KEY = env.SUPABASE_PUBLISHABLE_KEY;
}
const api = async (name) =>
  (await import(pathToFileURL(path.join(ROOT, `hosting/api/${name}.js`)).href)).default;
const fns = { clerk: await api('clerk'), page: await api('page'), sitemap: await api('sitemap') };

// A throwaway certificate for this computer.
fs.mkdirSync(OUT, { recursive: true });
const key = path.join(OUT, 'local-key.pem');
const cert = path.join(OUT, 'local-cert.pem');
if (!fs.existsSync(cert)) {
  execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '30',
    '-subj', '/CN=app.artonym.in', '-keyout', key, '-out', cert], { stdio: 'ignore' });
}

// vercel.json's sources ("/:kind(a|b)/:id", "/x/:path*", regex groups) as RegExps.
function pattern(source) {
  let names = [];
  const re = source
    .replace(/:(\w+)\(([^)]+)\)/g, (_, n, alt) => { names.push(n); return `(${alt})`; })
    .replace(/:(\w+)\*/g, (_, n) => { names.push(n); return '(.*)'; })
    .replace(/:(\w+)/g, (_, n) => { names.push(n); return '([^/]+)'; });
  return { re: new RegExp(`^${re}$`), names };
}
const rewrites = site.rewrites.map((r) => ({ ...r, ...pattern(r.source) }));
const headerRules = site.headers.map((h) => ({ ...h, ...pattern(h.source) }));

const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.jpg': 'image/jpeg',
  '.webp': 'image/webp', '.svg': 'image/svg+xml', '.ttf': 'font/ttf', '.otf': 'font/otf', '.css': 'text/css',
  '.txt': 'text/plain', '.bin': 'application/octet-stream', '.frag': 'text/plain' };

// Where a path is served from: hosting/ files, the build, then legal pages.
function file(p) {
  const rel = decodeURIComponent(p).replace(/^\/+/, '');
  if (rel.split('/').some((s) => s === '..')) return null;
  const legal = rel.match(/^legal\/([\w-]+\.html)$/);
  for (const f of [
    path.join(ROOT, 'hosting', rel),
    path.join(WEB, rel),
    legal && path.join(ROOT, 'docs/site', legal[1]),
  ]) {
    if (f && fs.existsSync(f) && fs.statSync(f).isFile() && !f.includes(`${path.sep}api${path.sep}`)) return f;
  }
  return null;
}

https.createServer({ key: fs.readFileSync(key), cert: fs.readFileSync(cert) }, async (req, res) => {
  const url = new URL(req.url, 'https://app.artonym.in');
  const headers = {};
  for (const h of headerRules) if (h.re.test(url.pathname)) for (const { key: k, value } of h.headers) headers[k] = value;

  // Files first (as on Vercel), then the rewrites in order.
  let target = file(url.pathname) ? url.pathname : null;
  let query = new URLSearchParams(url.search);
  if (!target) {
    for (const r of rewrites) {
      const m = url.pathname.match(r.re);
      if (!m) continue;
      let dest = r.destination;
      r.names.forEach((n, i) => { dest = dest.replaceAll(`:${n}*`, m[i + 1]).replaceAll(`:${n}`, m[i + 1]); });
      const d = new URL(dest, url);
      target = d.pathname;
      for (const [k, v] of d.searchParams) query.set(k, v);
      break;
    }
  }
  target ??= url.pathname;

  // Vercel's analytics scripts exist only on Vercel: empty stand-ins here.
  if (url.pathname.startsWith('/_vercel/')) {
    res.writeHead(200, { ...headers, 'Content-Type': 'text/javascript' });
    res.end('');
    return;
  }
  const fn = target.match(/^\/api\/(\w+)$/)?.[1];
  if (fn && fns[fn]) {
    const chunks = [];
    for await (const c of req) chunks.push(c);
    // Functions see this server as their own address (on Vercel: the
    // deployment's), so what they fetch is this build, not the live site.
    const u = new URL(target, 'https://127.0.0.1:8443');
    u.search = query.toString();
    const r = await fns[fn](new Request(u, { method: req.method, headers: req.headers,
      body: chunks.length ? Buffer.concat(chunks) : undefined }));
    res.writeHead(r.status, { ...headers, ...Object.fromEntries(r.headers) });
    res.end(Buffer.from(await r.arrayBuffer()));
    return;
  }
  const f = file(target);
  if (!f) { res.writeHead(404, headers); res.end('Not found'); return; }
  res.writeHead(200, { ...headers, 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
}).listen(8443, () => console.log('serving https://app.artonym.in (127.0.0.1:8443)'));
