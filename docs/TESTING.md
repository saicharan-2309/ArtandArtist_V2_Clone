# Testing with friends

How to get Art and Artist onto friends' phones before launch. Android
works today; iPhone needs an Apple Developer account first.

## Android: Firebase App Distribution

The test build is `mobile/build/app/outputs/flutter-apk/app-release.apk`
(the developer rebuilds it for each new version).

**First time (5 minutes):**

1. Open console.firebase.google.com → project **art-n-artist** →
   **Release & Monitor → App Distribution** → **Get started**.
2. **Testers & Groups → Add group** "Friends", then add your friends'
   email addresses.
3. **Releases →** drag in `app-release.apk`. Add release notes, choose the
   *Friends* group, **Distribute**.

Each friend gets an email: they tap the link on their Android phone,
accept, and install. They may need to allow installing apps from that
source once. New versions show up in the same email thread.

**Optional, so the developer can upload new versions itself:** Google Cloud
console → project `art-n-artist` → **IAM** → find the service account
ending `@art-n-artist.iam.gserviceaccount.com` → **Edit** → **Add role:
Firebase App Distribution Admin**.

## iPhone: TestFlight, built by Codemagic

1. **Apple Developer Program** (developer.apple.com/programs, $99/year).
   Enrolling as an individual is quickest; an organisation needs the
   D-U-N-S number.
2. **App Store Connect → Apps → + → New App**: iOS, name *Art and Artist*,
   bundle ID `in.artonym.artonym` (register it first under Certificates,
   Identifiers & Profiles → Identifiers, with *Sign in with Apple* and
   *Push Notifications* ticked), SKU e.g. `artonym-ios`. Note the app's
   **Apple ID** (a number on the App Information page).
3. **App Store Connect → Users and Access → Integrations → App Store
   Connect API → +**: name it *Codemagic*, access *App Manager*. Download
   the `.p8` key once, and note the Issuer ID and Key ID.
4. **Put this project on GitHub** (a private repository). The developer can push
   it once you create an empty private repository and share its address.
   The secrets stay out of git (they're in `.gitignore`).
5. **codemagic.io**: sign up with GitHub and add the repository.
   - **Team integrations → Developer Portal**: add the API key from step 3,
     named `art_and_artist_asc`.
   - **Environment variables**, group `art_and_artist`:
     - `APP_ENV_JSON`: the contents of `mobile/env/dev.json`, marked secret.
     - `APP_STORE_APPLE_ID`: the number from step 2.
     - Optional: `GOOGLE_SERVICE_INFO_PLIST`, the contents of Firebase's iOS
       config file (Firebase → add an iOS app `in.artonym.artonym`), for
       notifications.
   - **Code signing identities → iOS certificates → Generate certificate**
     (type *Apple Distribution*, using the API key above). Codemagic keeps
     it and fetches the App Store profile for `in.artonym.artonym` itself.
   - **Start a build** of the *iPhone build for TestFlight* workflow. It
     takes about 20 minutes and uploads to TestFlight. The first time,
     App Store Connect asks about encryption ("Missing Compliance" on the
     build): the app's messages use standard end-to-end encryption, so
     answer that it uses standard encryption algorithms.
5b. **Notifications on iPhone** (can wait until after the first build):
   - developer.apple.com → **Keys → +**: tick *Apple Push Notifications
     service (APNs)*, download the `.p8` once, note the Key ID and your
     Team ID.
   - Firebase → project **art-n-artist** → **Project settings → Cloud
     Messaging → Apple app configuration**: upload that key. Then
     **Project settings → General → Add app → iOS**, bundle ID
     `in.artonym.artonym`, download `GoogleService-Info.plist` and paste
     its contents into Codemagic as `GOOGLE_SERVICE_INFO_PLIST`; build
     again.
   - Ask the developer to deploy the `push` function (it now includes the iPhone
     sound and grouping).
5c. **Sign in with Apple** shows on the sign-in screen; check it works in
   Clerk (**Dashboard → Configure → SSO connections → Apple**). If it isn't
   enabled there, enable it, or friends on iPhone can use email or Google.
6. **TestFlight** (App Store Connect → your app → TestFlight):
   - *Internal testing*: add up to 100 people who are users on your App
     Store Connect team. No review.
   - *External testing*: create a group, add the build, fill in what to
     test and a feedback email, and submit for Beta App Review (about a
     day). Then **enable the public link** and send it to friends. They
     install Apple's TestFlight app and open the link.

## Before inviting anyone

- **Clear the sample data** (the made-up Kiran, Aditi, Tara and friends,
  with their projects, roles and chats). Run
  `supabase/clear_samples.sql` in the Supabase SQL editor (Dashboard → SQL
  Editor → paste → Run). It keeps only Akshay's account. The sample data
  can be restored from `supabase/seed.sql`.
- Friends sign in with their own email or Google. Google's screen says
  "Clerk" until the production setup (LAUNCH.md step 3).
- With no sample data, the app starts empty: ask the first friends to fill
  in their profiles and post some work, so others have something to find.
- Feedback: a WhatsApp group works; in the app, Settings → Help and
  support → Report a problem also reaches you.
