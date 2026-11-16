#!/usr/bin/env bash
# Builds the web version and publishes it (Vercel project art-and-artist-app,
# serving artandartist.co.in). Run from the repo root in Git Bash:
#   bash scripts/deploy-web.sh          # live
#   bash scripts/deploy-web.sh preview  # a private preview address only
# Needs VERCEL_TOKEN in backend/.env (a Full Account token); it's never printed.
#
# What goes up: the Flutter web build, hosting/ (the Clerk relay in
# api/clerk.js and vercel.json), and the legal pages from docs/site as plain
# HTML under /legal (the store listings link to them).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root/mobile"

# Flutter's build cache can drop files from web/, so start clean.
rm -rf build/web build/deploy
flutter build web --release --no-web-resources-cdn \
  --dart-define-from-file=env/prod.json --no-wasm-dry-run

mkdir -p build/deploy/legal
cp -r build/web/. build/deploy/
cp -r "$root/hosting/." build/deploy/
for page in privacy terms guidelines delete-account; do
  cp "$root/docs/site/$page.html" build/deploy/legal/
done

token="$(grep -E '^VERCEL_TOKEN=' "$root/backend/.env" | cut -d= -f2- | tr -d '\r ')"
target=(--prod)
[ "${1:-}" = "preview" ] && target=()
cd build/deploy
VERCEL_ORG_ID=team_bNPPavdMTh0k7jAxNz03Nq4P \
VERCEL_PROJECT_ID=prj_tFLUSbIm7yFgkqeLPmStADbh38N8 \
VERCEL_TELEMETRY_DISABLED=1 \
  npx -y vercel@48.1.0 deploy "${target[@]}" --yes --archive=tgz --token "$token"
