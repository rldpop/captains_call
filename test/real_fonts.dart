import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the phone's own font (Roboto) and the Material icons, for tests that measure a screen: the letters of the
/// usual test font are full squares, wider than on any phone. They come with the Flutter SDK, next to the program
/// that runs the tests.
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
  await (FontLoader('Roboto')
        ..addFont(read('roboto-regular.ttf'))
        ..addFont(read('roboto-medium.ttf'))
        ..addFont(read('roboto-bold.ttf'))
        ..addFont(read('roboto-black.ttf')))
      .load();
  await (FontLoader('MaterialIcons')..addFont(read('materialicons-regular.otf'))).load();
}
