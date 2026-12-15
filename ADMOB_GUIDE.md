# Ads in Captain's Call: AdMob and Firebase setup

Written 15 December 2026. The app code is done. These are the steps only you can do, in order. Ads stay off for
players until step 7.

## Where ads show

| Ad | Where | When |
|---|---|---|
| Banner | Bottom of the result page, Daily Challenge, Play Online and Transfer Market | While the page is open |
| Full-screen | On leaving a finished match | Every 2 matches, at least 3 minutes apart |

There are no ads on the home page, in team selection, at the toss or during a match.

## Step 1. Create the app in AdMob

1. Sign up at https://admob.google.com with the Google account that should be paid, and finish the payment and
   identity details.
2. **Apps → Add app → Android**. If the game is already public on Play, find it there; otherwise choose *No* for
   "listed on an app store" and link it later.
3. Open **App settings** and copy the **App ID**. It has a `~`: `ca-app-pub-1234567890123456~1234567890`.

## Step 2. Create two ad units

In **Ad units → Add ad unit**, create one **Banner** and one **Interstitial**. Copy each **ad unit ID**. These have
a `/`: `ca-app-pub-1234567890123456/1234567890`.

## Step 3. Put the App ID in the app

In `android/gradle.properties`, replace Google's test ID:

```
admobAppId=ca-app-pub-1234567890123456~1234567890
```

This is the only value that needs a new app release. Everything else is changed from Firebase.

## Step 4. Choose what ads are allowed

- **Blocking controls:** block *Gambling & betting* and any other category you don't want. Cricket apps attract
  betting and fantasy-money ads.
- **Privacy & messaging:** create the *European regulations* message (and *US state regulations*) for this app and
  publish it. Without it, players there may get no ads. The app shows the form by itself.

## Step 5. Add the settings to Firebase

1. Firebase console → **captains-call-83638** → **DevOps & Engagement → Remote Config → Parameters**.
2. **Menu (⋮) → Publish from a file → Browse**, pick `tool/remote_config_ads.json`, then **Publish**. **This replaces everything in
   Remote Config.** It was empty on 15 December 2026, so do this once, and edit single values after that.
3. Fill in `ads_banner_id_android` and `ads_interstitial_id_android` with the IDs from step 2, then **Publish
   changes**. Leave `ads_enabled` as `false` for now.

| Parameter | Starts as | What it does |
|---|---|---|
| `ads_enabled` | `false` | Turns all ads on or off |
| `ads_banner_enabled` | `true` | Banners |
| `ads_banner_screens` | `result,tournament,online,market` | Which pages have a banner |
| `ads_interstitial_enabled` | `true` | Full-screen ads |
| `ads_interstitial_every_matches` | `2` | Finished matches between full-screen ads |
| `ads_interstitial_min_gap_seconds` | `180` | Least seconds between them (the app never goes below 60) |
| `ads_max_content_rating` | `PG` | `G`, `PG` or `T` |
| `ads_banner_id_android`, `ads_interstitial_id_android` | empty | Your ad unit IDs. Empty or wrong means no ad |
| `ads_banner_id_ios`, `ads_interstitial_id_ios` | empty | For iOS, later |

Changes reach open apps within moments, and other phones the next time they open the app (up to an hour later if
they fetched recently). To try a value on some players first, add a **condition** to the parameter (app version,
country or a percentage of users).

## Step 6. Update the legal and store pages before turning ads on

1. Put the new privacy policy online. It now has an Advertising section; read it first.

   ```powershell
   firebase deploy --only hosting
   ```

2. Play Console → **App content**:
   - **Ads:** Yes, my app contains ads.
   - **Advertising ID:** Yes. Purposes: Advertising or marketing, and Analytics.
   - **Data safety:** data is now collected **and shared**. Check the answers against Google's current list for the
     Mobile Ads SDK (https://developers.google.com/admob/android/privacy/play-data-disclosure). Expect these:

   | Data type | Collected | Shared | Purpose |
   |---|---|---|---|
   | Location → Approximate location (from the IP address) | Yes | Yes | Advertising, Analytics, Fraud prevention |
   | App activity → App interactions | Yes | Yes | Advertising, Analytics, Fraud prevention |
   | App info and performance → Crash logs, Diagnostics | Yes | Yes | Advertising, Analytics, Fraud prevention |
   | Device or other IDs | Yes | Yes | Advertising, Analytics, Fraud prevention |

3. Paste the new text from `store_listing/listing.md`. The old one said "No ads".
4. **app-ads.txt:** AdMob → Apps → View all apps → app-ads.txt gives you one line. Save it as
   `hosting/public/app-ads.txt`, deploy hosting again, and set `https://captains-call-83638.web.app` as the website
   in the Play listing.

## Step 7. Test, release, turn on

1. **Never tap your own live ads:** it can get the AdMob account suspended. Debug builds (`flutter run`) always show
   Google's test ads. For release builds, first add your phone in AdMob → **Settings → Test devices**.
   To see test ads in a release build, which debug builds can't stand in for:

   ```powershell
   flutter run --release --dart-define=ADS_TEST=true
   ```

   Never upload a build made with `ADS_TEST`.
2. Raise the version in `pubspec.yaml`, build and upload to internal testing:

   ```powershell
   flutter build appbundle --release
   ```

3. In Remote Config, set `ads_enabled` to `true` **with a condition** for that app version only, and publish. Check
   the banners, then play two matches for the full-screen ad.
4. When it's right, release the version and make `true` the default value.

To stop all ads at any time, set `ads_enabled` to `false` and publish.

## If no ad shows

- New ad units can take an hour or more to start, and AdMob limits a new app's ads until its review is done. Link the
  app to its Play listing for the review.
- Check that the ID in `gradle.properties` has `~` and the IDs in Remote Config have `/`.
- A full-screen ad needs 2 finished matches, and is skipped when none has loaded.
- Run `flutter run` and look for lines starting `Ads:`, which give the reason.

## iOS, later

The iOS app has no Firebase setup yet, so it shows no ads. When you add it, create an iOS app and ad units in AdMob,
replace `GADApplicationIdentifier` in `ios/Runner/Info.plist`, add Google's current list of `SKAdNetworkItems`, and
fill in the two `_ios` parameters.
