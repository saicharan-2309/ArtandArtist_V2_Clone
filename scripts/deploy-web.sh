#!/usr/bin/env bash
# Builds the web version and publishes it (Vercel project art-and-artist-app,
# serving www.artandartist.co.in). Run from the repo root in Git Bash.
# For a normal release use scripts/release-web.sh, which checks before and
# after; this script is its building blocks:
#   bash scripts/deploy-web.sh            # build, then publish live
#   bash scripts/deploy-web.sh build      # build into mobile/build/deploy only
#   bash scripts/deploy-web.sh upload     # publish the existing build live
#   bash scripts/deploy-web.sh preview    # build, then a private preview only
#   bash scripts/deploy-web.sh rollback [id]  # put the previous live version back
#   bash scripts/deploy-web.sh promote <id>   # make a version live (after a rollback)
# Needs VERCEL_TOKEN in ops/secrets.env (a Full Account token); it's never printed.
#
# What goes up: the Flutter web build, hosting/ (the functions in api/ and
# vercel.json, robots.txt), and the legal pages from docs/site as plain
# HTML under /legal (the store listings link to them).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mode="${1:-live}"

build() {
  cd "$root/mobile"
  # Flutter's build cache can drop files from web/, so start clean.
  rm -rf build/web build/deploy
  flutter build web --release --no-web-resources-cdn \
    --dart-define-from-file=env/prod.json --no-wasm-dry-run
  node "$root/scripts/trim-web-fonts.mjs"
  mkdir -p build/deploy/legal
  cp -r build/web/. build/deploy/
  cp -r "$root/hosting/." build/deploy/
  for page in privacy terms guidelines delete-account support; do
    cp "$root/docs/site/$page.html" build/deploy/legal/
  done
  git -C "$root" rev-parse --short HEAD > build/deploy/release.txt
}

vercel() {
  local token
  token="$(grep -E '^VERCEL_TOKEN=' "$root/ops/secrets.env" | cut -d= -f2- | tr -d '\r ')"
  cd "$root/mobile/build/deploy"
  VERCEL_ORG_ID=team_bNPPavdMTh0k7jAxNz03Nq4P \
  VERCEL_PROJECT_ID=prj_tFLUSbIm7yFgkqeLPmStADbh38N8 \
  VERCEL_TELEMETRY_DISABLED=1 \
    npx -y vercel@48.1.0 "$@" --scope team_bNPPavdMTh0k7jAxNz03Nq4P --token "$token"
}

case "$mode" in
  build) build ;;
  upload) vercel deploy --prod --yes --archive=tgz ;;
  preview) build && vercel deploy --yes --archive=tgz ;;
  rollback)
    # To the version named (a deployment id), or the live version before
    # the current one.
    mkdir -p "$root/mobile/build/deploy"
    to="${2:-$(node "$root/scripts/vercel-live.mjs" previous)}"
    echo "Rolling back to $to"
    vercel rollback "$to" --yes
    now="$(node "$root/scripts/vercel-live.mjs" current)"
    if [ "$now" != "$to" ]; then
      echo "Rollback did not take: live is $now" >&2
      exit 1
    fi
    echo "Live is $now" ;;
  promote)
    # Makes the version named (a deployment id) live again, and turns
    # automatic go-live back on for new releases (a rollback turns it off).
    mkdir -p "$root/mobile/build/deploy"
    vercel promote "${2:?which deployment id}" --yes
    echo "Live is $(node "$root/scripts/vercel-live.mjs" current)" ;;
  live) build && vercel deploy --prod --yes --archive=tgz ;;
  *) echo "unknown mode: $mode" >&2; exit 2 ;;
esac
