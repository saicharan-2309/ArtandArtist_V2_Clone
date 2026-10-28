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

There's no Mac here, so Codemagic builds the iPhone app in the cloud and
uploads it to TestFlight. The app's side is ready; these are the account
steps, in order. Each says what to send the developer, if anything.

1. **Apple Developer Program** (developer.apple.com/programs, $99/year).
   An individual is quickest (a day or two); an organisation needs the
   D-U-N-S number. Wait for the "Welcome" email before going on.
2. **Register the app ID**: developer.apple.com → Certificates,
   Identifiers & Profiles → **Identifiers → +** → App IDs → App. Bundle ID
   *Explicit* `in.artonym.artonym`; tick **Push Notifications** and
   **Sign in with Apple**.
3. **Create the app**: App Store Connect → Apps → **+ → New App**. iOS,
   name *Art and Artist*, the bundle ID above, SKU `artonym-ios`, full
   access. Note its **Apple ID** (a number on the App Information page).
4. **API key for Codemagic**: App Store Connect → Users and Access →
   **Integrations → App Store Connect API → +**, name *Codemagic*, access
   *App Manager*. Download the `.p8` (only possible once) and note the
   Issuer ID and Key ID. Keep these to yourself; they go into Codemagic.
5. **Firebase for iPhone** (needed before the first build):
   - console.firebase.google.com → **art-n-artist → Project settings →
     General → Add app → iOS**, bundle ID `in.artonym.artonym`. Download
     `GoogleService-Info.plist`; skip the remaining Firebase steps (the app
     already has them).
   - Notifications: developer.apple.com → **Keys → +**, tick *Apple Push
     Notifications service (APNs)*, download the `.p8` and note its Key ID
     and your Team ID. Firebase → **Project settings → Cloud Messaging →
     Apple app configuration → APNs authentication key → Upload**.
6. **GitHub**: create an empty **private** repository and send the developer its
   address; the developer pushes the project. The keys and passwords stay out of
   it (they're git-ignored).
7. **Codemagic** (codemagic.io, sign up with GitHub, add the repository):
   - **Team integrations → Developer Portal → Connect**: the key from
     step 4, named exactly `art_and_artist_asc`.
   - **Code signing identities → iOS certificates → Generate
     certificate**, type *Apple Distribution*. Codemagic keeps it.
   - **Profile**: developer.apple.com → **Profiles → +** → *App Store
     Connect* → app ID `in.artonym.artonym` → the certificate Codemagic
     just made → name *Art and Artist App Store*. Then Codemagic → **Code
     signing identities → iOS provisioning profiles → Fetch profiles** and
     add it.
   - **Environment variables**, group `art_and_artist`, each marked
     *Secret*:
     - `APP_ENV_JSON`: the contents of `mobile/env/dev.json`.
     - `GOOGLE_SERVICE_INFO_PLIST`: the contents of the file from step 5.
     - `APP_STORE_APPLE_ID`: the number from step 3.
   - **Start new build** → workflow *iPhone build for TestFlight*. About
     20 minutes; it uploads to TestFlight. If it fails, send the developer the
     log (the step that went red).
8. **Encryption question**: the first build shows "Missing Compliance" in
   TestFlight. The app's messages use standard end-to-end encryption, so
   answer that it uses encryption, with standard algorithms. (Apple asks
   for each new build until the answer is saved in the app's settings.)
9. **Ask the developer to deploy the `push` function**: it now adds the iPhone
   sound and groups a conversation's notifications.
10. **TestFlight** (App Store Connect → your app → TestFlight):
    - *Internal testing*: people on your App Store Connect team (Users and
      Access), up to 100, no review. Good for a first look yourself.
    - *External testing*, for friends: **+** next to External Testing,
      group "Friends", add the build. Fill in *Test Information*: what to
      test, a feedback email, and a **sign-in for Apple's reviewer**:
      email `review+clerk_test@artonym.in`, code `424242` (a Clerk test
      address; no real email is sent). Submit for Beta App Review (about a
      day). Then **Enable Public Link** and send it to friends. They
      install Apple's **TestFlight** app and open the link.
    - Apple may also ask for a **privacy policy address**; publish
      `docs/site/` first (LAUNCH.md step 2) and use its `privacy.html`.

**Signing in on iPhone:** Google and email work as on Android. "Continue
with Apple" goes through Clerk: check **Clerk Dashboard → Configure → SSO
connections → Apple** is on; if it isn't, turn it on or friends can use
email or Google.

**New versions**: the developer commits, you press **Start new build** in
Codemagic (or the developer can, once the repository is connected). Testers get
the update in TestFlight.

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
