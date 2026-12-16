import 'dart:io';

import 'package:captains_call/theme.dart';
import 'package:flutter/services.dart';

/// Loads the app's own fonts and the Material icons, for tests that measure a screen: the letters of the usual test font
/// are full squares, wider than on any phone. The icons come with the Flutter SDK, next to the program that runs the
/// tests.
Future<void> loadRealFonts() async {
  var dir = File(Platform.resolvedExecutable).parent;
  while (!Directory('${dir.path}/material_fonts').existsSync()) {
    if (dir.path == dir.parent.path) {
      throw StateError('material_fonts not found above ${Platform.resolvedExecutable}: run "flutter precache"');
    }
    dir = dir.parent;
  }
  Future<ByteData> read(String path) async => ByteData.sublistView(File(path).readAsBytesSync());
  for (final (family, cuts) in [
    (textFont, ['Regular', 'Medium', 'Bold', 'Black']),
    (figureFont, ['Bold']),
  ]) {
    final loader = FontLoader(family);
    for (final cut in cuts) {
      loader.addFont(read('assets/fonts/$family-$cut.ttf'));
    }
    await loader.load();
  }
  await (FontLoader('MaterialIcons')..addFont(read('${dir.path}/material_fonts/materialicons-regular.otf'))).load();
}
