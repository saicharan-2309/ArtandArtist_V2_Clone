#!/usr/bin/env bash
# Releases the website safely (docs/web/RELEASE.md). Run from the repo root
# in Git Bash:   bash scripts/release-web.sh
#
#  1. Code checks: formatting, analysis, the app's tests and the website
#     function tests.
#  2. Builds the release exactly as it will go up.
#  3. Serves that build on this computer like the live site (qa/web/
#     serve.mjs) and runs the smoke test against it.
#  4. Publishes it live.
#  5. Runs the smoke test against www.artandartist.co.in; if anything
#     fails, the previous version is put back straight away.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

step() { printf '\n== %s\n' "$*"; }

if [ -n "$(git status --porcelain -- mobile hosting docs/site supabase)" ]; then
  echo "Uncommitted changes in the app, hosting or legal pages: commit them first," >&2
  echo "so the release matches a commit (it records which one in /release.txt)." >&2
  exit 1
fi

step "1/5 Code checks"
(cd mobile && dart format --output=none --set-exit-if-changed lib test)
(cd mobile && flutter analyze)
(cd mobile && flutter test)
(cd qa/web && [ -d node_modules ] || npm ci --no-audit --no-fund)
node --test "qa/web/checks/*.test.mjs"

step "2/5 Build"
bash scripts/deploy-web.sh build

step "3/5 Smoke test on this computer"
(cd qa/web && node serve.mjs) &
server=$!
trap 'kill $server 2>/dev/null || true' EXIT
sleep 3
(cd qa/web && node smoke.mjs https://127.0.0.1:8443)
kill $server 2>/dev/null || true
trap - EXIT

step "4/5 Publish"
before="$(node scripts/vercel-live.mjs current)"
echo "Live before this release: $before"
url="$(bash scripts/deploy-web.sh upload | tail -1)"
echo "Published $url"
# After a rollback Vercel stops making new releases live by itself: make
# sure this one is (promote it if it isn't).
new_id="$(node scripts/vercel-live.mjs current)"
if [ "$new_id" = "$before" ]; then
  echo "Not live by itself (an earlier rollback): promoting it."
  bash scripts/deploy-web.sh promote "$url"
fi

step "5/5 Smoke test on the live site"
sleep 10
if ! (cd qa/web && EXPECT_RELEASE="$(git rev-parse --short HEAD)" node smoke.mjs https://www.artandartist.co.in); then
  echo "Live checks failed: putting the previous version back." >&2
  bash scripts/deploy-web.sh rollback "$before"
  exit 1
fi
echo "Released $(git rev-parse --short HEAD) to www.artandartist.co.in"
