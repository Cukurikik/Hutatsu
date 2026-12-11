import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';

void main() {
  group('LocaleController.localeFromTag', () {
    test('simplified Chinese spellings fold to plain zh', () {
      for (final tag in ['zh_CN', 'zh-CN', 'zh_Hans', 'zh-Hans']) {
        expect(LocaleController.localeFromTag(tag), const Locale('zh'));
      }
    });

    test('traditional Chinese spellings fold to zh_TW', () {
      for (final tag in ['zh_TW', 'zh-TW', 'zh_Hant', 'zh-Hant']) {
        expect(
          LocaleController.localeFromTag(tag),
          const Locale.fromSubtags(languageCode: 'zh', countryCode: 'TW'),
        );
      }
    });

    test('other tags split language and country on - or _', () {
      expect(LocaleController.localeFromTag('en'), const Locale('en'));
      expect(
        LocaleController.localeFromTag('en-US'),
        const Locale('en', 'US'),
      );
      expect(
        LocaleController.localeFromTag('pt_BR'),
        const Locale('pt', 'BR'),
      );
    });

    test('an empty country part falls back to language only', () {
      expect(LocaleController.localeFromTag('en-'), const Locale('en'));
      expect(LocaleController.localeFromTag('en_'), const Locale('en'));
    });
  });
}
