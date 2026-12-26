# Publishing Captain's Call on Google Play: step by step

Written 10 December 2026. Commands are for PowerShell on Windows, run from `D:\Softwares\captains_call`.

## What is already done in the code

| | |
|---|---|
| App id | `com.captainscall.game` (permanent once uploaded) |
| Version | `1.0.0+1` in `pubspec.yaml` (name 1.0.0, code 1) |
| Release signing | `android/app/build.gradle.kts` reads `android/key.properties`. Without it, release builds are signed with the debug key, which Play rejects |
| Account deletion | Profile → **Delete account** calls the new `deleteAccount` Cloud Function (`functions/src/cc/account.ts`). Play requires this for apps with sign-in |
| Privacy policy and deletion page | `hosting/public/privacy.html` and `delete-account.html`, set up for Firebase Hosting in `firebase.json` |
| Store text and graphics | `store_listing/` (listing text, 512 px icon, 1024×500 feature graphic) |

## ⚠ Read this first: real player names

The game uses real international cricketers' names (player cards show initials, not photos). Google Play can
remove apps that use real people's names in a way that suggests endorsement (Impersonation and Intellectual
Property policies). Stats and names used factually are lower risk than photos, but before a public release
consider a licence or fictional names with the same records, and never suggest the players or their boards
endorse the game.

---

## Step 1. Create your upload key (once, keep it forever)

```powershell
keytool -genkey -v -keystore D:\keys\captains_call_upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Choose a strong password and answer the name questions. Then back up the `.jks` file and the password
somewhere safe (a password manager plus a second copy off this PC). Keep it out of the project folder.

Create `android\key.properties` (already ignored by git):

```
storePassword=YOUR_PASSWORD
keyPassword=YOUR_PASSWORD
keyAlias=upload
storeFile=D:/keys/captains_call_upload.jks
```

## Step 2. Let Google sign-in work with the release key

Google sign-in only works for signing keys whose SHA-1 is registered in Firebase. You need to add two:
your upload key now and Google's app signing key in Step 9.

1. Print the upload key's fingerprints:

   ```powershell
   keytool -list -v -keystore D:\keys\captains_call_upload.jks -alias upload
   ```

2. Firebase console → project **captains-call-83638** → ⚙ Project settings → Your apps → the Android app
   `com.captainscall.game` → **Add fingerprint**. Paste the SHA-1 (and the SHA-256).
3. Authentication → Sign-in method → Google is enabled and has a support email.
4. Download the new `google-services.json` and replace `android\app\google-services.json`. Today's file has
   no OAuth clients in it, so download a fresh copy after adding the fingerprints.

## Step 3. Put the privacy policy and deletion page online

1. In `hosting\public\privacy.html` and `hosting\public\delete-account.html`, replace every `SUPPORT_EMAIL`
   with the email players should write to (it becomes public).
2. Deploy hosting and the new `deleteAccount` function:

   ```powershell
   firebase deploy --only "hosting,functions:deleteAccount"
   ```

3. Check that these open in a browser. You'll paste them into Play Console:
   - `https://captains-call-83638.web.app/privacy.html`
   - `https://captains-call-83638.web.app/delete-account.html`
4. Test it: sign in on a phone with a spare Google account, Profile → Delete account, then check in the
   Firebase console that the user and `users/{uid}` are gone.

## Step 4. Build the release bundle

For each new upload, raise the number after `+` in `pubspec.yaml` (`1.0.0+1` → `1.0.1+2`). Play refuses a
version code it has already seen.

```powershell
flutter clean
```

```powershell
flutter build appbundle --release
```

The file is `build\app\outputs\bundle\release\app-release.aab`. Check that it's signed with your key, not
the debug key (the output should show `CN=` with your name, not `CN=Android Debug`):

```powershell
keytool -printcert -jarfile build\app\outputs\bundle\release\app-release.aab
```

Before uploading, install a release build on a real phone and play one match of each mode:

```powershell
flutter run --release
```

## Step 5. Create a Google Play developer account

1. Go to https://play.google.com/console and sign up. It costs US$25 once.
2. Choose **Personal** (just you) or **Organization** (needs a D-U-N-S number).
3. Verify your identity and a phone number. This can take a few days.

**New personal accounts must run a closed test first:** at least 12 testers opted in for 14 days in a row
before you can apply for production. Line up 12+ friends with Android phones and Gmail addresses now.

## Step 6. Create the app

Play Console → **Create app**:

- App name: `Captain's Call: T20 Cricket`
- Default language: English (United Kingdom) or English (India)
- App or game: **Game**. Free or paid: **Free** (this can't change to paid later)
- Accept the declarations.

## Step 7. Fill in "App content" (Policy → App content)

| Section | Answer |
|---|---|
| Privacy policy | `https://captains-call-83638.web.app/privacy.html` |
| App access | *All or some functionality is restricted*. Add instructions: "Quick Play needs no login. Daily Challenge, My Club and online play need any Google account; reviewers can sign in with their own." |
| Ads | **Yes** once ads are turned on (see `ADMOB_GUIDE.md`). *No* is right only while `ads_enabled` is false |
| Advertising ID | Yes, the app uses it. Purposes: Advertising or marketing; Analytics |
| Content rating | Fill in the IARC questionnaire: category Game; no violence, sex, drugs, swearing or real-money gambling; users interact online (opponents see team names, no chat); no purchases. Expect *Everyone* / *3+* |
| Target audience | 13+ or 18+ (choosing under 13 brings the stricter Families policy) |
| News app | No |
| Data safety | See below |
| Government app / Financial features / Health | No / None / None |
| Account deletion | Yes, users can create accounts. Deletion URL: `https://captains-call-83638.web.app/delete-account.html` |

### Data safety answers

- Does the app collect or share user data? **Yes, collects. Not shared** with third parties (Firebase is a
  service provider, which doesn't count as sharing).
- Encrypted in transit: **Yes**. Users can request deletion: **Yes**.
- Data types:

| Data type | Collected | Required? | Purpose |
|---|---|---|---|
| Personal info → Name | Yes | Optional (only when signing in) | Account management, App functionality |
| Personal info → Email address | Yes | Optional | Account management |
| Personal info → User IDs | Yes | Optional | Account management, App functionality |
| App activity → Other actions (game progress, matches) | Yes | Optional | App functionality |
| App activity → App interactions | Yes (Firebase Analytics) | Required | Analytics |
| Device or other IDs | Yes (Firebase Analytics app-instance id) | Required | Analytics |

With ads on, the answers change: data **is shared** (with Google AdMob), and you add the rows in
`ADMOB_GUIDE.md`, step 6.

If you'd rather not declare analytics, remove `firebase-analytics` from `android/app/build.gradle.kts`.
The game doesn't use it directly.

## Step 8. Store listing (Grow → Store presence → Main store listing)

Use `store_listing/listing.md` for the text, plus:

- App icon: `store_listing/app_icon_512.png`
- Feature graphic: `store_listing/feature_graphic_1024x500.png`
- Phone screenshots: the eight in `store_listing/screenshots/`, in order. The alt text for each is in `listing.md`.
- Preview video: `store_listing/preview_video.mp4`, through YouTube. The steps are in `listing.md`.
- Category: Games → Sports. Contact email: your support email. Website: `https://captains-call-83638.web.app`.

## Step 9. Upload to internal testing first

1. Testing → **Internal testing** → Create new release.
2. Accept **Play App Signing** (Google keeps the final signing key; your upload key only proves uploads are yours).
3. Upload `app-release.aab`, add the release notes from `listing.md`, Save → Review → Roll out.
4. Testers tab: create an email list (yourself first), copy the opt-in link, open it on your phone and install.
5. **Important:** Test and release → **App integrity** → App signing → copy the **App signing key** SHA-1 and
   SHA-256, add them to Firebase (as in Step 2), then download `google-services.json` again and rebuild.
   Without this, Google sign-in fails for everyone who installs from Play.

## Step 10. Closed test (required for new personal accounts)

1. Testing → **Closed testing** → create a track, add a Google Group or email list of 12+ testers.
2. Promote the internal release, or upload a new one, and roll it out.
3. Send testers the opt-in link. They must stay opted in for **14 days in a row**. Ask them to actually play
   and send feedback.
4. After 14 days, the Dashboard offers **Apply for production access**: answer the questions about your test.
   Google usually replies within about a week.

## Step 11. Production release

1. Production → Create new release → add the tested bundle (or promote it from closed testing).
2. Countries: start with India (the home market) or choose all.
3. Optional: a staged rollout of 20% → 50% → 100%.
4. Send for review. The first review usually takes from a few days to about a week. Fix any issues in the
   Publishing overview and resubmit.
5. Once the game is public, set `RELEASED = true` in `hosting/public/play.html` and run
   `firebase deploy --only hosting`. Every share in the app links to that page (`/play`); until then its button opens
   the tester opt-in, which works only for people on your tester list.

## App Check (blocks calls that don't come from the app)

The app has App Check from the version after 1.0.16 (`lib/app_check.dart`), but the server doesn't demand it yet.
Do these in order. Turning it on too early locks players on older versions out of online play, the club and Daily
Challenge.

1. **Play Console:** Test and release → App integrity → Play Integrity API → **Link Cloud project** →
   `captains-call-83638`.
2. **Firebase console:** App Check → Apps → `com.captainscall.game` → **Play Integrity** → add the SHA-256 of the
   **App signing key** from Play (Step 9.5) → Save.
3. **Release the new version.** Install it from the Play internal test, as an APK copied to the phone can't pass the
   check. Open the club and play an online match.
4. **Debug builds:** run one, find the debug token in the log (search for `DebugAppCheckProvider`), and add it in
   App Check → Apps → ⋮ → **Manage debug tokens**. Keep it private: it lets anyone past the check.
5. **Watch App Check → APIs** until nearly all Cloud Firestore requests are *verified*, which means players have updated.
6. **Turn it on for the functions:** set `ENFORCE_APP_CHECK = true` in `functions/src/cc/caller.ts`, then
   `firebase deploy --only functions`.
7. **Turn it on for the database:** App Check → APIs → Cloud Firestore → **Enforce**.

If something goes wrong, undo 6 and 7 the same way. It takes effect within minutes, without an app update.

## Each update after that

1. Raise the version in `pubspec.yaml` (for example `1.0.1+2`).
2. If server rules change, deploy the functions **before** the app update reaches phones.
3. Run `flutter build appbundle --release`, upload to internal testing, check it, then promote to production.

## Checklist

- [ ] Upload keystore made and backed up; `android/key.properties` created
- [ ] Upload key SHA-1/SHA-256 added in Firebase; new `google-services.json`
- [ ] `SUPPORT_EMAIL` replaced; hosting and `deleteAccount` deployed; deletion tested
- [ ] Decision made on real player names
- [ ] Version bumped; signed `.aab` built; release build tested on a phone
- [ ] Play developer account verified
- [ ] App content: privacy, access, ads, rating, audience, data safety, account deletion
- [ ] Store listing: text, icon, feature graphic, screenshots
- [ ] Internal test installed; app signing key SHA-1 added in Firebase; sign-in works from the Play install
- [ ] App Check set up (steps 1 to 4); enforced once players have the version with it (5 to 7)
- [ ] Closed test with 12+ testers for 14 days; production access granted
- [ ] Production release submitted
- [ ] `RELEASED = true` in `hosting/public/play.html` once the game is public; hosting deployed
