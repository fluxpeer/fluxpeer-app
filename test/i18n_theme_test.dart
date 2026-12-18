// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxpeer/common/app_theme.dart';
import 'package:fluxpeer/common/design/tokens.dart';
import 'package:fluxpeer/common/i18n.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  test('all 12 languages translate every English key with non-empty values', () {
    final msgs = AppMessages().keys;
    expect(supportedLanguages.length, 12);
    final en = msgs['en']!;
    expect(en.length, greaterThanOrEqualTo(80));
    for (final lang in supportedLanguages) {
      final table = msgs[lang.code];
      expect(table, isNotNull, reason: 'missing table for ${lang.code}');
      for (final key in en.keys) {
        final v = table![key];
        expect(v, isNotNull, reason: 'missing $key in ${lang.code}');
        expect(v!.trim(), isNotEmpty, reason: 'empty $key in ${lang.code}');
      }
    }
  });

  test('Arabic resolves to RTL while Georgian and English stay LTR', () {
    expect(isRtlLocale(const Locale('ar')), isTrue);
    expect(isRtlLocale(const Locale('ka')), isFalse);
    expect(isRtlLocale(const Locale('en')), isFalse);
    expect(isRtlLocale(const Locale('zh', 'Hans')), isFalse);
    expect(resolveAppLocale('ka', const Locale('en')), const Locale('ka'));
    expect(resolveAppLocale('ar', const Locale('en')), const Locale('ar'));
  });

  test('RF Palette F light and dark themes build cleanly with expected surfaces', () {
    Fx.applyDark(false);
    expect(Fx.bgCanvas, const Color(0xFFF7F8FA));
    expect(Fx.brand, const Color(0xFF0F1115));
    final light = buildFluxpeerTheme(dark: false);
    expect(light.scaffoldBackgroundColor, const Color(0xFFF7F8FA));
    expect(light.colorScheme.brightness, Brightness.light);

    Fx.applyDark(true);
    expect(Fx.bgCanvas, const Color(0xFF0A0B0E));
    expect(Fx.brand, const Color(0xFFF5F7FA));
    final dark = buildFluxpeerTheme(dark: true);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF0A0B0E));
    expect(dark.colorScheme.brightness, Brightness.dark);
  });
}
