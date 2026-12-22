// AY12 (gelombang AY kedua belas, RB2 lime): sisa AY31/discovery —
// kandidat Home kreator dari request list yang sama, penalti
// feedback decay, preset+operator genre permukaan TV, locale
// 7 kunci AY11. Ditulis bisa-merah dulu sebelum kode.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/search/search_filter_preset.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/anilist_catalogue.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/home/because_you_feedback.dart';
import 'package:hutatsu/features/search/meta_filter_dialog_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

MediaItem _item(List<String> genres) => MediaItem(
  id: const EntityId('x1'),
  title: 'X',
  url: WebUrl('https://example.com/x'),
  type: ProviderType.anime,
  sourceId: const SourceId('src'),
  genres: genres,
);

void main() {
  group('AY12 MetaFilters operator genre', () {
    test('excluded+mode roundtrip json, lama tetap terbaca', () {
      const f = MetaFilters(
        genres: ['Action'],
        excludedGenres: ['Horror'],
        genreMode: MetaGenreMode.any,
      );
      final back = MetaFilters.fromJson(f.toJson())!;
      expect(back.genres, ['Action']);
      expect(back.excludedGenres, ['Horror']);
      expect(back.genreMode, MetaGenreMode.any);
      expect(back.isEmpty, isFalse);
      expect(back.narrowsCatalogue, isTrue);
      final legacy = MetaFilters.fromJson('{"g":["Action"],"so":"score"}')!;
      expect(legacy.excludedGenres, isEmpty);
      expect(legacy.genreMode, MetaGenreMode.all);
      expect(const MetaFilters(excludedGenres: ['Horror']).isEmpty, isFalse);
    });

    test('cycleGenre include -> exclude -> lepas', () {
      var f = const MetaFilters();
      f = f.cycleGenre('Action');
      expect(f.genres, ['Action']);
      expect(f.excludedGenres, isEmpty);
      f = f.cycleGenre('Action');
      expect(f.genres, isEmpty);
      expect(f.excludedGenres, ['Action']);
      f = f.cycleGenre('Action');
      expect(f.genres, isEmpty);
      expect(f.excludedGenres, isEmpty);
    });

    test('matchesGenres any/all/NOT', () {
      const any = MetaFilters(
        genres: ['Action', 'Comedy'],
        excludedGenres: ['Horror'],
        genreMode: MetaGenreMode.any,
      );
      expect(any.matchesGenres(['Comedy', 'Drama']), isTrue);
      expect(any.matchesGenres(['Drama']), isFalse);
      expect(any.matchesGenres(['Action', 'Horror']), isFalse);
      const all = MetaFilters(genres: ['Action', 'Comedy']);
      expect(all.matchesGenres(['Action']), isFalse);
      expect(all.matchesGenres(['Comedy', 'Action', 'Drama']), isTrue);
      expect(const MetaFilters().matchesGenres(['Drama']), isTrue);
    });

    test('AniList: genre_not_in + mode any tanpa genre_in (lokal OR)',
        () async {
      final sent = <String>[];
      final c = AniListCatalogue((q, v) async {
        sent.add(q);
        return {
          'Page': {
            'media': [
              {
                'id': 1,
                'title': {'romaji': 'A'},
                'genres': ['Comedy'],
                'studios': {
                  'nodes': [
                    {'name': 'Studio A'},
                  ],
                },
              },
              {
                'id': 2,
                'title': {'romaji': 'B'},
                'genres': ['Drama'],
              },
            ],
          },
        };
      });
      final items = await c.searchFiltered(
        '',
        ZKind.anime,
        filters: const MetaFilters(
          genres: ['Action', 'Comedy'],
          excludedGenres: ['Horror'],
          genreMode: MetaGenreMode.any,
        ),
      );
      expect(sent.single, contains('genre_not_in:["Horror"]'));
      expect(sent.single, isNot(contains('genre_in:')));
      // OR ditegakkan lokal: hanya Comedy yang lolos.
      expect(items.map((i) => i.title), ['A']);
      // Kreator kandidat dari payload list yang sama.
      expect(items.single.creators, ['Studio A']);
      // Request list membawa studio utama (bukan fetch baru).
      expect(sent.single, contains('studios(isMain:true){nodes{name}}'));
    });

    test('AniList mode all tetap genre_in server', () async {
      final sent = <String>[];
      final c = AniListCatalogue((q, v) async {
        sent.add(q);
        return {'Page': {'media': []}};
      });
      await c.searchFiltered(
        '',
        ZKind.anime,
        filters: const MetaFilters(genres: ['Action', 'Comedy']),
      );
      expect(sent.single, contains('genre_in:["Action","Comedy"]'));
    });
  });

  group('AY12 preset meta TV per profil', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay12_preset');
      Hive.init(dir.path);
      await SearchFilterPresetStore.init();
    });
    tearDown(() async {
      await Hive.close().timeout(const Duration(seconds: 3),
          onTimeout: () => <void>[]);
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('simpan/muat/hapus meta preset, profil lain kosong', () async {
      final store = SearchFilterPresetStore();
      const f = MetaFilters(
        genres: ['Action'],
        excludedGenres: ['Horror'],
        genreMode: MetaGenreMode.any,
      );
      expect(
        await store.metaSave(const ProfileId('p1'), 'Favorit', f),
        isTrue,
      );
      expect(store.metaNames(const ProfileId('p1')), ['Favorit']);
      final back = store.metaLoad(const ProfileId('p1'), 'Favorit')!;
      expect(back.genres, ['Action']);
      expect(back.excludedGenres, ['Horror']);
      expect(back.genreMode, MetaGenreMode.any);
      expect(store.metaNames(const ProfileId('p2')), isEmpty);
      expect(await store.metaDelete(const ProfileId('p1'), 'Favorit'),
          isTrue);
      expect(store.metaNames(const ProfileId('p1')), isEmpty);
    });

    test('incognito fail-closed nol baca/tulis', () async {
      final store = SearchFilterPresetStore(incognito: () => true);
      expect(
        await store.metaSave(
            const ProfileId('p1'), 'X', const MetaFilters(genres: ['A'])),
        isFalse,
      );
      expect(store.metaNames(const ProfileId('p1')), isEmpty);
    });
  });

  group('AY12 penalti feedback decay', () {
    final t0 = DateTime(2026, 1, 1);

    test('reject mencap waktu; penalti meluruh per 180 hari', () {
      var fb = BecauseYouFeedbackStore.reject(
        const BecauseYouFeedback(),
        _item(['Action']),
        now: t0,
      );
      fb = BecauseYouFeedbackStore.reject(fb, _item(['Action']), now: t0);
      expect(fb.genrePenalty, {'action': 4});
      // 179 hari: belum meluruh.
      expect(
        fb.decayed(t0.add(const Duration(days: 179))).genrePenalty,
        {'action': 4},
      );
      // 180 hari: satu penolakan dilupakan (-2).
      expect(
        fb.decayed(t0.add(const Duration(days: 180))).genrePenalty,
        {'action': 2},
      );
      // 360 hari: habis, genre lepas; identitas tersembunyi TIDAK meluruh.
      final gone = fb.decayed(t0.add(const Duration(days: 360)));
      expect(gone.genrePenalty, isEmpty);
      expect(gone.hiddenIdentities, isNotEmpty);
    });

    test('decode lama tanpa cap tidak meluruh (umur tidak dikarang)', () {
      final fb = BecauseYouFeedbackStore.decode(
        {
          'v': 1,
          'hidden': ['mal:7'],
          'genres': {'action': 4},
        },
        now: t0.add(const Duration(days: 999)),
      );
      expect(fb.genrePenalty, {'action': 4});
    });

    test('decode bercap meluruh dan tidak meluruh ganda', () {
      final raw = {
        'v': 2,
        'hidden': <String>[],
        'genres': {'action': 4},
        'genreAt': {'action': t0.millisecondsSinceEpoch},
      };
      final once = BecauseYouFeedbackStore.decode(
        raw,
        now: t0.add(const Duration(days: 200)),
      );
      expect(once.genrePenalty, {'action': 2});
      // Cap maju sejauh periode yang sudah diluruhkan: decode ulang
      // dari bentuk tersimpan pada hari yang sama tetap 2, bukan 0.
      final twice = BecauseYouFeedbackStore.decode(
        BecauseYouFeedbackStore.encode(once),
        now: t0.add(const Duration(days: 200)),
      );
      expect(twice.genrePenalty, {'action': 2});
    });
  });

  group('AY12 locale 7 kunci AY11', () {
    test('10 locale selain en/id bukan Inggris', () async {
      const locales = ['ar', 'de', 'es', 'fr', 'it', 'ja', 'pt', 'tr'];
      for (final code in locales) {
        final l = await AppLocalizations.delegate.load(Locale(code));
        expect(l.searchGroupMyLibrary, isNot('My library'), reason: code);
        expect(l.genreMatchAny, isNot('Any of these'), reason: code);
        expect(l.genreMatchAll, isNot('All of these'), reason: code);
        expect(l.filterPresets, isNot('Presets'), reason: code);
        expect(l.saveFilterPreset, isNot('Save preset'), reason: code);
        expect(l.presetName, isNot('Preset name'), reason: code);
      }
      for (final code in ['ar', 'es', 'fr', 'ja', 'tr']) {
        final l = await AppLocalizations.delegate.load(Locale(code));
        expect(l.searchGroupOffline, isNot('Offline'), reason: code);
      }
      final zh = await AppLocalizations.delegate
          .load(const Locale('zh'));
      expect(zh.searchGroupMyLibrary, isNot('My library'));
      expect(zh.searchGroupOffline, isNot('Offline'));
      final tw = await AppLocalizations.delegate
          .load(const Locale('zh', 'TW'));
      expect(tw.searchGroupMyLibrary, isNot('My library'));
      expect(tw.searchGroupOffline, isNot('Offline'));
      expect(tw.saveFilterPreset, isNot('Save preset'));
    });
  });

  group('AY12 dialog TV operator', () {
    testWidgets('tap genre siklus + chip Any, Apply membawa operator',
        (t) async {
      MetaFilters? picked;
      await t.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  picked = await showMetaFilterDialogTv(
                    ctx,
                    ZKind.anime,
                    const MetaFilters(),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      // Autofocus D-pad: tile genre pertama terfokus saat dibuka.
      final tile = find.byKey(const ValueKey('tv-genre-Action'));
      expect(tile, findsOneWidget);
      // D-pad OK on the autofocused tile, twice: include, then NOT.
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      // TvFocusable debounces activations for 250ms of real time.
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      // Seksi preset fail-closed tanpa profil termuat: tidak tampil.
      expect(find.byKey(const ValueKey('tv-meta-filter-presets')),
          findsNothing);
      await t.tap(find.byKey(const ValueKey('tv-meta-filter-genre-mode-any')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('tv-meta-filter-apply')));
      await t.pumpAndSettle();
      expect(picked, isNotNull);
      expect(picked!.genres, isEmpty);
      expect(picked!.excludedGenres, ['Action']);
      expect(picked!.genreMode, MetaGenreMode.any);
    });
  });
}
