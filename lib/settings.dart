import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How fast the balls of an over are shown, outside autoplay.
enum BallSpeed { normal, fast }

/// The player's sound, vibration and animation choices (☰ menu → Settings, or ⋮ → Settings in a match),
/// remembered between launches.
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  static const _kSound = 'cc-sound', _kVibrate = 'cc-vibrate', _kReduced = 'cc-reduced-motion', _kSpeed = 'cc-ball-speed';
  static const _kLaunch = 'cc-home-launch';

  bool _sound = true, _vibrate = true, _reduced = false;
  BallSpeed _speed = BallSpeed.normal;

  /// Sound effects: sixes, wickets, milestones and the result.
  bool get sound => _sound;

  /// The buzz with boundaries, wickets and milestones, and the click on plan cards.
  bool get vibrate => _vibrate;

  /// Reduced animations: no full-screen six and wicket effects, screen shake or confetti, and the score
  /// changes without counting up. The FOUR!/SIX!/WICKET! banners and the milestone card stay.
  bool get reducedMotion => _reduced;

  BallSpeed get speed => _speed;

  bool _captain = true;

  /// The scene on the home page's grass this launch: the captain and his field, or the batter. They take
  /// turns, one launch each, the captain first ([countLaunch]).
  bool get homeCaptain => _captain;

  /// Called once as the app starts: picks this launch's home scene and counts the launch.
  Future<void> countLaunch() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final n = sp.getInt(_kLaunch) ?? 0;
      _captain = n.isEven;
      await sp.setInt(_kLaunch, n + 1);
    } catch (_) {}
  }

  /// True when the full-screen effects should be skipped: the setting, or the phone's own reduce-motion
  /// setting.
  static bool calm(BuildContext context) =>
      instance._reduced || (MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _sound = sp.getString(_kSound) != 'off';
      _vibrate = sp.getBool(_kVibrate) ?? true;
      _reduced = sp.getBool(_kReduced) ?? false;
      _speed = sp.getString(_kSpeed) == 'fast' ? BallSpeed.fast : BallSpeed.normal;
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setSound(bool v) => _set(() => _sound = v, (sp) => sp.setString(_kSound, v ? 'on' : 'off'));
  Future<void> setVibrate(bool v) => _set(() => _vibrate = v, (sp) => sp.setBool(_kVibrate, v));
  Future<void> setReducedMotion(bool v) => _set(() => _reduced = v, (sp) => sp.setBool(_kReduced, v));
  Future<void> setSpeed(BallSpeed v) => _set(() => _speed = v, (sp) => sp.setString(_kSpeed, v.name));

  Future<void> _set(void Function() change, Future<bool> Function(SharedPreferences sp) save) async {
    change();
    notifyListeners();
    try {
      await save(await SharedPreferences.getInstance());
    } catch (_) {}
  }
}
