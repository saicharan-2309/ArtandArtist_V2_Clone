# Art and Artist: Tech stack

What the app is built with, and what each part does. Current release: version 0.1.0, build 31.

## How it fits together

```
 Phone app (Flutter)
   │  signs in with Clerk, gets a session token
   │
   ├──► Supabase (with the Clerk token)
   │      Postgres database, access rules, live updates, file storage
   │      Edge Functions ──► Clerk, Firebase
   │      Nightly jobs (pg_cron) ──► Edge Functions
   │
   ├──► Firebase Cloud Messaging (notifications)
   └──► Sentry (crash reports)
```

## Phone app (Android and iPhone)

| Technology | Used for |
|---|---|
| **Flutter 3** (Dart) | One codebase for both the Android app and the iPhone app |
| **flutter_riverpod 3** | App state: who's signed in, feeds, chats, profiles |
| **go_router** | Moving between screens, the back button and deep links |
| **supabase_flutter** | Reading and writing data, live updates, and photo and video uploads |
| **clerk_flutter / clerk_auth** | Sign-in with email code, Google and Apple; keeps the session |
| **firebase_core / firebase_messaging** | Receiving notifications |
| **sentry_flutter** | Crash and error reports, with no personal data |
| **hive_ce / hive_ce_flutter** | Offline cache, so recent content shows without internet |
| **flutter_secure_storage** | Keeping sign-in secrets in the phone's secure storage (Keychain or Keystore) |
| **cryptography / cryptography_flutter** | Message encryption code |
| **cached_network_image** | Loading and caching photos |
| **video_player** | Playing videos |
| **image_picker** | Choosing photos and videos (uses the system picker, so no photo permission is needed) |
| **url_launcher** | Opening links, email and the legal pages |
| **app_links** | Opening the app from links |
| **package_info_plus** | Showing the app version in Settings |
| **lucide_icons_flutter / flutter_svg** | Icons and logos, matching the design prototype |
| **flutter_lints / flutter_test** | Code checks and automated tests |

## Backend: Supabase

| Technology | Used for |
|---|---|
| **Supabase Postgres** | The main database: people, posts, projects, houses, events, chats, messages, follows, notifications, reports |
| **Row Level Security (RLS)** | On every table, so each person can read and change only what they're allowed to |
| **Database functions (RPCs)** | Actions that need extra checks, such as creating an account, search, admin tools and deleting accounts |
| **Supabase Vault + pgcrypto** | Storing messages encrypted, using a key kept in the Vault |
| **pg_trgm** | Fast search for people and posts, tolerant of typos |
| **Supabase Realtime** (private channels) | Live delivery of messages and notifications (about 1 second) |
| **Supabase Storage** | Photos, videos and profile pictures, with size and file-type limits |
| **pg_cron** | Nightly jobs: deleting accounts 30 days after a request, and removing unused photos |
| **pg_net** | Lets the database call the Edge Functions (notifications and the nightly jobs) |
| **Third-party auth (Clerk)** | Supabase accepts Clerk sign-in tokens directly, so there are no separate Supabase logins |
| **Supabase CLI** | Database migrations (`supabase/migrations`) and deploying functions |

### Edge Functions (Deno, TypeScript)

| Function | Used for |
|---|---|
| `push` | Sends notifications through Firebase, and removes phones that no longer exist |
| `account` | Settings: phones signed in to the account, saving a verified email or phone, downloading your data |
| `purge-accounts` | Nightly: deletes accounts that are due, along with their sign-in, files and data |
| `cleanup-media` | Nightly: deletes photos that nothing uses any more |

## Outside services

| Service | Used for |
|---|---|
| **Clerk** | Sign-in and accounts: email codes, Google and Apple sign-in, sessions and signing out other phones |
| **Firebase Cloud Messaging** (project art-n-artist) | Notifications on Android, and on iPhone through Apple's notification service (APNs) |
| **Sentry** | Crash reports from the app |
| **GitHub** | Code hosting |
| **Codemagic** | Builds the iPhone app in the cloud (no Mac needed) and sends it to TestFlight |
| **App Store Connect / TestFlight** | iPhone testing and release |
| **Google Play Console** | Android release |
| **artandartist.co.in** | Website for the legal pages: privacy, terms, guidelines and account deletion |

## Building and releasing

| Technology | Used for |
|---|---|
| **Gradle + Android SDK** | Building the Android app (APK and AAB), signed with the upload keystore |
| **Xcode + CocoaPods** (on Codemagic) | Building the iPhone app |
| **GitHub Actions** | Automatic checks and test builds (`.github/workflows`) |
| **Python scripts** | Making the app icons from the 4K logo (`mobile/tool/make_icons.py`) and building the legal pages (`docs/legal`) |
| **Android emulator** (on a second PC, connected over the local network) | Testing the app |

## Built but not used by the app yet

These are in the repository for later: payments and ID verification. The current app doesn't call them.

| Technology | Intended for |
|---|---|
| **FastAPI** (Python 3.12) + **Uvicorn** | A separate server for payments and verification (`backend/`) |
| **Celery + Redis** | Background jobs for that server |
| **Docker / docker-compose** | Running that server locally |
| **Google Cloud Run** | Hosting for that server (deploy workflow ready) |
| **Razorpay** | Payments |
| **DigiLocker** | ID verification |
| **Svix** | Checking Clerk webhooks |
| **Postman / Newman** | Testing that server's API |
