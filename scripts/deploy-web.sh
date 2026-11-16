#!/usr/bin/env bash
# Builds the web version and publishes it to https://app.artonym.in
# (Vercel project art-and-artist-app). Run from the repo root in Git Bash:
#   bash scripts/deploy-web.sh
# Needs VERCEL_TOKEN in backend/.env (a Full Account token); it's never printed.
set -euo pipefail
cd "$(dirname "$0")/../mobile"

# Flutter's build cache can drop files from web/, so start clean.
rm -rf build/web
flutter build web --release --no-web-resources-cdn \
  --dart-define-from-file=env/prod.json --no-wasm-dry-run

token="$(grep -E '^VERCEL_TOKEN=' ../backend/.env | cut -d= -f2- | tr -d '\r ')"
cd build/web
VERCEL_ORG_ID=team_bNPPavdMTh0k7jAxNz03Nq4P \
VERCEL_PROJECT_ID=prj_tFLUSbIm7yFgkqeLPmStADbh38N8 \
VERCEL_TELEMETRY_DISABLED=1 \
  npx -y vercel@48.1.0 deploy --prod --yes --archive=tgz --token "$token"
