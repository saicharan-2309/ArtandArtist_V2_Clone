# Submitting Art and Artist to the App Store and Google Play

Everything the two stores ask for, filled in to match how the app actually works
(checked 8 December 2026). Copy the answers as they are; if the app changes, update
this file first. The readiness review behind it: [READINESS.md](READINESS.md).

## Builds

| | iPhone | Android |
|---|---|---|
| Version | 0.1.0 (build number set by Codemagic) | 0.1.0 (41) |
| Bundle / package | `in.artonym.artonym` | `in.artonym.artonym` |
| How it's built | Codemagic workflow `ios-testflight` (Xcode 26+) | `flutter build appbundle --release --dart-define-from-file=env/prod.json` |
| File | Uploaded to TestFlight by Codemagic | `mobile/build/app/outputs/bundle/release/art-and-artist-0.1.0-41.aab` (build 41; `app-release.aab` is the same file) |
| Devices | iPhone only, iOS 15+ | Android 7.0+ (API 24), targets Android 16 (API 36) |

## Store listing (both stores)

- **Name:** Art and Artist
- **Subtitle (Apple, 30 max):** The film crew network
- **Short description (Google, 80 max):** Find film crew, cast and productions. Real credits, real work.
- **Category:** Apple: Business (secondary: Social Networking) · Google: Business
- **Full description:**

  > Art and Artist is where film people find each other, work together and keep a true record of their work.
  >
  > • Find crew, cast and production houses by craft, city and language.
  > • Roles and casting calls from productions, with clear dates, place and pay. Send your interest in a tap.
  > • Credits come from productions, and you accept them — nobody can claim a film they didn't work on.
  > • A profile that shows your work: portfolio, showreel, credits and when you're available.
  > • Message people and productions directly. Messages are encrypted in transit and at rest.
  > • Production houses post roles, invite their team, and credit the people who worked with them.
  > • Events, screenings and film talk from your city.
  >
  > Art and Artist is for people aged 18 and over. Report or block anyone, any time; our team reviews reports.

- **Keywords (Apple, 100 max):** film,crew,cinematographer,casting,actor,director,editor,production,jobs,credits,telugu,hindi
- **Support URL:** https://www.artandartist.co.in/help (contact, reporting, sign-in help, data and deletion)
- **Marketing URL:** https://www.artandartist.co.in
- **Privacy policy URL:** https://www.artandartist.co.in/privacy
- **Account deletion URL (Google):** https://www.artandartist.co.in/delete-account
- **Contact email:** support@artonym.in
- **Screenshots:** `docs/store/screenshots/apple-6.9` (1290×2796, Apple's 6.9" slot) and
  `docs/store/screenshots/play` (1080×1920). Made from the app's sample mode (made-up people).

## App Review notes (Apple) / App access (Google)

> Anyone can create an account: tap "Continue with Apple" (or Google, or email) on the first screen, accept the terms, confirm you're 18 or older, and set up a short profile (name, craft, city). No invitation or payment is needed.
>
> Demo account (ready to use): on the first screen tap **Continue with email**, enter **review+clerk_test@artonym.in**, tap Continue, and enter the code **424242**. (Apple: Sign-in information → User name: review+clerk_test@artonym.in, Password: 424242, and say in the notes that the "password" is the one-time code.)
>
> What to try: Home (this week's projects and events, roles for you); Discover (people, roles, projects, posts); open a role and tap "I'm interested"; Inbox (messages with people and production houses); Profile → Edit profile; Create (+) → post, role, event or project. Report and block: open any profile or post → "⋯" → Report / Block. Account deletion: Profile → Settings → Account → Delete account.
>
> Content safety: a word filter refuses slurs and explicit terms in everything members write; reports reach our moderators, who respond within 24 hours; blocking hides people both ways. Contact: support@artonym.in.

## Apple: App Privacy (App Store Connect → App Privacy)

Tracking: **No** (no data is used to track people across other companies' apps or websites).

| Data type | Collected | Linked to the person | Used for |
|---|---|---|---|
| Contact Info → Name | Yes | Yes | App Functionality |
| Contact Info → Email Address | Yes | Yes | App Functionality; Developer's Advertising or Marketing (the opt-in "News from Art and Artist" emails) |
| Contact Info → Phone Number | Yes (optional) | Yes | App Functionality |
| User Content → Photos or Videos | Yes | Yes | App Functionality |
| User Content → Emails or Text Messages (in-app messages) | Yes | Yes | App Functionality |
| User Content → Other User Content (posts, profile, credits, roles) | Yes | Yes | App Functionality |
| Identifiers → User ID | Yes | Yes | App Functionality |
| Identifiers → Device ID (notification token) | Yes | Yes | App Functionality |
| Diagnostics → Crash Data | Yes | No | App Functionality |
| Diagnostics → Performance Data | Yes | No | Analytics |

Not collected: location (city is typed by the person), contacts, health, financial, browsing
history, search history, purchases, sensitive info, advertising data.

**Export compliance:** the app uses only standard encryption (HTTPS, and standard
algorithms for message keys), so `ITSAppUsesNonExemptEncryption` is set to NO in the app.

## Google Play: Data safety

- Collects data: **Yes** · Shares data with third parties: **No** (service providers that process
  data for us — Clerk, Supabase, Firebase, Resend, Sentry, Vercel — don't count as sharing).
- Data is encrypted in transit: **Yes** · People can request deletion: **Yes** (in the app and at
  https://www.artandartist.co.in/delete-account).

| Category → type | Collected | Optional | Purposes |
|---|---|---|---|
| Personal info → Name | Yes | Required | App functionality, Account management |
| Personal info → Email address | Yes | Required | App functionality, Account management, Developer communications (account emails, and news only if the person opts in) |
| Personal info → Phone number | Yes | Optional | App functionality |
| Personal info → User IDs | Yes | Required | App functionality, Account management |
| Photos and videos → Photos, Videos | Yes | Optional | App functionality |
| Files and docs → Files and docs | Yes | Optional | App functionality (documents sent in chats, build 40) |
| Messages → Other in-app messages | Yes | Optional | App functionality |
| App activity → Other user-generated content | Yes | Optional | App functionality |
| App info and performance → Crash logs, Diagnostics | Yes | Required | Analytics, App functionality |
| Device or other IDs | Yes | Optional (notifications) | App functionality |

## Age ratings

- **Apple** (App Information → Age Rating): user-generated content: **Yes**; messaging and chat:
  **Yes**; no violence, sexual content, gambling, contests, alcohol or drugs created by the app;
  unrestricted web access: **No**. The app itself requires 18+ (confirmed at sign-up), so choose
  the **18+** rating if the questionnaire offers a lower one.
- **Google** (Content rating, IARC): category **Social networking**; users can interact and
  share content: **Yes**; shares location: **No**; digital purchases: **No**.
  **Target audience: 18 and over only.** Ads: **No**. News app: **No**.

## Google Play: other declarations

- **Ads:** No · **Government app:** No · **Financial features:** None · **Health:** No
- **Photo and video permissions:** none requested (the system photo picker is used).
- **Foreground services, exact alarms, full-screen intents:** none.
