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

1. **Apple ID**: appleid.apple.com → *Create your Apple ID* (or use the
   one from an iPhone). Turn on **two-factor authentication**; Apple
   requires it.
2. **Apple Developer Program** (about ₹8,700 / $99 a year). Easiest from
   an iPhone: install Apple's **Apple Developer** app → Account → *Enroll
   Now*; it checks a government ID and takes card payment. Or
   developer.apple.com/programs/enroll on a computer.
   - *Individual*: your own name shows as the seller; approved in a day or
     two.
   - *Organisation* (Artonym's name shows): needs the company's D-U-N-S
     number and a company website/email; a week or more.
   Wait for the "Welcome to the Apple Developer Program" email.
3. **Register the app ID**: developer.apple.com/account → Certificates,
   Identifiers & Profiles → **Identifiers → +** → App IDs → App. Description
   *Art and Artist*, Bundle ID *Explicit* `in.artonym.artonym`; tick **Push
   Notifications** and **Sign in with Apple** → Continue → Register.
4. **Create the app**: appstoreconnect.apple.com → Apps → **+ → New App**.
   iOS, name *Art and Artist* (if taken, *Art and Artist by Artonym*),
   language English, the bundle ID above, SKU `artonym-ios`, full access.
   Then App Information → note the **Apple ID** (a 10-digit number).
5. **API key for Codemagic**: App Store Connect → Users and Access →
   **Integrations → App Store Connect API** (request access the first
   time) → **+**, name *Codemagic*, access *App Manager*. Download the
   `.p8` (only possible once; keep it in `C:\Users\AKSHAY\dev\keys`) and
   note the **Issuer ID** and **Key ID**.
6. **Push notifications key**: developer.apple.com → **Keys → +**, name
   *Push*, tick *Apple Push Notifications service (APNs)* → Continue →
   Register → download the `.p8` (also once only; keep it in `dev\keys`).
   Note its **Key ID** and your **Team ID** (top right of the page).
7. **Firebase for iPhone**: console.firebase.google.com → **art-n-artist →
   ⚙ Project settings → General → Add app → iOS**, bundle ID
   `in.artonym.artonym` → Register → download `GoogleService-Info.plist`;
   skip the remaining Firebase steps. Then **Project settings → Cloud
   Messaging → Apple app configuration → APNs authentication key →
   Upload**: the `.p8` from step 6 with its Key ID and Team ID.
8. **Codemagic** (codemagic.io → sign up with GitHub; the code is in
   `github.com/akshay-varma-22/Art-and-Artist-V2`):
   - **Add application** → GitHub → *Art-and-Artist-V2* → *Flutter App*.
   - **Integrations** (personal: user settings; team: Team settings) →
     **Developer Portal → Connect**: name exactly `art_and_artist_asc`,
     the Issuer ID, Key ID and `.p8` from step 5.
   - The app's **Environment variables** tab: add each of these with group
     `art_and_artist`, ticked **Secure**:
     - `APP_ENV_JSON`: the contents of `mobile/env/dev.json`.
     - `GOOGLE_SERVICE_INFO_PLIST`: the contents of the file from step 7
       (open it in Notepad).
     - `APP_STORE_APPLE_ID`: the number from step 4.
     - `CERTIFICATE_PRIVATE_KEY`: the contents of
       `C:\Users\AKSHAY\dev\keys\ios-signing-key.pem` (Notepad), including
       the BEGIN/END lines.
   - The build makes the Apple certificate and App Store profile itself;
     nothing to create on Apple's site.
   - **Start new build** → branch `main` → *iPhone build for TestFlight*.
     About 20 minutes; it uploads to TestFlight. If it fails, send the developer
     the last lines of the step that went red.
9. **Encryption question**: the first build shows "Missing Compliance" in
   TestFlight. The app's messages use standard end-to-end encryption, so
   answer that it uses encryption, with standard algorithms. (Apple asks
   for each new build until the answer is saved in the app's settings.)
10. **Ask the developer to deploy the `push` function**: it now adds the iPhone
   sound and groups a conversation's notifications.
11. **TestFlight** (App Store Connect → your app → TestFlight):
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
