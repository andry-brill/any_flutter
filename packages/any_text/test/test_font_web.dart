import 'dart:ui_web' as web;

import 'package:flutter/services.dart';

Future<void> loadTestFont() async {
  // Flutter serves this file in browser tests. The web engine otherwise
  // substitutes a proportional font for the VM's square Ahem glyphs.
  final font = FontLoader('Ahem')..addFont(web.assetManager.load('ahem.ttf'));
  await font.load();
}
