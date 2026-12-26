# Ads in Captain's Call: AdMob and Firebase setup

Updated 21 December 2026, during the 14-day closed test (app version 1.0.11+12). The app code is done. These are the
steps only you can do, in the order of the launch.

**The idea:** only one value, the AdMob **App ID**, is built into the app. Put the real one in the next closed-testing
build, with ads switched off in Firebase. The build that goes to production then already carries it, and on launch day
you turn ads on in the Firebase console, with no new build and no new review.

| When | What | Section |
|---|---|---|
| Now, during the closed test | AdMob account, app and ad units; Firebase parameters; Play Console declarations | Part A |
| Next closed-testing build | Real App ID in, tested with test ads, uploaded with ads still off | Part B |
| Production day | Promote the build, link the app in AdMob, app-ads.txt, turn ads on | Part C |
| After launch | Watch fill and earnings, tune from Firebase | Part D |

## Where ads show

| Ad | Where | When |
|---|---|---|
| Banner | Bottom of Play Online, the Transfer Market and the result page of online and My Club matches | While the page is open |
| Full-screen | On leaving a finished online or My Club match | Every 2 matches, at least 3 minutes apart |
| Rewarded | Daily Challenge, on *Watch ad to retry* | One for each retry |

Quick Play has no ads, and Daily Challenge only the one for a retry. There are none on the home page, in team selection, at the toss or during a match.

---

## Part A. Now, during the closed test

### A1. Create the app in AdMob

1. Sign up at https://admob.google.com with the Google account that should be paid, and finish the payment and
   identity details (tax info, address check). Payments need these, and they can take days, so start now.
2. **Apps → Add app → Android**. The game is not public yet, so answer *No* to "Is the app listed on a supported app
   store?". You link it to the Play listing on production day (C3).
3. Open **App settings** and copy the **App ID**. It has a `~`: `ca-app-pub-1234567890123456~1234567890`.

### A2. Create three ad units

**Ad units → Add ad unit**: one **Banner**, one **Interstitial** and one **Rewarded** (any reward,
for example 1 *retry*: the app doesn't read it). Copy each **ad unit ID**. These have a `/`:
`ca-app-pub-1234567890123456/1234567890`.

### A3. Choose what ads are allowed

- **Blocking controls:** block *Gambling & betting* and any other category you don't want. Cricket apps attract
  betting and fantasy-money ads.
- **Privacy & messaging:** create the *European regulations* message (and *US state regulations*) for this app and
  publish it. Without it, players there may get no ads. The app shows the form by itself.
- **Settings → Test devices:** add your own phone (its advertising ID is in Android Settings → Google → Ads). A test
  device gets test ads even from your real ad units, so you can check them without risk.

### A4. Add the settings to Firebase, with ads off

1. Firebase console → **captains-call-83638** → **Run → Remote Config** (or **DevOps & Engagement → Remote Config**).
2. If Remote Config has no parameters yet: **Menu (⋮) → Publish from a file → Browse**, pick
   `tool/remote_config_ads.json`, then **Publish**. **This replaces everything in Remote Config**, so if it already has
   parameters, add the ones below by hand instead.
3. Fill in `ads_banner_id_android`, `ads_interstitial_id_android` and `ads_rewarded_id_android` with the IDs from A2, then **Publish changes**.
   Leave `ads_enabled` as `false`.

The full list of parameters is in *Reference* at the end.

### A5. Play Console declarations

Do these now: they cover every track, and the production review checks them.

Play Console → **App content**:

- **Ads:** Yes, my app contains ads.
- **Advertising ID:** Yes. Purposes: Advertising or marketing, and Analytics.
- **Data safety:** data is collected **and shared**. Check the answers against Google's current list for the Mobile
  Ads SDK (https://developers.google.com/admob/android/privacy/play-data-disclosure). Expect these:

  | Data type | Collected | Shared | Purpose |
  |---|---|---|---|
  | Location → Approximate location (from the IP address) | Yes | Yes | Advertising, Analytics, Fraud prevention |
  | App activity → App interactions | Yes | Yes | Advertising, Analytics, Fraud prevention |
  | App info and performance → Crash logs, Diagnostics | Yes | Yes | Advertising, Analytics, Fraud prevention |
  | Device or other IDs | Yes | Yes | Advertising, Analytics, Fraud prevention |

- **Privacy policy:** `hosting/public/privacy.html` already has an *Advertising* section. Make sure the live copy has
  it too:

  ```powershell
  firebase deploy --only hosting
  ```

- **Store listing:** the Play listing will show *Contains ads*. Check that the description says nothing like "No ads".

---

## Part B. The next closed-testing build

### B1. Put the real App ID in

In `android/gradle.properties`, replace Google's test ID with yours from A1:

```
admobAppId=ca-app-pub-1234567890123456~1234567890
```

This is the only value that needs a new build. A wrong or missing App ID makes the app crash at launch, so check it
has a `~` and no spaces.

### B2. Check it on your phone

**Never tap your own live ads:** it can get the AdMob account suspended. To see test ads in a release build:

```powershell
flutter run --release --dart-define=ADS_TEST=true
```

Check that the app opens, the banners show on the three pages, the full-screen ad comes after two finished My Club or
online matches, a lost Daily Challenge match offers *Watch ad to retry*, and Quick Play shows none.
Never upload a build made with `ADS_TEST`.

### B3. Build and upload

1. Raise the version in `pubspec.yaml` (for example `1.0.12+13`).
2. Build, then upload `build/app/outputs/bundle/release/app-release.aab` to the **Closed testing** track:

   ```powershell
   flutter build appbundle --release
   ```

`ads_enabled` is still `false`, so the testers see no ads. This is the build you promote to production, so let it run
for the rest of the test and fix nothing else in it if you can help it.

Keep ads off for the testers: they are friends and family, and their taps on live ads can count as invalid
traffic against a new AdMob account.

---

## Part C. Production day

### C1. Apply for and release to production

Apply for production access in Play Console (Dashboard → *Apply for production*). Google's answer can take up to 7
days. Once approved, **Production → Create new release → Add from library**, pick the build from B3 and roll it out.

### C2. Turn ads on

When the release is live (the Play listing shows the new version):

1. Remote Config → `ads_enabled` → set the default value to `true` → **Publish changes**.
2. Open apps pick it up within moments, other phones the next time they open the app (up to an hour later).

To be careful, first add a condition *User in random percentile* ≤ 20 so 1 in 5 players get ads, check AdMob for a
day, then make `true` the default for everyone.

### C3. Link the app in AdMob

1. AdMob → **Apps → your app → App settings → App store details → Add** and find Captain's Call on Google Play. This
   needs the public listing, so do it after C1.
2. Linking starts AdMob's **app review**. Until it passes, ads are limited, so expect few or none for the first days.

### C4. app-ads.txt

1. AdMob → **Apps → View all apps → app-ads.txt** gives you one line. Save it as `hosting/public/app-ads.txt`, then:

   ```powershell
   firebase deploy --only hosting
   ```

2. Play Console → **Store presence → Store settings → Website**: `https://captains-call-83638.web.app`.
3. AdMob checks the file within a day or two; the app-ads.txt page then shows it as *Authorised*.

---

## Part D. After launch

- **Earnings and fill:** AdMob → Reports. A low match rate in the first days is normal while the review runs.
- **Tune without a new build**, all in Remote Config: how often the full-screen ad comes
  (`ads_interstitial_every_matches`, `ads_interstitial_min_gap_seconds`), which pages have a banner
  (`ads_banner_screens`), the strongest ad content (`ads_max_content_rating`), or new ad unit IDs.
- **To stop all ads** at any time: `ads_enabled` → `false` → Publish.

## If no ad shows

- The app isn't linked or hasn't passed AdMob's review yet (C3). New ad units can also take an hour or more to start.
- The App ID in `gradle.properties` must have `~`; the IDs in Remote Config must have `/`. A malformed unit ID turns
  that ad off.
- A full-screen ad needs 2 finished matches since the last one, and is skipped when none has loaded.
- When no rewarded ad has loaded 8 seconds after the tap, the retry starts without one, so nobody is locked out.
- In the EU, UK or some US states, the consent message (A3) must be published, and the player must have agreed.
- Run `flutter run` and look for lines starting `Ads:`, which give the reason.

## iOS, later

The iOS app has no Firebase setup yet, so it shows no ads. When you add it, create an iOS app and ad units in AdMob,
replace `GADApplicationIdentifier` in `ios/Runner/Info.plist`, add Google's current list of `SKAdNetworkItems`, and
fill in the three `_ios` parameters.

## Reference: Remote Config parameters

| Parameter | Starts as | What it does |
|---|---|---|
| `ads_enabled` | `false` | Turns all ads on or off |
| `ads_banner_enabled` | `true` | Banners |
| `ads_banner_screens` | `result,online,market` | Which pages have a banner |
| `ads_interstitial_enabled` | `true` | Full-screen ads |
| `ads_interstitial_every_matches` | `2` | Finished matches between full-screen ads (1 or more) |
| `ads_interstitial_min_gap_seconds` | `180` | Least seconds between them (the app never goes below 60) |
| `ads_rewarded_enabled` | `true` | The ad for each Daily Challenge retry. Off, retries are free |
| `ads_max_content_rating` | `PG` | `G`, `PG` or `T` |
| `ads_banner_id_android`, `ads_interstitial_id_android`, `ads_rewarded_id_android` | empty | Your ad unit IDs. Empty or wrong means no ad |
| `ads_banner_id_ios`, `ads_interstitial_id_ios`, `ads_rewarded_id_ios` | empty | For iOS, later |

Any parameter can have **conditions** (app version, country, a percentage of users) to try a value on some players
first. The app's own defaults, used before the console answers, are `AdConfig.defaults` in `lib/ads.dart`.
