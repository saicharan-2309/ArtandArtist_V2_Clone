# Releasing the website

The website is the Flutter app built for the web, plus `hosting/` (Vercel settings,
the Clerk sign-in relay, the public pages and the sitemap). It runs on Vercel
(project `art-and-artist-app`) at www.artandartist.co.in.

## A normal release

From the repo root, in Git Bash, with everything committed:

```bash
bash scripts/release-web.sh
```

It stops at the first problem:

1. **Code checks** — formatting, analysis, the app's tests, the website function tests.
2. **Build** — exactly what goes up (`mobile/build/deploy`, with `release.txt` naming the commit).
3. **Local smoke test** — the build served like the live site (`qa/web/serve.mjs`), then
   `qa/web/smoke.mjs`: pages, security headers, legal pages, sitemap, a public card,
   the sign-in relay, and the app starting in a real browser with no errors.
4. **Publish** — to production.
5. **Live smoke test** — the same checks against www.artandartist.co.in, including that
   it runs the commit just released. If anything fails, the previous version is put back
   automatically (`vercel rollback`).

## Rolling back by hand

```bash
bash scripts/deploy-web.sh rollback
```

The previous live version comes back within seconds. Database changes are separate:
they are never rolled back by this; write a new migration instead.

## Database changes

Add a file to `supabase/migrations/` and apply it **before** releasing app code that
needs it: `npx supabase db push --remote`. Then run the security tests:
`node qa/security/attack.mjs` (every attack blocked) and `node qa/security/flows.mjs`
(every normal action works).

## Things that need care

- The privacy policy and terms come from `docs/legal/content.py`
  (`python docs/legal/build.py`). Raising `VERSION` asks every member to agree again.
- The sign-in SDK (`clerk_flutter`) is a pinned beta: test Google, Apple and email sign-in
  on the website and a phone before taking its update.
- Keys live in `ops/secrets.env` (never committed). `VERCEL_TOKEN` there publishes.
- Monitoring: Sentry (crash reports, from the website too), Vercel Analytics and Speed
  Insights (no cookies), and the `Website up` GitHub workflow every 30 minutes, which
  emails on failure.
