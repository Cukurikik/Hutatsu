import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/playback/source_selection.dart';
import 'package:hutatsu/core/ui/data_saver_prefs.dart';
import 'package:hutatsu/features/detail/detail_prefetch.dart';

void main() {
  group('effectiveQuality', () {
    test('off keeps the saved preference untouched', () {
      expect(
        DataSaverPrefs.effectiveQuality('1080p', saverOn: false),
        '1080p',
      );
      expect(DataSaverPrefs.effectiveQuality('highest', saverOn: false),
          'highest');
      expect(DataSaverPrefs.effectiveQuality(null, saverOn: false), 'auto');
    });

    test('on caps auto/highest/above-cap to 480p', () {
      for (final saved in [null, 'auto', 'highest', '2160p', '1080p', '720p']) {
        expect(
          DataSaverPrefs.effectiveQuality(saved, saverOn: true),
          '480p',
          reason: 'saved=$saved',
        );
      }
    });

    test('on keeps a saved preference at or below the cap', () {
      expect(DataSaverPrefs.effectiveQuality('480p', saverOn: true), '480p');
      expect(DataSaverPrefs.effectiveQuality('360p', saverOn: true), '360p');
    });

    test('capped pick lands on 480p, or nearest when 480p is absent', () {
      VideoSource src(String q) => VideoSource(
            url: WebUrl('https://example.invalid/$q'),
            label: q,
            quality: q,
          );
      final capped = DataSaverPrefs.effectiveQuality('1080p', saverOn: true);
      expect(
        pickDefault([src('1080p'), src('720p'), src('480p')],
                preferQuality: capped)
            ?.quality,
        '480p',
      );
      // No 480p offered: closest match wins instead of breaking playback.
      expect(
        pickDefault([src('1080p'), src('720p')], preferQuality: capped)
            ?.quality,
        '720p',
      );
    });
  });

  group('surface gates', () {
    test('smart downloads forced Wi-Fi-only, saved toggle untouched', () {
      expect(DataSaverPrefs.effectiveWifiOnly(false, saverOn: true), isTrue);
      expect(DataSaverPrefs.effectiveWifiOnly(false, saverOn: false), isFalse);
      expect(DataSaverPrefs.effectiveWifiOnly(true, saverOn: false), isTrue);
    });

    test('torrent mobile data denied while on', () {
      expect(
        DataSaverPrefs.effectiveAllowMobileData(true, saverOn: true),
        isFalse,
      );
      expect(
        DataSaverPrefs.effectiveAllowMobileData(true, saverOn: false),
        isTrue,
      );
      expect(
        DataSaverPrefs.effectiveAllowMobileData(false, saverOn: false),
        isFalse,
      );
    });

    test('trailer autoplay held while on', () {
      expect(
        DataSaverPrefs.effectiveTrailerAutoplay(true, saverOn: true),
        isFalse,
      );
      expect(
        DataSaverPrefs.effectiveTrailerAutoplay(true, saverOn: false),
        isTrue,
      );
    });

    test('TMDB art one size down while on, unchanged while off', () {
      expect(DataSaverPrefs.effectiveTmdbSize('w500', saverOn: true), 'w342');
      expect(DataSaverPrefs.effectiveTmdbSize('w780', saverOn: true), 'w500');
      expect(
        DataSaverPrefs.effectiveTmdbSize('original', saverOn: true),
        'w780',
      );
      expect(DataSaverPrefs.effectiveTmdbSize('w1280', saverOn: true), 'w780');
      expect(DataSaverPrefs.effectiveTmdbSize('w300', saverOn: true), 'w300');
      expect(DataSaverPrefs.effectiveTmdbSize('w500', saverOn: false), 'w500');
    });

    test('detail prefetch blocked by data saver, allowed otherwise', () {
      DetailPrefetchBlock block({required bool saver}) => detailPrefetchBlock(
            incognito: false,
            isKids: false,
            itemIsAdult: false,
            detailIsAdult: false,
            nsfwAllowed: true,
            sourceSkippable: false,
            dataSaver: saver,
          );
      expect(block(saver: true), DetailPrefetchBlock.dataSaver);
      expect(block(saver: false), DetailPrefetchBlock.none);
    });
  });

  group('storage', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('data_saver_test');
      Hive.init(dir.path);
      await DataSaverPrefs.init();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('defaults off, persists on, revision bumps', () async {
      expect(DataSaverPrefs.enabled, isFalse);
      final before = DataSaverPrefs.revision.value;
      await DataSaverPrefs.setEnabled(true);
      expect(DataSaverPrefs.enabled, isTrue);
      expect(DataSaverPrefs.revision.value, before + 1);
      await DataSaverPrefs.setEnabled(false);
      expect(DataSaverPrefs.enabled, isFalse);
    });

    test('junk stored value reads off', () async {
      await Hive.box(DataSaverPrefs.boxName).put('enabled', 'yes-please');
      expect(DataSaverPrefs.enabled, isFalse);
    });
  });
}
