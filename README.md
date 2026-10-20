# Artonym — Art & Artist App

Monorepo for the Artonym mobile app (Flutter, iOS + Android) and its backend.

```
mobile/      Flutter 3.x app — Riverpod, go_router, Dio, Hive (offline cache), Clerk, Sentry, Razorpay
backend/     FastAPI API + Celery workers (Redis), Clerk JWT auth, Supabase service client
supabase/    Postgres migrations (RLS, full-text search, storage, realtime) + seed data
postman/     API collection + local environment (also run in CI via Newman)
.github/     CI for mobile & backend, Cloud Run deploy
scripts/     setup-windows.ps1 (toolchain + workspace bootstrap)
```

## Architecture

```
 Flutter app ──(Clerk session JWT)──► FastAPI on Cloud Run ──► Supabase Postgres (service role)
     │                                     │      │
     │                                     │      └─► Redis (Memorystore) ◄── Celery worker pool
     │                                     ├─► Razorpay (orders, signature checks, webhooks)
     │                                     └─► DigiLocker (OAuth2 + PKCE)
     └──(same Clerk JWT)──► Supabase directly: realtime feed + public reads, protected by RLS
```

- **Auth:** Clerk owns sign-in. Supabase is configured to accept Clerk tokens via
  [third-party auth](https://supabase.com/docs/guides/auth/third-party/clerk), so RLS
  policies use `auth.jwt()->>'sub'` (the Clerk user id) via `public.requesting_user_id()`.
  FastAPI verifies the same token against Clerk's JWKS (`backend/app/core/security.py`).
- **User sync:** Clerk `user.*` webhooks → `/webhooks/clerk` → Celery task → `public.profiles`.
- **Payments:** the backend creates the order, the app opens Razorpay checkout, the backend
  verifies the signature, and the `payment.captured` webhook sets the final status.
- **Verification:** the backend builds the DigiLocker authorize URL. DigiLocker redirects to the
  backend callback, which marks the profile verified and deep-links back to
  `artonym://verification/complete`.
- **Offline:** repositories are network-first and fall back to JSON cached in Hive.

## First-time setup (Windows)

This machine has no toolchain yet. The script installs Git, Python 3.12, Node LTS,
Docker Desktop, the Google Cloud SDK, Android Studio and Flutter stable (via winget and
git). It then generates the native `android/` and `ios/` folders, creates the Python venv,
copies the env templates and runs `git init`:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup-windows.ps1
```

Docker Desktop may need WSL 2 and a reboot. Then run `flutter doctor` and
`flutter doctor --android-licenses`.

> **iOS:** you need macOS with Xcode to build and run iOS. On Windows, develop on Android;
> the `build-ios` CI job compiles iOS on a macOS runner.

## Accounts and keys to create

| Service | What to do | Where it goes |
|---|---|---|
| Supabase | Create a project. Under Authentication → Third-party auth, add **Clerk**. | `SUPABASE_URL`, service role key → `backend/.env`. URL and publishable key → `mobile/env/dev.json` |
| Clerk | Create an app and enable the Supabase integration (it adds the `role` claim). Add a webhook to `/webhooks/clerk` for `user.created`, `user.updated` and `user.deleted`. | Publishable key → mobile. `CLERK_ISSUER` (Frontend API URL) and webhook secret → backend |
| Sentry | Create two projects: Flutter and Python/FastAPI. | `SENTRY_DSN` in mobile and backend |
| Razorpay | Get test-mode keys and a webhook to `/webhooks/razorpay` for `payment.*` events. | `RAZORPAY_*` → backend |
| DigiLocker | Apply for partner access. The client stays disabled until credentials are set. | `DIGILOCKER_*` → backend |

## Running locally

```powershell
# Database: local Supabase stack (Postgres, Storage, Realtime) via the Supabase CLI
npx supabase init          # once; keeps the existing migrations/
npx supabase start
npx supabase db reset      # applies migrations + seed.sql
```

For local Clerk tokens, add this to `supabase/config.toml`:

```toml
[auth.third_party.clerk]
enabled = true
domain = "your-app.clerk.accounts.dev"
```

```powershell
# Backend: API on http://localhost:8000 (docs at /docs), Celery worker, Redis
docker compose up --build

# Mobile (Android emulator reaches the host at 10.0.2.2)
cd mobile
flutter run --dart-define-from-file=env/dev.json
```

VS Code launch configurations for the app, the API and the worker are in `.vscode/launch.json`.

## Tests

```powershell
cd mobile;  flutter analyze; flutter test
cd backend; .venv\Scripts\activate; ruff check .; pytest
npx newman run postman/artonym.postman_collection.json -e postman/local.postman_environment.json
```

## CI/CD (GitHub Actions)

- `mobile-ci.yml`: format check, analyze, test, then a release Android App Bundle and an unsigned iOS build.
- `backend-ci.yml`: ruff, pytest with coverage, Newman smoke tests against a live server, Docker build.
- `backend-deploy.yml`: on `main`, builds an image to Artifact Registry, deploys the API as a Cloud Run
  **service** and Celery as a Cloud Run **worker pool**. Both run in `asia-south1` and reach
  Memorystore Redis over Direct VPC egress.

Configure these in the GitHub repo settings:

- **Secrets:** `GCP_WORKLOAD_IDENTITY_PROVIDER`, `GCP_DEPLOY_SERVICE_ACCOUNT`, `SUPABASE_PUBLISHABLE_KEY`, `SENTRY_DSN_MOBILE`
- **Variables:** `GCP_PROJECT_ID`, `GCP_RUNTIME_SERVICE_ACCOUNT`, `GCP_VPC_NETWORK`, `GCP_VPC_SUBNET`,
  `REDIS_URL`, `SUPABASE_URL`, `CLERK_ISSUER`, `CLERK_PUBLISHABLE_KEY`, `API_BASE_URL`,
  `RAZORPAY_KEY_ID`, `DIGILOCKER_REDIRECT_URI`
- **GCP Secret Manager:** `supabase-service-role-key`, `clerk-webhook-secret`, `sentry-dsn-backend`,
  `razorpay-key-secret`, `razorpay-webhook-secret`

**Vercel** is not set up, since there is no web frontend yet. If you add one (for example a
Flutter web build or a Next.js admin), deploy that folder as its own Vercel project.

## Still to do

- **Deep links:** register the `artonym://` scheme for the DigiLocker return. Add an Android
  intent-filter and iOS `CFBundleURLTypes` once `android/` and `ios/` exist, then add a go_router route.
- **Payments:** derive `amount_paise` on the server from what is being bought. Right now the client sends it (see the TODO in `schemas/models.py`).
- **DigiLocker:** confirm the endpoint paths and response fields against your partner specification (`services/digilocker.py`).
- **Thumbnails:** implement `artworks.generate_thumbnail` (`workers/tasks.py`).
- **Release signing:** add an Android keystore and iOS certificates (for example fastlane) for store releases.
