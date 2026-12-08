# Art and Artist

The film crew network: the Android and iPhone apps and the website
(www.artandartist.co.in), all from one Flutter codebase, on Supabase and Clerk.
There is no separate API server: the apps talk to Supabase directly, and the
database's access rules decide what each person may read and write.

```
mobile/      Flutter app (Android, iPhone, web): Riverpod, go_router, Clerk, Supabase, Sentry
supabase/    Postgres migrations (access rules, search, storage, live updates) and Edge Functions
hosting/     The website on Vercel: vercel.json, the Clerk sign-in relay, public pages, sitemap
docs/        Launch steps, testing, legal texts (docs/legal → in-app text and docs/site pages), audits
qa/          Browser checks for the website (qa/web) and the security tests (qa/security)
scripts/     Website build, release and rollback; Windows setup
.github/     CI for the app and the website, and an uptime check
```

What each part does, and why: [Techstack.md](Techstack.md). The latest audit:
[docs/audit/2026-12-07.md](docs/audit/2026-12-07.md).

## How it fits together

```
 App or website ──(Clerk session token)──► Supabase: Postgres with row-level security,
     │                                      storage, live updates, Edge Functions
     │                                      (account, push, nightly clean-up)
     ├──► Firebase Cloud Messaging (phone notifications)
     └──► Sentry (crash reports, no personal data)

 Website only: Vercel serves the build; /api/clerk relays sign-in to clerk.artonym.in;
 /person/…, /org/…, /opportunity/…, /project/… get public cards for search engines.
```

- **Sign-in:** Clerk (production instance `clerk.artonym.in`). Supabase accepts only
  tokens from it (`private.requesting_user_id()`), so every access rule knows the caller.
- **Data:** each table has row-level security; actions that span tables or need checks
  (credits, house teams, chats, account deletion) are security-definer functions.
- **Messages** are stored encrypted (Supabase Vault key) and opened only for chat members.

## Secrets (never commit)

| File | Holds |
|---|---|
| `mobile/env/prod.json`, `mobile/env/dev.json` | The app's public settings: Supabase URL and publishable key, Clerk publishable key, Sentry address (start from `dev.example.json`) |
| `ops/secrets.env` | Server-side keys used by scripts and checks: Supabase service role, Clerk secret, Vercel token |
| `mobile/android/key.properties`, `upload-keystore.jks` | Android release signing (never regenerate the keystore) |
| Firebase service account, iOS `.p8` / signing key | Kept outside the repository |

## Running and testing

```powershell
cd mobile
flutter run --dart-define-from-file=env/dev.json     # app on a device or emulator
flutter analyze; flutter test                        # code checks and widget tests
```

```bash
node --test "qa/web/checks/*.test.mjs"   # website functions
node qa/security/attack.mjs              # cross-account attacks on production (all must be blocked)
node qa/security/flows.mjs               # normal member actions on production (all must work)
```

The security tests make throwaway accounts that never finish signing up, and delete them.
Database changes: add a file to `supabase/migrations/`, then `npx supabase db push --remote`.

## Releasing

- **Website:** `bash scripts/release-web.sh` checks the code, builds, tests the exact build
  locally, publishes, tests the live site and rolls back by itself if that fails
  (details in `scripts/deploy-web.sh`).
- **Android:** `flutter build appbundle --release --dart-define-from-file=env/prod.json`,
  then upload to Google Play. **iPhone:** built on Codemagic (`codemagic.yaml`).
- Store and account steps that need the owner: [docs/LAUNCH.md](docs/LAUNCH.md).

## CI (GitHub Actions)

- `mobile-ci.yml`: formatting, analysis and tests; then an Android App Bundle and an unsigned iPhone build.
- `web-ci.yml`: website function tests and a web build.
- `web-uptime.yml`: checks the live site every 30 minutes.

Repository settings needed: secrets `SUPABASE_PUBLISHABLE_KEY`, `SENTRY_DSN_MOBILE`;
variables `SUPABASE_URL`, `CLERK_PUBLISHABLE_KEY`.
