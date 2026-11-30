// After `flutter build web`: drops the icon package's six weighted icon
// fonts (Lucide100 … Lucide600) from the website. The app uses only the
// plain `LucideIcons` (family "Lucide", which Flutter trims to the icons in
// use), but Flutter web downloads every font a package declares before the
// first screen: these six were 1.3 MB of a 5.7 MB first visit.
// Stops the build if the code starts using a weighted icon set.
//   node scripts/trim-web-fonts.mjs        (run by scripts/deploy-web.sh)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const web = path.join(root, 'mobile/build/web');
const lib = path.join(root, 'mobile/lib');
const weighted = /^packages\/lucide_icons_flutter\/Lucide\d+$/;

// The code must not use LucideIcons100 … 600 (lucide_icons_100.dart …).
const uses = [];
const walk = (dir) => {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const f = path.join(dir, e.name);
    if (e.isDirectory()) walk(f);
    else if (f.endsWith('.dart') && /lucide_icons_\d00\.dart|lucide_icons_weights\.dart|LucideIcons\d00/.test(fs.readFileSync(f, 'utf8'))) uses.push(f);
  }
};
walk(lib);
if (uses.length) {
  console.error('Weighted Lucide icons are used; keep their fonts (remove this step):\n' + uses.join('\n'));
  process.exit(1);
}

const manifestPath = path.join(web, 'assets/FontManifest.json');
const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
let saved = 0;
const kept = manifest.filter((family) => {
  if (!weighted.test(family.family)) return true;
  for (const font of family.fonts) {
    const file = path.join(web, 'assets', font.asset);
    if (fs.existsSync(file)) {
      saved += fs.statSync(file).size;
      fs.rmSync(file);
    }
  }
  return false;
});
fs.writeFileSync(manifestPath, JSON.stringify(kept));
console.log(`trimmed ${manifest.length - kept.length} unused icon fonts (${(saved / 1048576).toFixed(1)} MB)`);
