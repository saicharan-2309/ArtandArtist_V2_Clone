# Store readiness review — 8 December 2026

Art and Artist checked against Apple's App Review Guidelines and current requirements, and
Google Play's policies (read from the official pages on 8 December 2026). Answers for the store
forms: [SUBMISSION.md](SUBMISSION.md).

✅ passes · 🔧 was weak, fixed in this review · 👤 needs the owner

## Both stores

| Rule | Status |
|---|---|
| User-generated content: **filter** objectionable material | 🔧 added: a word filter in the database refuses slurs and explicit terms in posts, comments, messages, reviews, roles, events, projects, profiles and houses (all app versions); members are told why |
| UGC: report content and people | ✅ posts, profiles, houses, roles, events, projects, reviews, chats ("⋯" → Report) |
| UGC: block abusive users, incl. in 1:1 messages | ✅ profiles, houses and chats ("⋯" → Block); hidden both ways |
| UGC: terms accepted before posting; 18+ | ✅ terms, privacy and "I'm 18 or older" at sign-up |
| UGC: timely response to reports | 🔧 moderators set up (Akshay Varma, Cholleti Teja); a Reports screen in the app (Settings → Help and support → Moderation) to remove, warn or close; the 18 Nov test report closed |
| Published contact information | 🔧 added https://www.artandartist.co.in/help; ✅ support@artonym.in in Settings → Help and support |
| In-app account deletion | ✅ Settings → Account → Delete account (deactivated at once, deleted after 30 days); ✅ web page /delete-account |
| Privacy policy in the app and on the web | ✅ in Settings and at /privacy (version 1.3, 10 Dec 2026: adds the account emails and Resend) |
| Build 37 (10 Dec launch audit fixes) | 🔧 starting without internet shows "Can't connect" instead of only the logo, and opens by itself when the connection is back; roles past their closing date no longer show "Closes in -8 days" (they leave Discover and say "Applications closed"); a collaboration posted without a cover no longer gets a stock photo; buttons are at least 44 points (48 for icon buttons) with names for screen readers; fainter text darkened to 4.5:1; "Opportunities" no longer cut off with large text; email switches in Settings → Notifications; copyright complaints section in the Terms; a store build without the upload key now fails instead of using the debug key |
| Build 38 (11 Dec) | 🔧 new people signing up with Google (or Apple) on Android came back to the sign-in options and no account was made: two parts of the app created the account at the same moment and both failed. Now one does, after checking with Clerk (tested on the emulator with a new Google account, twice, and an existing account) |
| Build 39 (11 Dec) | 🔧 Google/Apple sign-up for new people now works every time (build 38 still missed it sometimes: Clerk's state was read too early); signing out now really signs out — it no longer lands on Home while signed in, never waits on the notification clean-up, and ends the session on Clerk too (the Clerk SDK never did). Tested on the emulator: 4 new Google sign-ups in a row, full onboarding, sign out, existing-account sign-in, sign out again, reopen |
| Build 40 (12 Dec) | ✨ the launch build: everything from the update branch (typing and online dots, links that open the app, photos and videos in chat, emails) plus notifications when someone follows you and when people you follow post (each can be switched off in Settings › Notifications), documents in chat (PDF, Word, Excel, PowerPoint, text and screenplay files, up to 50 MB), and Discover no longer lists people you already follow |
| Build 41 (13 Dec) | 🐛 videos in chat send reliably (they failed on slower networks when an upload outlasted the one-minute sign-in token; files now go up by a two-hour signed upload link), and sending works like WhatsApp: progress ring, stop button, and Retry or delete when a photo, video or document isn't sent |
| Build 42 (13 Dec) | 🐛 deleting your account now sticks (it was undone a second later); people who turn off "Show me in search" are no longer listed in Discover or near you; Experience and Open to travel filters work; website links open the right page after signing in; a failed Apple or Google sign-in says so; Follow back; sharper chat photos; Unblock from a blocked profile's menu; notification permission asked after sign-up |
| Build 43 (13 Dec) | chats send photos and documents only: sending videos is switched off for now (they took too long to arrive); build 42's fixes included |
| Build 44 (14 Dec) | back from Apple or Google, a "Finishing signing in…" wait shows until you're in (it used to show the sign-in options, as if nothing happened); build 43 included |
| Legal pages before sign-in | 🔧 build 36: Terms, Privacy and Guidelines opened from the sign-in screen couldn't be closed (Back closed the app); they now open as normal pages (found in the 10 Dec launch audit) |
| Features that don't work | 🔧 the website feed's "Comment" button only opened the post (comments can't be written yet): replaced with Share |
| Push notifications not required | ✅ asked after sign-in; the app works without them |
| No payments, ads or tracking | ✅ |

## Apple App Store

| Rule | Status |
|---|---|
| Built with Xcode 26 / iOS 26 SDK (since 28 Apr 2026) | ✅ Codemagic uses the latest Xcode |
| Targets iOS 13+ | ✅ iOS 15; iPhone and iPad (the app adapts: phone layout under 600 pt, wide layout from 840 pt). App Store Connect needs iPad screenshots (13-inch) |
| 4.8 Sign in with Apple alongside Google | ✅ |
| Purpose strings | 🔧 photo library text now says photos **and videos**; camera is photos only (no microphone needed) |
| Privacy manifest (PrivacyInfo.xcprivacy) | 🔧 added user ID, messages and performance data to what it declares |
| Export compliance | 🔧 declared in the app (standard encryption only), so uploads don't stop to ask |
| 5.1.1(v) revoke Sign in with Apple tokens on deletion | 🔧 done: the nightly deletion job revokes Apple tokens; Apple accepted the key in a live check (8 Dec) |
| 2.1 Reviewer can sign in | ✅ demo account `review+clerk_test@artonym.in`, code `424242` (Clerk test mode on; private profile, hidden from members). 👤 switch Clerk test mode off after both apps are approved |
| Age rating questions (required since 31 Jan 2026) | 👤 answer in App Store Connect (answers in SUBMISSION.md) |
| App Privacy answers | 👤 enter in App Store Connect (answers in SUBMISSION.md) |
| Screenshots show the app in use | ✅ `screenshots/apple-6.9` (1290×2796); 👤 confirm the sample photos are licensed, and that one sample event names a real cinema ("PVR Juhu") |
| EU Digital Services Act trader status | 👤 only if you sell in the EU: declare it in App Store Connect, or leave EU countries out |
| Email to "Hide my email" users | 👤 if the app or Clerk ever emails people who chose Hide my email, register the sending domain under Sign in with Apple → Email Communication in the Apple Developer account |

## Google Play

| Rule | Status |
|---|---|
| Target Android 16 / API 36 (since 31 Aug 2026) | ✅ build 44 targets API 36 |
| 16 KB memory pages (from 1 Feb 2027) | ✅ all 12 native libraries in the bundle are 16 KB aligned |
| Photo and video permissions | ✅ none requested; the system picker is used |
| Signed with the upload key | ✅ CN=Art and Artist, O=Artonym (same key as before) |
| Account deletion: in app and on the web | ✅ |
| Data safety form | 👤 enter (answers in SUBMISSION.md) |
| Content rating, target audience (18+), ads, app access | 👤 enter (answers in SUBMISSION.md) |
| Feature graphic 1024×500, icon 512×512, screenshots | ✅ `feature-graphic.png`, `mobile/web/icons/Icon-512.png`, `screenshots/play` |
| New **personal** developer accounts: closed test, 12 testers, 14 days in a row | 👤 only if the Play account is personal (an organisation account is exempt) |

## What only you can do

1. **Moderation (before submitting).** Make at least one person a moderator so reports reach
   someone; I can add your account if you say so. Then look at the open report from 18 November
   (Supabase → Table editor → `reports`) and act on it.
2. **Reviewer sign-in.** Either (a) rely on open sign-up: reviewers create an account with Sign in
   with Apple or Google (allowed, but Apple sometimes asks for a demo account), or
   (b) recommended: in Clerk → Settings, turn on **test mode** for the production instance so
   `review+clerk_test@artonym.in` can sign in with code `424242`; I then set that account up with a
   full profile, hidden from search, and you put it in the review notes.
3. **Apple sign-in revocation.** Say OK to deploying the updated deletion job, and add four Supabase
   function secrets from your Sign in with Apple key (the one Clerk uses): `APPLE_TEAM_ID`,
   `APPLE_KEY_ID`, `APPLE_SERVICES_ID`, `APPLE_PRIVATE_KEY` (Supabase → Edge Functions → Secrets).
4. The store forms in SUBMISSION.md (privacy, data safety, age and content ratings, target
   audience), the screenshot photo licences, and (if it applies) Google's 14-day closed test.
