import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/personal/personal_title_store.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_personal_section.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

const _item = MediaItem(
  id: EntityId('show-1'),
  title: 'Test Show',
  url: WebUrl('http://test/show-1'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
);

void main() {
  group('personalTitleAllowed (fail-closed)', () {
    test('non-adult needs loaded profile and incognito off', () {
      expect(
        personalTitleAllowed(
          isAdult: false,
          adultMetadata: false,
          profileLoaded: true,
          isKids: true,
          incognito: false,
        ),
        isTrue,
        reason: 'a Kids profile may keep notes on its own titles',
      );
      expect(
        personalTitleAllowed(
          isAdult: false,
          adultMetadata: true,
          profileLoaded: false,
          isKids: false,
          incognito: false,
        ),
        isFalse,
        reason: 'identity not loaded must not read the default bucket',
      );
      expect(
        personalTitleAllowed(
          isAdult: false,
          adultMetadata: true,
          profileLoaded: true,
          isKids: false,
          incognito: true,
        ),
        isFalse,
      );
    });

    test('adult needs adultMetadata, non-Kids, incognito off, loaded', () {
      bool gate({
        bool adultMetadata = true,
        bool profileLoaded = true,
        bool isKids = false,
        bool incognito = false,
      }) => personalTitleAllowed(
        isAdult: true,
        adultMetadata: adultMetadata,
        profileLoaded: profileLoaded,
        isKids: isKids,
        incognito: incognito,
      );
      expect(gate(), isTrue);
      expect(gate(adultMetadata: false), isFalse);
      expect(gate(profileLoaded: false), isFalse);
      expect(gate(isKids: true), isFalse);
      expect(gate(incognito: true), isFalse);
    });
  });

  group('sanitizers', () {
    test('rating only inside 1-10', () {
      expect(personalRatingOrNull(1), 1);
      expect(personalRatingOrNull(10), 10);
      expect(personalRatingOrNull(0), isNull);
      expect(personalRatingOrNull(11), isNull);
      expect(personalRatingOrNull(null), isNull);
    });

    test('note trims, strips bidi/control, caps by runes', () {
      expect(sanitizePersonalNote('  hello\u202Eworld  '), 'helloworld');
      expect(sanitizePersonalNote('a\nb'), 'a\nb');
      final long = sanitizePersonalNote('x' * 5000);
      expect(long.runes.length, maxPersonalNoteRunes);
    });

    test('tags normalize, dedupe, cap count and length', () {
      expect(
        parsePersonalTags(' Favorite, #favorite , rewatch  later ,, '),
        ['favorite', 'rewatch later'],
      );
      final many = sanitizePersonalTags([
        for (var i = 0; i < 30; i++) 'tag$i',
      ]);
      expect(many.length, maxPersonalTags);
      expect(
        sanitizePersonalTags(['x' * 100]).single.runes.length,
        maxPersonalTagRunes,
      );
    });

    test('fromMap degrades corrupt payloads instead of throwing', () {
      expect(PersonalTitleEntry.fromMap('junk'), isNull);
      expect(PersonalTitleEntry.fromMap(const {}), isNull);
      final entry = PersonalTitleEntry.fromMap({
        'rating': 99,
        'note': 42,
        'tags': ['ok', 7, '#OK'],
        'episodeNotes': {'ep1': 'great', 'ep2': 3, '': 'x'},
        'isAdult': 'yes',
        'updatedAtMs': 'soon',
      });
      expect(entry, isNotNull);
      expect(entry!.rating, isNull);
      expect(entry.note, '');
      expect(entry.tags, ['ok']);
      expect(entry.episodeNotes, {'ep1': 'great'});
      expect(entry.isAdult, isFalse);
      expect(entry.updatedAtMs, 0);
    });
  });

  group('summarizePersonalTitles', () {
    test('adult entries excluded unless gate open; average honest', () {
      final summary = summarizePersonalTitles(
        const [
          PersonalTitleEntry(rating: 8, note: 'a', tags: ['fav']),
          PersonalTitleEntry(rating: 6, tags: ['fav', 'rewatch']),
          PersonalTitleEntry(
            rating: 10,
            note: 'secret',
            tags: ['adult-tag'],
            isAdult: true,
          ),
        ],
        includeAdult: false,
      );
      expect(summary.ratedCount, 2);
      expect(summary.averageRating, 7.0);
      expect(summary.noteCount, 1);
      expect(summary.topTags.first, (tag: 'fav', count: 2));
      expect(
        summarizePersonalTitles(const [], includeAdult: true).averageRating,
        isNull,
      );
    });
  });

  group('PersonalTitleStore (Hive, per profile)', () {
    late Directory dir;
    var profile = kDefaultProfileId;
    late PersonalTitleStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('personal_titles');
      Hive.init(dir.path);
      await PersonalTitleStore.init();
      profile = kDefaultProfileId;
      store = PersonalTitleStore(
        currentProfileId: () => profile,
        nowMs: () => 1234,
      );
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('save/read round-trip sanitizes; other profile sees nothing',
        () async {
      final ok = await store.save(
        _item,
        const PersonalTitleEntry(
          rating: 9,
          note: '  loved it  ',
          tags: ['Favorite', '#favorite'],
          episodeNotes: {'ep1': 'that scene'},
          episodeLabels: {'ep1': 'Episode 1', 'orphan': 'Episode 9'},
        ),
        stillAllowed: () => true,
      );
      expect(ok, isTrue);
      final entry = store.entryFor(_item);
      expect(entry?.rating, 9);
      expect(entry?.note, 'loved it');
      expect(entry?.tags, ['favorite']);
      expect(entry?.episodeLabels, {'ep1': 'Episode 1'});
      expect(entry?.updatedAtMs, 1234);

      profile = const ProfileId('kids-1');
      expect(store.entryFor(_item), isNull);
      expect(store.all(), isEmpty);
      profile = kDefaultProfileId;
      expect(store.all().length, 1);
    });

    test('closed gate writes nothing; gate closing mid-write rolls back',
        () async {
      expect(
        await store.save(
          _item,
          const PersonalTitleEntry(rating: 5),
          stillAllowed: () => false,
        ),
        isFalse,
      );
      expect(store.entryFor(_item), isNull);

      await store.save(
        _item,
        const PersonalTitleEntry(rating: 5, note: 'before'),
        stillAllowed: () => true,
      );
      var checks = 0;
      final ok = await store.save(
        _item,
        const PersonalTitleEntry(rating: 1, note: 'after'),
        // Open for the pre-check, closed for the post-check:
        // the flip landed while Hive was writing.
        stillAllowed: () => ++checks == 1,
      );
      expect(ok, isFalse);
      expect(store.entryFor(_item)?.note, 'before');
      expect(store.entryFor(_item)?.rating, 5);
    });

    test('empty entry and delete remove the row', () async {
      await store.save(
        _item,
        const PersonalTitleEntry(rating: 7),
        stillAllowed: () => true,
      );
      await store.save(
        _item,
        const PersonalTitleEntry(),
        stillAllowed: () => true,
      );
      expect(store.entryFor(_item), isNull);
      await store.save(
        _item,
        const PersonalTitleEntry(note: 'x'),
        stillAllowed: () => true,
      );
      expect(
        await store.delete(_item, stillAllowed: () => false),
        isFalse,
      );
      expect(store.entryFor(_item), isNotNull);
      expect(await store.delete(_item, stillAllowed: () => true), isTrue);
      expect(store.entryFor(_item), isNull);
    });
  });

  group('DetailPersonalSection widget', () {
    late Directory dir;
    late PersonalTitleStore store;
    var allowed = true;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('personal_widget');
      Hive.init(dir.path);
      await PersonalTitleStore.init();
      store = PersonalTitleStore(nowMs: () => 99);
      allowed = true;
      await store.save(
        _item,
        const PersonalTitleEntry(
          rating: 8,
          note: 'my private note',
          tags: ['favorite'],
          episodeNotes: {'ep1': 'ep note'},
          episodeLabels: {'ep1': 'Episode 1'},
        ),
        stillAllowed: () => true,
      );
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Widget host({bool tv = false}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: DetailPersonalSection(
            item: _item,
            isAdult: false,
            episodes: const [
              Episode(
                id: EntityId('ep1'),
                title: 'One',
                number: 1,
                url: WebUrl('http://test/ep1'),
              ),
            ],
            isReading: false,
            tv: tv,
            store: store,
            allowedOverride: () => allowed,
          ),
        ),
      ),
    );

    testWidgets('shows rating/note/tags/episode note; closed gate hides all',
        (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text('Your notes & rating'), findsOneWidget);
      expect(find.text('Your rating: 8/10'), findsOneWidget);
      expect(find.text('my private note'), findsOneWidget);
      expect(find.text('#favorite'), findsOneWidget);
      expect(find.text('ep note'), findsOneWidget);

      allowed = false;
      // A revision bump rebuilds the section under the closed gate.
      store.revision.value++;
      await tester.pumpAndSettle();
      expect(find.text('my private note'), findsNothing);
      expect(find.text('Your notes & rating'), findsNothing);
    });

    testWidgets('editor saves a new rating and note', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('personal-edit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(ChoiceChip, '10'));
      await tester.pump();
      await tester.enterText(
        find.byType(TextField).first,
        'even better on rewatch',
      );
      // Saving writes Hive (real IO): let it drain in the real
      // async zone instead of the widget test's fake one.
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(store.entryFor(_item)?.rating, 10);
      expect(store.entryFor(_item)?.note, 'even better on rewatch');
      // Episode note survives an edit that never touched it.
      expect(store.entryFor(_item)?.episodeNotes, {'ep1': 'ep note'});
    });

    testWidgets('TV variant renders D-pad focusable actions', (tester) async {
      await tester.pumpWidget(host(tv: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('personal-edit')), findsOneWidget);
      expect(find.text('my private note'), findsOneWidget);
    });
  });
}
