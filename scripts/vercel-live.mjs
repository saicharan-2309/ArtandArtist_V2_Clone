// The website's live (production) versions on Vercel, for releasing and
// rolling back. Reads VERCEL_TOKEN from ops/secrets.env; prints only ids.
//   node scripts/vercel-live.mjs current    # the version live now
//   node scripts/vercel-live.mjs previous   # the live version before it
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const token = fs.readFileSync(`${root}ops/secrets.env`, 'utf8').match(/^VERCEL_TOKEN=(.*)$/m)[1].trim();
const team = 'team_bNPPavdMTh0k7jAxNz03Nq4P';
const project = 'prj_tFLUSbIm7yFgkqeLPmStADbh38N8';
const api = async (path) => {
  const r = await fetch(`https://api.vercel.com${path}${path.includes('?') ? '&' : '?'}teamId=${team}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!r.ok) throw new Error(`Vercel ${path}: ${r.status}`);
  return r.json();
};

const which = process.argv[2];
// What www.artandartist.co.in points at now.
const alias = await api('/v4/aliases/www.artandartist.co.in');
const live = alias.deploymentId;
if (which === 'current') {
  console.log(live);
} else if (which === 'previous') {
  const { deployments } = await api(`/v6/deployments?projectId=${project}&target=production&state=READY&limit=20`);
  const before = deployments
    .filter((d) => d.uid !== live)
    .sort((a, b) => b.created - a.created)
    .find((d) => d.created < (deployments.find((x) => x.uid === live)?.created ?? Infinity));
  if (!before) throw new Error('No earlier live version found');
  console.log(before.uid);
} else {
  console.error('usage: node scripts/vercel-live.mjs current|previous');
  process.exit(2);
}
