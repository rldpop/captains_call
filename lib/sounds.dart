import 'dart:async';
import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'settings.dart';

/// The game's sound effects, each played with its animation: [six] and [wicket] with BallEffects,
/// [fifty] (a 50) and [century] (100, 150, 200…) with the milestone card, and [win], [lose] and [tie]
/// with the match result. The files are in assets/sounds/.
enum Sfx { six, wicket, fifty, century, win, lose, tie }

/// Plays the sound files. Tests swap in a fake through [Sounds.player].
abstract class SfxPlayer {
  /// Loads every sound, so the first one plays without a delay.
  Future<void> preload();
  Future<void> play(Sfx sfx);
}

/// The sound effects. Whether they play is [AppSettings.sound] (Settings → Sound effects).
class Sounds {
  Sounds._();
  static final Sounds instance = Sounds._();

  bool get on => AppSettings.instance.sound;

  /// Null off the phone (tests run on the desktop), where there is no audio plugin to play with.
  SfxPlayer? player = !kIsWeb && (Platform.isAndroid || Platform.isIOS) ? _AssetPlayer() : null;

  /// Loads the sounds in the background while the match gets going.
  void preload() {
    if (on) _guard(player?.preload(), 'preload');
  }

  void play(Sfx sfx) {
    if (on) _guard(player?.play(sfx), sfx.name);
  }

  /// A sound that fails must never break the game: note it and carry on.
  static void _guard(Future<void>? f, String what) {
    f?.catchError((Object e) => debugPrint('Sound $what failed: $e'));
  }
}

/// Plays the bundled files with audioplayers: one player per sound, loaded once and replayed from the
/// start. Android uses its low-latency player (SoundPool), so a sound lands with its animation.
class _AssetPlayer implements SfxPlayer {
  final Map<Sfx, Future<AudioPlayer>> _players = {};
  Future<void>? _context;

  Future<AudioPlayer> _load(Sfx sfx) => _players[sfx] ??= _create(sfx);

  Future<AudioPlayer> _create(Sfx sfx) async {
    // Game sounds mix with the player's own music instead of pausing it (no audio focus on Android,
    // the ambient category on iOS), and on an iPhone the silent switch mutes them.
    await (_context ??= AudioPlayer.global.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        contentType: AndroidContentType.sonification,
        usageType: AndroidUsageType.game,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
    )));
    final p = AudioPlayer(playerId: 'sfx-${sfx.name}');
    await p.setReleaseMode(ReleaseMode.stop); // keep the sound loaded after it finishes
    await p.setPlayerMode(PlayerMode.lowLatency);
    await p.setSource(AssetSource('sounds/${sfx.name}.wav'));
    return p;
  }

  @override
  Future<void> preload() => Future.wait([for (final s in Sfx.values) _load(s)]);

  @override
  Future<void> play(Sfx sfx) async {
    final p = await _load(sfx);
    await p.stop(); // back to the start, even if the last one is still playing
    await p.resume();
  }
}
