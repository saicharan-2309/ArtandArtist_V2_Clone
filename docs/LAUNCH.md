# Launch checklist

What's left before Art and Artist goes to the Play Store, in order. Each
step says who does it. Everything else (app, database, security,
notifications, encryption) is built and tested.

## 1. Clerk: phone verification (you, 5 minutes)

In the Clerk dashboard (development instance for now; repeat in production
in step 3):

1. **User & authentication → Phone**: turn on *Phone number*. Leave
   *Require* off and don't use it for sign-in; it's only for verifying.
2. **Sessions → Customize session token**, set the claims to:

   ```json
   {"role": "authenticated", "email": "{{user.primary_email_address}}", "phone": "{{user.primary_phone_number}}"}
   ```

Then in the app: Profile → Edit → Contact → enter a number. A text should
arrive. Tell the developer if it doesn't.

## 2. Supabase Pro (you, 5 minutes)

Supabase dashboard → your project → **Settings → Billing → Upgrade to
Pro**. The free plan pauses projects left unused, has no daily backups and
small storage limits; Pro removes the pausing and adds backups and much
larger limits. Check supabase.com/pricing for the current price and
limits. Turn on **Point-in-time recovery** later, once
there are real users.

## 3. Clerk production instance (you + the developer, 30 minutes)

Development Clerk accepts test codes (424242) and shows Clerk's name on
Google sign-in. Production needs:

1. Clerk dashboard → **Create production instance**. It asks for a domain:
   use `artonym.in` and add the DNS records it lists at your domain
   registrar.
2. **Google sign-in credentials** (Google Cloud console, project
   `art-n-artist`):
   - **APIs & Services → OAuth consent screen**: app name *Art and
     Artist*, support email, logo, `artonym.in` as an authorised domain.
   - **Credentials → Create credentials → OAuth client ID → Web
     application**. Paste the *Authorized redirect URI* Clerk shows under
     **SSO connections → Google → Use custom credentials**. Copy the
     client ID and secret into Clerk there.
3. Repeat step 1 (phone settings) and the session token claims in the
   production instance, and allow the redirect
   `in.artonym.artonym://sso-callback` (**Native applications**).
4. Supabase dashboard → **Authentication → Third-party auth → Clerk**: add
   the production Clerk domain (keep the development one while testing).
5. Give the developer the production publishable key (`pk_live_...`), not in
   chat; put it in `mobile/env/prod.json` (copy `dev.example.json`,
   `APP_ENV` = `prod`). The developer builds the release with it.

## 3b. Legal pages and moderation (you, before submitting)

1. **Company details: done** (Artonym Private Limited, Hyderabad;
   support@artonym.in). To change them, edit the top of
   `docs/legal/content.py` and run `python docs/legal/build.py`. **Have a
   lawyer review the texts** (DPDP Act 2023).
2. **Publish `docs/site/`** on the Art and Artist site, artandartist.co.in
   (it currently shows the landing page for every address): add
   `privacy.html`, `terms.html`, `guidelines.html` and `delete-account.html`
   as their own pages, so `https://www.artandartist.co.in/privacy.html`
   shows the policy. Both stores ask for the privacy policy address; Apple
   also asks for a support address and Google Play for the
   account-deletion address.
3. **Moderators.** Everyone in `private.moderators` gets a phone alert for
   each new report. Your account is the first. Add others in the Supabase
   SQL editor: `insert into private.moderators (person_id) values ('<id>');`
   Open reports: `select * from private.open_reports;` Close one:
   `update reports set status = 'closed' where id = '<id>';` The stores
   expect reports handled within 24 hours.
4. **Requests to handle by hand** (the app records them; someone acts):
   - *Download your data*: `select * from data_requests where kind = 'export' and status = 'pending';`
     Email the person a copy, then set `status = 'done'`.
   - *Deletion by email* (from the web page): find their account and run
     the same deletion the app does, or ask the developer.
   - *House verification*: `select * from house_verifications where status = 'pending';`
     Documents are in the private `documents` bucket. To approve:
     `update houses set verification = 'verified', verified_at = now() where id = '<house>';`
     and `update house_verifications set status = 'approved', reviewed_at = now() where id = '<id>';`

## 4. Logo (you)

The app icon is made from the 71 × 80 logo in the app, enlarged, so it's
slightly soft. Send a large original (SVG, or a PNG at least 1024 px on a
transparent background) and run:

```
cd mobile
python tool/make_icons.py path/to/logo-1024.png
```

That rewrites every Android icon and `build/store_icon.png` (512 px, for
the Play Store).

## 5. The release key (done; you keep a copy)

Releases are signed with `mobile/android/app/upload-keystore.jks`, whose
password is in `mobile/android/key.properties`. Neither is in git. **Copy
both somewhere safe now** (a password manager, not the failing D: drive).
With Play App Signing (step 6) a lost upload key can be replaced, but it
takes days.

## 6. Google Play Console (you, about an hour, $25 once)

1. Sign up at play.google.com/console as an **organisation**, with
   tech@artonym.in. Organisation accounts need a D-U-N-S number (free,
   takes a few days to issue: apply at dnb.com first).
2. **Create app**: *Art and Artist*, app, free.
3. **Store listing**: short and full description (below), the 512 px icon,
   a 1024 × 500 feature graphic, and at least 2 phone screenshots.
4. **App content**:
   - *Privacy policy*: needs a public web address. Publish the in-app
     Privacy Policy at e.g. `artandartist.co.in/privacy`.
   - *Data safety*: see the answers below.
   - *Target audience*: 18+ (the app asks people to confirm they're 18).
   - *Content rating*: fill in the questionnaire (social networking;
     users can message each other).
5. **Testing → Internal testing**: upload the `.aab` the developer builds, add
   testers' emails, and use it for a week before going public.
6. New personal developer accounts need 12 testers for 14 days in *closed
   testing* before production; organisation accounts don't.

### Store listing draft

**Short description (80):**
Find film crew, cast and productions. Build a verified record of your work.

**Full description:**
Art and Artist is where film people find each other and build a record of
their work.

• Find cinematographers, editors, actors, sound and production people by
  craft, city and language.
• Productions post roles; show interest in one tap, with a note.
• Credits are issued by the production and accepted by you, so your
  profile shows work that's been confirmed.
• Message people and production houses. Messages are encrypted and
  open on every phone you sign in to.
• Share your work, showreel and availability; see what people you follow
  are working on.
• Events, screenings and workshops near you.

### Data safety answers

| Data | Collected | Shared | Why | Optional |
|---|---|---|---|---|
| Name, email | Yes | No | Account | No |
| Phone number | Yes | No | Verifying, matching credits | Yes |
| Photos | Yes | No | Profile, posts | Yes |
| City, craft, work history | Yes | No | App functionality | No |
| Messages | Yes, encrypted in transit and at rest | No | Messaging | — |
| Crash logs | Yes (Sentry) | No | Fixing crashes | No |
| Device ID for notifications | Yes | No | Notifications | Yes |

Encrypted in transit: yes. People can ask for deletion: yes (Settings →
Account → Delete account).

## 7. iPhone (later)

Needs an Apple Developer account (organisation, $99/year, also needs the
D-U-N-S number) and a Mac or cloud Mac to build. Already done in the
project: the app name, the sign-in return address, camera and photo
library explanations, and a privacy manifest. On the Mac:

1. Xcode: add `ios/Runner/PrivacyInfo.xcprivacy` to the Runner target
   (File, Add Files to "Runner", tick Runner).
2. Signing & Capabilities: add **Sign in with Apple** (required, since
   Google sign-in is offered; it's already switched on in Clerk) and
   **Push Notifications** with **Background Modes, Remote notifications**.
3. Firebase: add an iOS app (`in.artonym.artonym`), put
   `GoogleService-Info.plist` in `ios/Runner`, and upload an APNs key
   (Apple Developer, Keys).
4. App Store Connect, export compliance: the app uses only standard
   encryption (HTTPS; messages are encrypted on the server with AES-256,
   and very old messages are opened with standard algorithms). Answer *yes,
   it uses encryption* and pick the exemption for standard encryption;
   confirm with your adviser whether an annual self-classification report
   to the US BIS is needed.
5. App Privacy answers: match the Data safety table below (no tracking).

## 8. Before going public

- An outside security review, especially of message encryption.
- Turn on Supabase **Point-in-time recovery** and check a backup restores.
- Clerk: turn on bot protection and set allowed sign-up countries.
- Remove the sample people from the database (the developer has the list).
