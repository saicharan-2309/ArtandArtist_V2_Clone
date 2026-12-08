# Checking the website

Tools in `qa/web` (install once: `cd qa/web && npm ci`, and for Firefox and WebKit
`npx playwright-core install firefox webkit`). Screenshots go to `qa/web/out/shots`.

| What | How |
|---|---|
| Serve a build like the live site | `node serve.mjs` (needs `bash scripts/deploy-web.sh build` first) |
| Smoke test (local or live) | `node smoke.mjs https://127.0.0.1:8443` / `node smoke.mjs https://www.artandartist.co.in` |
| Website function tests | `node --test "qa/web/checks/*.test.mjs"` |
| Drive the app step by step | `node web.mjs open … tap "label" … shot name` (see the file's header) |
| Signed-in screens, per browser | `PROFILE=walk node web.mjs open ticket`, then `BROWSER=edge\|firefox\|webkit PROFILE=walk node walk.mjs` |
| Accessibility: unnamed controls | `PROFILE=walk node a11y.mjs` |
| Accessibility: keyboard | `PROFILE=walk node keys.mjs` (Tab order, top bar reachable, Enter works) |
| Speed (slow phone and broadband) | `node speed.mjs https://www.artandartist.co.in/` |
| Crash reports reach Sentry | build with `--dart-define=SENTRY_SELFTEST=true`, open it, and watch for a 200 from `ingest.us.sentry.io` |

`ticket` signs in a production test account (`webtest-…@artonym.in`). Hide it from
search while testing, and **always delete it afterwards**:
`node qa/web/tools/purge.mjs <user id> --yes`, plus deleting the Clerk user.

## Manual checklist before a big release

- [ ] Sign in with Google, Apple and an email code; sign out.
- [ ] A shared profile link opened signed out shows the card, then the right page after sign-in.
- [ ] Home, Discover, Messages, Notifications, a profile, a house, a role, Settings.
- [ ] Post, comment, like, save; send and receive a message (two accounts).
- [ ] Light and dark mode; a window under 1000 px wide (phone layout); browser zoom 200%.
- [ ] Keyboard only: Tab through Home, open Discover with Enter.
- [ ] Safari on a Mac or iPhone (WebKit here is close, not the same).
