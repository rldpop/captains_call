import 'dart:io';

import 'package:captains_call/theme.dart';
import 'package:flutter/services.dart';

/// Loads the app's own fonts, the phone's (Roboto, for any letter they lack) and the Material icons, for tests that measure a screen: the letters of the
/// usual test font are full squares, wider than on any phone. Roboto and the icons come with the Flutter SDK, next to the
/// program that runs the tests.
Future<void> loadRealFonts() async {
  var dir = File(Platform.resolvedExecutable).parent;
  while (!Directory('${dir.path}/material_fonts').existsSync()) {
    if (dir.path == dir.parent.path) {
      throw StateError('material_fonts not found above ${Platform.resolvedExecutable}: run "flutter precache"');
    }
    dir = dir.parent;
  }
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(File('${dir.path}/material_fonts/$name').readAsBytesSync());
  for (final f in [textFont, figureFont]) {
    await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync())))).load();
  }
  await (FontLoader('Roboto')
        ..addFont(read('roboto-regular.ttf'))
        ..addFont(read('roboto-medium.ttf'))
        ..addFont(read('roboto-bold.ttf'))
        ..addFont(read('roboto-black.ttf')))
      .load();
  await (FontLoader('MaterialIcons')..addFont(read('materialicons-regular.otf'))).load();
}
