# Version 1 vs Version 2 — code comparison, 10 December 2026

Version 1: `Artonym/art-and-artist-flutter` (179 commits, last 14 Nov 2026) and
`Artonym/art-and-artist-backend` (152 commits, last 14 Oct 2026), read only — nothing was run,
changed or pushed. Version 2: this repository. No secret value from Version 1 was printed or
copied.

## How each is built

| | Version 1 | Version 2 |
|---|---|---|
| Back office | Own server (Python FastAPI on Cloud Run, Mumbai) + Redis + Google Cloud Storage, over a Supabase database reached with full-access credentials | Supabase directly: database access rules, functions, storage; no own server |
| Who checks permissions | The server's code, endpoint by endpoint | The database itself, on every row (row-level security) |
| Notifications | Novu (push, and can send email) | Firebase push |
| Running cost | About ₹9,000 a month on Google Cloud (Redis ₹7,500, VMs ₹1,700) | About ₹0 today (free plans) |

## Security

| Area | Version 1 | Version 2 |
|---|---|---|
| Sign-in check | ✅ Clerk tokens verified (RS256, issuer, expiry) | ✅ same, and only the production issuer is accepted |
| Secrets in code | ❌ **A real Supabase service-role key** (full database access) committed in `.env` on 29 Jan 2026 ("Backup my current work", a6fa2c4); removed later but still in git history | ✅ none in any commit |
| Members' email and phone | ❌ **`GET /user/{id}/profile` and `/user/clerk/{id}/profile` need no sign-in and return email, phone and notification token** for any user | ✅ never shown to anyone (tested) |
| Admin actions | ❌ **`PUT /taxonomy` and `POST /taxonomy/sync-file` ("admin endpoint") need no sign-in**: anyone can replace the craft and category lists; any signed-in user can read the daily analytics reports | ✅ admin-only functions refuse members (tested) |
| Stored files | ⚠️ `GET /storage/content?path=…` serves any stored file without sign-in to whoever knows its path (chat attachments are encrypted; other files are not) | ✅ photos public by design; documents and exports private |
| Other members' data | ✅ update, delete, chats and messages check ownership or membership | ✅ enforced by the database (34 cross-account attacks blocked) |
| Messages | ⚠️ End-to-end encryption on the phone (P-256 + AES-256-GCM) — **but each phone uploads its private key to the server as a "backup" in plain text** (`user_key_backups.private_key`), so the server (and anyone with database access, e.g. the leaked key) can decrypt every message; messages fall back to unencrypted when the other person has no key | ⚠️ Encrypted at rest with a key kept in Supabase Vault, readable only by chat members through the database rules; not end-to-end, by design (chats on every phone and the website) |
| Moderation | ❌ Members can report, but there is no moderator role or tool to review reports | ✅ moderators, Reports screen, remove/warn/close, reporter thanked |
| Content filter | ❌ none found | ✅ slurs and explicit terms refused everywhere |
| Rate limits | ✅ messages and shares (Redis) | ✅ posts, roles, messages, searches, houses, invites (database) |
| Payments | ✅ Razorpay signature verified | — no payments |
| Account deletion | ✅ in app (immediate) | ✅ in app and on the web, 30-day restore, Apple sign-in revoked |
| Backups | Supabase (plan unknown) | ❌ free plan: **no backups** until Supabase Pro |

## Features in Version 1 that Version 2 doesn't have

| Feature | Notes for Version 2 |
|---|---|
| **Comments on posts** | The database table, rules and word filter already exist in V2; only the screens are missing |
| **Photos and files in chat** | V2 chats are text only |
| **Links that open the app** (Android App Links, iOS Universal Links via `/.well-known/…`) | V2's shared links open the website |
| **Email** (welcome, notifications, via Novu) | V2 sends phone notifications only |
| **Blogs** (write, feature, read) | Not in V2 |
| **Premium / payments** (Razorpay) | Not in V2 |
| **Online status, unread counts by chat in real time** (WebSocket + Redis) | V2 has live chat updates, no "online" indicator |
| **Camera capture, image cropping, Instagram import** | V2 picks from the gallery (camera for photos) |
| **Usernames** (`check-username`), edit post, app analytics events, client error logs | V2 has none of these (Sentry covers errors) |

## Features in Version 2 that Version 1 doesn't have

Verified credits issued by productions and accepted by people; production houses with teams
(invitations) and their own pages; projects, events, film reviews, availability; a website
(with public profile cards for Google and link previews); moderation tools and a content filter;
data export; public-card opt-out; account restore within 30 days.

## For Version 1, if it is still live (tell the developer)

1. Treat the committed Supabase service-role key as leaked: create a new one and retire the old
   (Supabase → Project settings → API keys) — the repository history keeps the old one.
2. Require sign-in on `/user/{id}/profile` and `/user/clerk/{id}/profile`, and never return email,
   phone or notification token to other people.
3. Require an admin role on `PUT /taxonomy`, `POST /taxonomy/sync-file` and the analytics reports.
4. Stop uploading private keys in plain text (wrap them with a passphrase, or don't back them up).
