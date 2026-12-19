// Gerbang anggaran frame Home/Detail (audit jank 20 Des 2026).
//
// Frame 60 Hz = 16,7 ms. Gerbang ini menjaga dua biaya build yang
// terukur, bukan sekadar pola gaya:
//
// 1. Detail: resolusi nomor episode tanpa nomor pada musim panjang.
//    Pola lama membangun ulang peta identitas semusim di dalam
//    itemBuilder untuk SETIAP baris terlihat. Terukur di Helium
//    (Daytona akun2 3 vCPU, vc23786, best-of-30): musim 1.100
//    episode, chunk 50 baris (kEpisodeRangeChunk) = 3,216 ms
//    (19,3% frame) vs peta di-hoist sekali = 0,065 ms (49,5x);
//    chunk 12 baris = 0,777 ms vs 0,064 ms (12,1x). Anggaran di
//    bawah: jalur hoisted < 2 ms (12% frame, ruang kepala ~30x
//    dari terukur) DAN minimal 5x lebih cepat dari pola per-baris
//    pada mesin yang sama, supaya regresi pola tertangkap walau
//    mesin CI lambat. Angka absolut perangkat fisik tetap gerbang
//    uji perangkat/Emuly; test ini menjaga biaya build Dart-nya.
// 2. Home: ContentRow 200 item pada viewport 360dp hanya boleh
//    membangun jendela terlihat + cache gulir 600px, bukan semua
//    item. Batas 16 kartu (terukur belasan; 200 = eager = jank
//    frame pertama). Pengecualian aksesibilitas (screen reader
//    membangun semua) dijaga terpisah secara statis di bawah.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/content_row.dart';
import 'package:hutatsu/features/detail/episode_filter.dart';

/// Best per-run milliseconds. [repeats] runs the workload inside one
/// timed window so sub-0.1 ms paths are not drowned by timer/GC noise
/// when the suite runs files in parallel (observed flake on Helium
/// 3 vCPU: single-run ratio collapsed under load, values unchanged).
double _bestMs(int Function() run, {int repeats = 1}) {
  var best = double.infinity;
  for (var r = 0; r < 15; r++) {
    final sw = Stopwatch()..start();
    var value = 0;
    for (var i = 0; i < repeats; i++) {
      value += run();
    }
    sw.stop();
    if (value == 0) fail('benchmark result must not be zero');
    final ms = sw.elapsedMicroseconds / 1000 / repeats;
    if (ms < best) best = ms;
  }
  return best;
}

void main() {
  group('frame budget Detail episode numbers', () {
    final season = [
      for (var i = 0; i < 1100; i++)
        Episode(
          id: EntityId('e$i'),
          title: 'Episode ${i + 1}',
          url: WebUrl('u$i'),
        ),
    ];

    test('hoisted season map stays inside frame budget', () {
      for (final chunk in [12, kEpisodeRangeChunk]) {
        final rows = season.sublist(500, 500 + chunk);
        int perRowRebuild() {
          var sum = 0;
          for (final ep in rows) {
            sum +=
                episodeIndexOf(
                  episodeIdentityIndexes(season),
                  season,
                  ep,
                ) +
                1;
          }
          return sum;
        }

        int hoisted() {
          final indexes = episodeIdentityIndexes(season);
          var sum = 0;
          for (final ep in rows) {
            sum += episodeIndexOf(indexes, season, ep) + 1;
          }
          return sum;
        }

        expect(hoisted(), perRowRebuild());
        final hoistedMs = _bestMs(hoisted, repeats: 20);
        final perRowMs = _bestMs(perRowRebuild, repeats: 2);
        expect(
          hoistedMs,
          lessThan(2.0),
          reason:
              'chunk=$chunk hoisted=${hoistedMs.toStringAsFixed(3)}ms '
              'must stay under 2ms of the 16.7ms frame',
        );
        expect(
          perRowMs / hoistedMs,
          greaterThan(5),
          reason:
              'chunk=$chunk per-row=${perRowMs.toStringAsFixed(3)}ms '
              'hoisted=${hoistedMs.toStringAsFixed(3)}ms; if this '
              'collapses the per-row rebuild pattern is back',
        );
      }
    });

    test('detail_episodes never rebuilds the season map per row', () {
      final source = File(
        'lib/features/detail/detail_episodes.dart',
      ).readAsStringSync();
      expect(
        RegExp(
          r'episodeIndexOf\(\s*episodeIdentityIndexes',
        ).hasMatch(source),
        isFalse,
        reason:
            'episodeIdentityIndexes inside episodeIndexOf in '
            'detail_episodes.dart means a per-row map rebuild',
      );
      // List and grid both lazy-hoist exactly once per build.
      expect(
        'seasonIndexes ??='.allMatches(source).length,
        2,
        reason: 'expected one lazy hoist in _buildList and _buildGrid',
      );
    });
  });

  group('frame budget Home content row', () {
    setUp(() async {
      await sl.reset();
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    });

    tearDown(() async {
      await sl.reset();
    });

    testWidgets('200-item row builds only viewport + scroll cache', (
      t,
    ) async {
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final built = <int>{};
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ContentRow(
              title: 'Row',
              itemWidth: 96,
              itemHeight: 160,
              itemCount: 200,
              itemBuilder: (context, index) {
                built.add(index);
                return Text('$index');
              },
            ),
          ),
        ),
      );
      await t.pump();
      expect(
        built.length,
        lessThanOrEqualTo(16),
        reason:
            'built ${built.length} of 200 cards on first frame; '
            'Home rows must stay lazy (viewport + 600px cache)',
      );
      expect(built, isNot(contains(199)));
    });

    test('scroll cache stays bounded except for screen readers', () {
      final source = File(
        'lib/core/ui/content_row.dart',
      ).readAsStringSync();
      expect(source, contains('ScrollCacheExtent.pixels'));
      expect(source, contains('accessibleNavigation'));
      expect(source, contains(': 600)'));
    });
  });
}
