import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Google's test ads, on from the start: always in debug builds, and in a release build made with
/// `--dart-define=ADS_TEST=true`, to check ads in the shrunk app. Never upload a build made with it.
const _testAds = kDebugMode || bool.fromEnvironment('ADS_TEST');

/// What Firebase Remote Config says about ads. Every `ads_` parameter can be changed in the Firebase console
/// without an app update; see ADMOB_GUIDE.md.
class AdConfig {
  final bool enabled, bannerEnabled, interstitialEnabled, rewardedEnabled;

  /// The pages that show a banner: result, online and market.
  final Set<String> bannerScreens;

  /// A full-screen ad after every this many finished matches, and never sooner than [gap] after the last one.
  final int interstitialEvery;
  final Duration gap;

  /// AdMob ad unit ids; '' when missing or malformed, which turns that kind of ad off.
  final String bannerId, interstitialId, rewardedId;

  /// The strongest content an ad may have: G, PG or T.
  final String maxRating;

  const AdConfig({
    this.enabled = false,
    this.bannerEnabled = false,
    this.interstitialEnabled = false,
    this.rewardedEnabled = false,
    this.bannerScreens = const {},
    this.interstitialEvery = 2,
    this.gap = const Duration(minutes: 3),
    this.bannerId = '',
    this.interstitialId = '',
    this.rewardedId = '',
    this.maxRating = 'PG',
  });

  static const off = AdConfig();

  /// Used until the console's values arrive, and for any parameter the console doesn't have. A release build
  /// has no ads until `ads_enabled` is turned on in the console.
  static const defaults = <String, Object>{
    'ads_enabled': _testAds,
    'ads_banner_enabled': true,
    'ads_banner_screens': 'result,online,market',
    'ads_interstitial_enabled': true,
    'ads_interstitial_every_matches': 2,
    'ads_interstitial_min_gap_seconds': 180,
    'ads_rewarded_enabled': true,
    'ads_max_content_rating': 'PG',
    'ads_banner_id_android': '',
    'ads_banner_id_ios': '',
    'ads_interstitial_id_android': '',
    'ads_interstitial_id_ios': '',
    'ads_rewarded_id_android': '',
    'ads_rewarded_id_ios': '',
  };

  static final _unitId = RegExp(r'^ca-app-pub-\d{16}/\d{10}$');

  /// Google's public test units. Debug builds always use them: clicking your own live ads can get an AdMob
  /// account suspended.
  static const _testIds = {
    'ads_banner_id_android': 'ca-app-pub-3940256099942544/6300978111',
    'ads_banner_id_ios': 'ca-app-pub-3940256099942544/2934735716',
    'ads_interstitial_id_android': 'ca-app-pub-3940256099942544/1033173712',
    'ads_interstitial_id_ios': 'ca-app-pub-3940256099942544/4411468910',
    'ads_rewarded_id_android': 'ca-app-pub-3940256099942544/5224354917',
    'ads_rewarded_id_ios': 'ca-app-pub-3940256099942544/1712485313',
  };

  /// Reads the parameters as text, as Remote Config stores them. A bad value falls back to something safe.
  factory AdConfig.read(String Function(String key) get, {required bool ios, bool testUnits = _testAds}) {
    bool flag(String k) => const {'true', '1', 'yes', 'on'}.contains(get(k).trim().toLowerCase());
    int number(String k, int min) {
      final n = int.tryParse(get(k).trim()) ?? defaults[k]! as int;
      return n < min ? min : n;
    }

    String unit(String kind) {
      final k = 'ads_${kind}_id_${ios ? 'ios' : 'android'}';
      final id = testUnits ? _testIds[k]! : get(k).trim();
      return _unitId.hasMatch(id) ? id : '';
    }

    final rating = get('ads_max_content_rating').trim().toUpperCase();
    return AdConfig(
      enabled: flag('ads_enabled'),
      bannerEnabled: flag('ads_banner_enabled'),
      interstitialEnabled: flag('ads_interstitial_enabled'),
      rewardedEnabled: flag('ads_rewarded_enabled'),
      bannerScreens: {
        for (final s in get('ads_banner_screens').split(','))
          if (s.trim().isNotEmpty) s.trim().toLowerCase(),
      },
      interstitialEvery: number('ads_interstitial_every_matches', 1),
      gap: Duration(seconds: number('ads_interstitial_min_gap_seconds', 60)),
      bannerId: unit('banner'),
      interstitialId: unit('interstitial'),
      rewardedId: unit('rewarded'),
      maxRating: const {'G', 'PG', 'T'}.contains(rating) ? rating : 'PG',
    );
  }

  bool bannerOn(String screen) => enabled && bannerEnabled && bannerId.isNotEmpty && bannerScreens.contains(screen);

  bool get interstitialOn => enabled && interstitialEnabled && interstitialId.isNotEmpty;

  bool get rewardedOn => enabled && rewardedEnabled && rewardedId.isNotEmpty;

  /// Whether a full-screen ad may show now, [matches] finished matches after the last one.
  bool interstitialDue(int matches, DateTime? lastShown, DateTime now) =>
      interstitialOn && matches >= interstitialEvery && (lastShown == null || now.difference(lastShown) >= gap);
}

/// AdMob ads, switched on and tuned from Firebase Remote Config. Ads show only away from play: a banner on
/// the result and menu pages, a full-screen ad on leaving a finished match, and a rewarded ad that opens each
/// Daily Challenge retry. Quick Play has none, and Daily Challenge only the rewarded one. Nothing shows until
/// [start] has the config and, where the law asks for it, the player's consent.
class Ads extends ChangeNotifier {
  /// Replaced in tests.
  static Ads instance = Ads();

  static const _kMatches = 'cc-ads-matches';
  static const _kRetry = 'cc-ads-retry';

  /// AdMob drops a loaded full-screen ad after an hour.
  static const _adLife = Duration(minutes: 55);

  AdConfig _config = AdConfig.off;
  bool _ready = false; // consent is settled and the SDK has started
  bool _starting = false;
  bool _privacyOptions = false;

  InterstitialAd? _ad;
  bool _loading = false, _showing = false;
  Timer? _timer; // replaces an old ad, or tries again after a failed load
  int _fails = 0;
  int _matches = 0; // finished matches since the last full-screen ad
  DateTime? _lastShown;

  RewardedAd? _reward;
  Completer<void>? _rewardLoad; // completes when the ad has loaded or failed to
  Timer? _rewardTimer; // drops an old one
  String _openRetry = ''; // the retry an ad was watched for

  AdConfig get config => _config;

  bool bannerOn(String screen) => _ready && _config.bannerOn(screen);

  /// Players who were asked for consent must be able to change it: Settings shows *Ad privacy choices*.
  bool get privacyOptionsRequired => _privacyOptions;

  /// Loads the config and follows changes made in the console while the app is open. Needs Firebase; never
  /// throws, since the game must work without ads.
  Future<void> start() async {
    if (kIsWeb) return;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    if (!ios && defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _matches = prefs.getInt(_kMatches) ?? 0;
      _openRetry = prefs.getString(_kRetry) ?? '';
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 20),
        minimumFetchInterval: kDebugMode ? Duration.zero : const Duration(hours: 1),
      ));
      await rc.setDefaults(AdConfig.defaults);
      Future<void> apply() => _apply(AdConfig.read(rc.getString, ios: ios));
      rc.onConfigUpdated.listen((_) async {
        try {
          await rc.activate();
          await apply();
        } catch (e) {
          debugPrint('Ads: config update failed: $e');
        }
      }, onError: (Object e) => debugPrint('Ads: config updates stopped: $e'));
      try {
        await rc.fetchAndActivate();
      } catch (e) {
        debugPrint('Ads: using the saved config: $e'); // offline: the last values fetched, or the defaults
      }
      await apply();
    } catch (e) {
      debugPrint('Ads: not started: $e');
    }
  }

  Future<void> _apply(AdConfig c) async {
    _config = c;
    if (!c.interstitialOn || (_ad != null && _ad!.adUnitId != c.interstitialId)) _dropAd();
    if (!c.rewardedOn || (_reward != null && _reward!.adUnitId != c.rewardedId)) _dropReward();
    if (c.enabled && !_ready) {
      await _startSdk();
    } else if (_ready) {
      await _setRating();
    }
    notifyListeners();
    _preload();
  }

  Future<void> _startSdk() async {
    if (_starting) return;
    _starting = true;
    try {
      await _askConsent();
      if (!await ConsentInformation.instance.canRequestAds()) return;
      await _setRating();
      await MobileAds.instance.initialize();
      _ready = true;
    } finally {
      _starting = false;
    }
  }

  Future<void> _setRating() =>
      MobileAds.instance.updateRequestConfiguration(RequestConfiguration(maxAdContentRating: _config.maxRating));

  /// Google's consent form, shown only where it is needed (Europe, the UK and some US states) and only if
  /// the message has been created in AdMob → Privacy & messaging. After a failure the last answer stands.
  Future<void> _askConsent() async {
    final asked = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        try {
          await ConsentForm.loadAndShowConsentFormIfRequired((e) {
            if (e != null) debugPrint('Ads: consent form: ${e.message}');
          });
        } catch (e) {
          debugPrint('Ads: consent form: $e');
        }
        if (!asked.isCompleted) asked.complete();
      },
      (e) {
        debugPrint('Ads: consent check: ${e.message}');
        if (!asked.isCompleted) asked.complete();
      },
    );
    await asked.future;
    await _readPrivacyOptions();
  }

  Future<void> _readPrivacyOptions() async {
    _privacyOptions = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;
  }

  /// Opens the consent form again, from Settings.
  Future<void> showPrivacyOptions() async {
    try {
      await ConsentForm.showPrivacyOptionsForm((e) {
        if (e != null) debugPrint('Ads: privacy options: ${e.message}');
      });
      _ready = _ready && await ConsentInformation.instance.canRequestAds();
      _dropAd(); // loaded under the old choice
      _dropReward();
      await _apply(_config);
    } catch (e) {
      debugPrint('Ads: privacy options: $e');
    }
  }

  // ===================== the full-screen ad =====================

  /// The player is leaving a finished match of a mode with ads (`matchAds` in controller.dart): shows a full-screen ad if one is due and loaded. Never waits for
  /// one to load, so the player never waits either.
  void matchLeft() {
    _matches++;
    final ad = _ad;
    if (_ready && !_showing && ad != null && _config.interstitialDue(_matches, _lastShown, DateTime.now())) {
      _timer?.cancel();
      _ad = null;
      _showing = true;
      ad.show().catchError((Object e) {
        debugPrint('Ads: could not show: $e');
        _closed(ad);
      });
    } else if (_config.enabled && !_ready) {
      // offline at launch, so the consent check could not finish: try again
      _apply(_config).catchError((Object e) => debugPrint('Ads: not started: $e'));
    } else {
      _preload();
    }
    _saveMatches();
  }

  Future<void> _saveMatches() async {
    try {
      await (await SharedPreferences.getInstance()).setInt(_kMatches, _matches);
    } catch (_) {}
  }

  /// Loads the next full-screen ad, once the next finished match could show it.
  void _preload() {
    if (!_ready || _loading || _showing || _ad != null || !_config.interstitialOn) return;
    if (_matches + 1 < _config.interstitialEvery) return;
    _timer?.cancel();
    _loading = true;
    final unit = _config.interstitialId;
    InterstitialAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loading = false;
          _fails = 0;
          if (!_ready || !_config.interstitialOn || _config.interstitialId != unit) {
            ad.dispose(); // the config changed while it loaded
            _preload();
            return;
          }
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdShowedFullScreenContent: (_) {
              _lastShown = DateTime.now();
              _matches = 0;
              _saveMatches();
            },
            onAdDismissedFullScreenContent: _closed,
            onAdFailedToShowFullScreenContent: (ad, e) {
              debugPrint('Ads: could not show: ${e.message}');
              _closed(ad);
            },
          );
          _ad = ad;
          _timer = Timer(_adLife, () {
            _dropAd();
            _preload();
          });
        },
        onAdFailedToLoad: (e) {
          _loading = false;
          debugPrint('Ads: full-screen ad did not load: ${e.message}');
          // 1, 2, 4 and 8 minutes later, then at the next finished match
          if (_fails < 4) _timer = Timer(Duration(minutes: 1 << _fails++), _preload);
        },
      ),
    );
  }

  void _closed(InterstitialAd ad) {
    ad.dispose();
    _showing = false;
    _preload();
  }

  void _dropAd() {
    _timer?.cancel();
    _ad?.dispose();
    _ad = null;
  }

  // ===================== the ad for a Daily Challenge retry =====================

  /// How long a tap on Retry waits for an ad that is still loading.
  static const _rewardWait = Duration(seconds: 8);

  /// The retry [key] (`Tournament.retryKey`) opens with an ad. False once it has been watched, and while ads are off.
  bool retryNeedsAd(String key) => _ready && _config.rewardedOn && key != _openRetry;

  /// A retry is on the screen: loads its ad, so that a tap needn't wait.
  void prepareRetry(String key) {
    if (retryNeedsAd(key)) {
      _loadReward();
    } else if (_config.enabled && !_ready) {
      // offline at launch, so the consent check could not finish: try again
      _apply(_config).catchError((Object e) => debugPrint('Ads: not started: $e'));
    }
  }

  /// Shows the ad that opens the retry [key]. True when the retry may start: the ad was watched to its reward, or
  /// there is none to show, as a player must not lose a try because no ad came. False when it was closed early, or
  /// when [wanted] says that the player has left the page while it loaded.
  Future<bool> watchForRetry(String key, {required bool Function() wanted}) async {
    if (!retryNeedsAd(key)) return true;
    if (_reward == null) {
      _loadReward();
      await _rewardLoad?.future.timeout(_rewardWait, onTimeout: () {});
    }
    if (!wanted()) return false; // the ad is kept for the next tap
    final ad = _reward;
    if (ad == null) return true;
    _rewardTimer?.cancel();
    _reward = null;
    final done = Completer<bool>();
    var earned = false;
    void finish(bool ok) {
      if (done.isCompleted) return;
      ad.dispose();
      done.complete(ok);
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (_) => finish(earned),
      onAdFailedToShowFullScreenContent: (_, e) {
        debugPrint('Ads: could not show: ${e.message}');
        finish(true);
      },
    );
    ad.show(onUserEarnedReward: (_, __) {
      earned = true;
      _openRetry = key; // kept, so leaving team selection doesn't cost another ad
      _saveRetry();
    }).catchError((Object e) {
      debugPrint('Ads: could not show: $e');
      finish(true);
    });
    final ok = await done.future;
    if (earned) {
      notifyListeners();
    } else {
      prepareRetry(key);
    }
    return ok;
  }

  Future<void> _saveRetry() async {
    try {
      await (await SharedPreferences.getInstance()).setString(_kRetry, _openRetry);
    } catch (_) {}
  }

  void _loadReward() {
    if (_reward != null || _rewardLoad != null) return;
    final unit = _config.rewardedId, load = _rewardLoad = Completer<void>();
    void loaded() {
      _rewardLoad = null;
      load.complete();
    }

    RewardedAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (_ready && _config.rewardedOn && _config.rewardedId == unit) {
            _reward = ad;
            _rewardTimer = Timer(_adLife, _dropReward);
          } else {
            ad.dispose(); // the config changed while it loaded
          }
          loaded();
        },
        onAdFailedToLoad: (e) {
          debugPrint('Ads: rewarded ad did not load: ${e.message}');
          loaded();
        },
      ),
    );
  }

  void _dropReward() {
    _rewardTimer?.cancel();
    _reward?.dispose();
    _reward = null;
  }
}

/// A 320 × 50 banner for the page [screen], or nothing when that page's banner is off or none has loaded.
/// As a page's bottom bar it also keeps the page clear of the phone's gesture bar.
class AdBanner extends StatefulWidget {
  final String screen;
  const AdBanner(this.screen, {super.key});

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  final _ads = Ads.instance;
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _ads.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    _ads.removeListener(_sync);
    _ad?.dispose();
    super.dispose();
  }

  /// Loads or removes the banner to match the config.
  void _sync() {
    final on = _ads.bannerOn(widget.screen);
    final unit = _ads.config.bannerId;
    if (_ad != null && (!on || _ad!.adUnitId != unit)) {
      _ad!.dispose();
      _ad = null;
      if (_loaded) setState(() => _loaded = false);
    }
    if (!on || _ad != null) return;
    _ad = BannerAd(
      size: AdSize.banner,
      adUnitId: unit,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted && identical(ad, _ad)) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, e) {
          debugPrint('Ads: ${widget.screen} banner did not load: ${e.message}');
          ad.dispose();
          if (!identical(ad, _ad)) return;
          _ad = null;
          if (mounted && _loaded) setState(() => _loaded = false);
        },
      ),
    )..load();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    return SafeArea(
      top: false,
      child: ad == null || !_loaded
          ? const SizedBox.shrink()
          : Padding(
              // clear of the buttons above it, so it isn't tapped by mistake
              padding: const EdgeInsets.only(top: 10),
              child: Center(
                heightFactor: 1,
                child: SizedBox(
                  width: ad.size.width.toDouble(),
                  height: ad.size.height.toDouble(),
                  child: AdWidget(ad: ad),
                ),
              ),
            ),
    );
  }
}
