// test/support/app_fonts.dart
//
// flutter test draws text in the Ahem test font (every glyph a full em wide)
// unless the app's real fonts are loaded, which reports overflows that never
// happen on a phone. Every widget test that measures layout loads these.

import 'package:flutter/services.dart';

Future<void> loadAppFonts() async {
  final latin = FontLoader('IBM Plex Sans');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    latin.addFont(rootBundle.load('assets/fonts/IBMPlexSans-$w.ttf'));
  }
  await latin.load();

  final devanagari = FontLoader('IBM Plex Sans Devanagari');
  for (final w in ['Regular', 'SemiBold', 'Bold']) {
    devanagari.addFont(
      rootBundle.load('assets/fonts/IBMPlexSansDevanagari-$w.ttf'),
    );
  }
  await devanagari.load();
}
