import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/personal/personal_title_store.dart';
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

    test('fromMap survives Infinity/NaN/extreme numerics', () {
      for (final bad in [
        double.infinity,
        double.negativeInfinity,
        double.nan,
        1e308,
        -1e308,
      ]) {
        final entry = PersonalTitleEntry.fromMap({
          'rating': bad,
          'note': 'kept',
          'updatedAtMs': bad,
        });
        expect(entry, isNotNull, reason: '$bad must degrade, not throw');
        expect(entry!.rating, isNull);
        expect(entry.note, 'kept');
        expect(entry.updatedAtMs, 0);
      }
    });

    test('zero-width/format chars stripped, ZWJ emoji kept', () {
      expect(
        sanitizePersonalNote('a\u200Bb\u200Cc\u2060d\u00ADe\u180Ef\u206Ag'),
        'abcdefg',
      );
      // Family emoji is ZWJ-joined; stripping ZWJ would split it.
      const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}';
      expect(sanitizePersonalNote(family), family);
    });

    test('fullwidth hash tags dedupe with plain and ASCII hash', () {
      expect(parsePersonalTags('＃Favorite, #favorite, favorite'), [
        'favorite',
      ]);
    });

    test('long episode keys hash instead of colliding on truncation', () {
      final prefix = 'e' * 300;
      final a = '${prefix}A';
      final b = '${prefix}B';
      final keyA = personalEpisodeKey(a);
      final keyB = personalEpisodeKey(b);
      expect(keyA, isNot(keyB));
      expect(keyA.runes.length, lessThanOrEqualTo(maxEpisodeKeyRunes));
      // Idempotent, and short ids pass through untouched.
      expect(personalEpisodeKey(keyA), keyA);
      expect(personalEpisodeKey('ep1'), 'ep1');
      final entry = PersonalTitleEntry.fromMap({
        'episodeNotes': {a: 'note A', b: 'note B'},
        'episodeLabels': {a: 'Episode A', b: 'Episode B'},
      });
      expect(entry!.episodeNotes, {keyA: 'note A', keyB: 'note B'});
      expect(entry.episodeLabels, {keyA: 'Episode A', keyB: 'Episode B'});
    });

    test('episode keys strip bidi/control spoofing chars', () {
      final entry = PersonalTitleEntry.fromMap({
        'episodeNotes': {'ep\u202E1\u200B': 'note'},
        'episodeLabels': {'ep1': 'Episode 1'},
      });
      expect(entry!.episodeNotes.keys, ['ep1']);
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

    test('current adult classification overrides stale snapshot', () {
      const entries = [
        PersonalTitleEntry(
          rating: 9,
          note: 'saved before it was marked adult',
          sourceId: SourceId('test'),
          titleId: EntityId('show-1'),
        ),
      ];
      final summary = summarizePersonalTitles(
        entries,
        includeAdult: false,
        isAdultNow: (_) => true,
      );
      expect(summary.ratedCount, 0);
      expect(summary.noteCount, 0);
    });
  });

  group('PersonalTitleStore (Hive, per owner+profile)', () {
    late Directory dir;
    var identity = 'account-a:default';
    late PersonalTitleStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('personal_titles');
      Hive.init(dir.path);
      await PersonalTitleStore.init();
      identity = 'account-a:default';
      store = PersonalTitleStore(
        currentIdentity: () => identity,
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

      identity = 'account-a:kids-1';
      expect(store.entryFor(_item), isNull);
      expect(store.all(), isEmpty);
      identity = 'account-a:default';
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

    test('two accounts sharing the default profile stay isolated',
        () async {
      await store.save(
        _item,
        const PersonalTitleEntry(rating: 9, note: 'account A secret'),
        stillAllowed: () => true,
      );
      // Same profile id, different owner: the legacy default
      // bucket leak must not surface A's note under B.
      identity = 'account-b:default';
      expect(store.entryFor(_item), isNull);
      expect(store.all(), isEmpty);
      await store.save(
        _item,
        const PersonalTitleEntry(rating: 3, note: 'account B note'),
        stillAllowed: () => true,
      );
      identity = 'account-a:default';
      expect(store.entryFor(_item)?.note, 'account A secret');
      identity = 'account-b:default';
      expect(store.entryFor(_item)?.note, 'account B note');
      // Unknown identity reads/writes nothing.
      final unknown = PersonalTitleStore(currentIdentity: () => null);
      expect(unknown.entryFor(_item), isNull);
      expect(unknown.all(), isEmpty);
      expect(
        await unknown.save(
          _item,
          const PersonalTitleEntry(note: 'nowhere'),
          stillAllowed: () => true,
        ),
        isFalse,
      );
    });

    test('legacy owner-less rows are invisible to every account',
        () async {
      final box = Hive.box(PersonalTitleStore.boxName);
      // Pre-owner-scoping key shapes: unprefixed default bucket
      // and p:<profile>:: bucket. No owner = unattributable, so
      // fail-closed: shown to nobody, deleted by nobody.
      await box.put('test::show-1', {'note': 'legacy default'});
      await box.put('p:default::test::show-1', {'note': 'legacy p'});
      for (final who in ['account-a:default', 'account-b:default', 'local:default']) {
        identity = who;
        expect(store.entryFor(_item), isNull, reason: who);
        expect(store.all(), isEmpty, reason: who);
      }
      expect(box.get('test::show-1'), isNotNull);
      expect(box.get('p:default::test::show-1'), isNotNull);
    });

    test('rollback does not clobber a newer write for the same title',
        () async {
      await store.save(
        _item,
        const PersonalTitleEntry(note: 'before'),
        stillAllowed: () => true,
      );
      var firstAllowed = true;
      final first = store.save(
        _item,
        const PersonalTitleEntry(note: 'first (gate closes)'),
        stillAllowed: () => firstAllowed,
      );
      final second = store.save(
        _item,
        const PersonalTitleEntry(note: 'second (newer)'),
        stillAllowed: () => true,
      );
      firstAllowed = false;
      expect(await first, isFalse);
      expect(await second, isTrue);
      expect(store.entryFor(_item)?.note, 'second (newer)');
    });

    // Re-review probe: two concurrent writes, BOTH gates close
    // mid-write. Generation-only rollback leaked 'first' (first
    // rollback skipped as superseded, second restored 'first' as
    // its previous). Serialized per key, final must be 'before'.
    test('two concurrent saves, both gates close: final is before',
        () async {
      await store.save(
        _item,
        const PersonalTitleEntry(note: 'before'),
        stillAllowed: () => true,
      );
      bool Function() closesMidWrite() {
        var checks = 0;
        return () => ++checks == 1;
      }

      final first = store.save(
        _item,
        const PersonalTitleEntry(note: 'first'),
        stillAllowed: closesMidWrite(),
      );
      final second = store.save(
        _item,
        const PersonalTitleEntry(note: 'second'),
        stillAllowed: closesMidWrite(),
      );
      expect(await first, isFalse);
      expect(await second, isFalse);
      expect(store.entryFor(_item)?.note, 'before');
    });

    test('concurrent save+delete, both gates close: final is before',
        () async {
      await store.save(
        _item,
        const PersonalTitleEntry(note: 'before'),
        stillAllowed: () => true,
      );
      bool Function() closesMidWrite() {
        var checks = 0;
        return () => ++checks == 1;
      }

      final save = store.save(
        _item,
        const PersonalTitleEntry(note: 'first'),
        stillAllowed: closesMidWrite(),
      );
      final delete = store.delete(_item, stillAllowed: closesMidWrite());
      expect(await save, isFalse);
      expect(await delete, isFalse);
      expect(store.entryFor(_item)?.note, 'before');

      // Reverse order: delete first, then save, both gates close.
      final delete2 = store.delete(_item, stillAllowed: closesMidWrite());
      final save2 = store.save(
        _item,
        const PersonalTitleEntry(note: 'second'),
        stillAllowed: closesMidWrite(),
      );
      expect(await delete2, isFalse);
      expect(await save2, isFalse);
      expect(store.entryFor(_item)?.note, 'before');
    });
  });

  group('DetailPersonalSection widget', () {
    late Directory dir;
    late PersonalTitleStore store;
    var allowed = true;
    var identity = 'account-a:default';

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('personal_widget');
      Hive.init(dir.path);
      await PersonalTitleStore.init();
      identity = 'account-a:default';
      store = PersonalTitleStore(
        currentIdentity: () => identity,
        nowMs: () => 99,
      );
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
      // Gate closing hides the TV section too, at once.
      allowed = false;
      store.revision.value++;
      await tester.pumpAndSettle();
      expect(find.text('my private note'), findsNothing);
      expect(find.byKey(const ValueKey('personal-edit')), findsNothing);
    });

    testWidgets('save refused by closed gate toasts and stays open',
        (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('personal-edit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TextField), findsWidgets);
      allowed = false;
      store.revision.value++;
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      // Not a silent close: toast shown, dialog still open, the
      // stored entry untouched.
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(store.entryFor(_item)?.note, 'my private note');
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets(
        'profile switch while editor open pulls draft and refuses save',
        (tester) async {
      // Profile B already has its own entry for this title.
      await tester.runAsync(() async {
        identity = 'account-a:profile-b';
        await store.save(
          _item,
          const PersonalTitleEntry(rating: 2, note: 'B own note'),
          stillAllowed: () => true,
        );
        identity = 'account-a:default';
      });
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('personal-edit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
        find.byType(TextField).first,
        'A draft that must not leak',
      );
      // Async profile switch lands while the editor is open; the
      // revision bump stands in for the profile-change listenable
      // that fires with it in production.
      identity = 'account-a:profile-b';
      store.revision.value++;
      await tester.pump();
      expect(find.text('A draft that must not leak'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      // B's bucket untouched, A's original entry untouched.
      expect(store.entryFor(_item)?.note, 'B own note');
      expect(store.entryFor(_item)?.rating, 2);
      identity = 'account-a:default';
      expect(store.entryFor(_item)?.note, 'my private note');
    });

    testWidgets(
        'profile switch while delete confirm open deletes nothing',
        (tester) async {
      await tester.runAsync(() async {
        identity = 'account-a:profile-b';
        await store.save(
          _item,
          const PersonalTitleEntry(note: 'B own note'),
          stillAllowed: () => true,
        );
        identity = 'account-a:default';
      });
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('personal-delete')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      identity = 'account-a:profile-b';
      store.revision.value++;
      await tester.pump();
      await tester.runAsync(() async {
        // Confirm button in the dialog (the section's own delete
        // action is behind the barrier).
        await tester.tap(find.text('Delete').last);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      expect(store.entryFor(_item)?.note, 'B own note');
      identity = 'account-a:default';
      expect(store.entryFor(_item)?.note, 'my private note');
    });
  });

  group('Android backup rules (personal box excluded)', () {
    // Exact (domain, path) pairs, not substrings: Hive lives in
    // <dataDir>/app_flutter (getDir("flutter")), which is the
    // backup "root" domain. domain="file" would point at the
    // nonexistent files/app_flutter and exclude nothing.
    List<(String, String)> excludesOf(String path) => [
      for (final m in RegExp(
        r'<exclude domain="([^"]+)" path="([^"]+)"/>',
      ).allMatches(File(path).readAsStringSync()))
        (m.group(1)!, m.group(2)!),
    ];

    const personal = [
      ('root', 'app_flutter/personal_titles.hive'),
      ('root', 'app_flutter/personal_titles.lock'),
      ('root', 'app_flutter/personal_titles.hive.corrupt'),
    ];
    const companion = ('sharedpref', 'companion_pairing.xml');
    // Release-schedule opt-ins (merge union): same root domain,
    // per account+profile rows must not ride backup either.
    const release = [
      ('root', 'app_flutter/release_subscriptions.hive'),
      ('root', 'app_flutter/release_subscriptions.lock'),
    ];
    // Offline Detail snapshots are identity-scoped cache in the same
    // Hive directory (root/app_flutter), so the same domain applies:
    // domain="file" would point at files/app_flutter and exclude
    // nothing.
    const offline = [
      ('root', 'app_flutter/detail_offline_cache.hive'),
      ('root', 'app_flutter/detail_offline_cache.lock'),
      ('root', 'app_flutter/detail_offline_cache.hive.corrupt'),
    ];

    test('backup rules: exact domains and paths', () {
      expect(
        excludesOf(
          'android/app/src/main/res/xml/companion_backup_rules.xml',
        ).toSet(),
        {companion, ...personal, ...release, ...offline},
      );
    });

    test('extraction rules: cloud + transfer, exact domains', () {
      final excludes = excludesOf(
        'android/app/src/main/res/xml/companion_extraction_rules.xml',
      );
      // Each exclude appears once per section (cloud-backup and
      // device-transfer), companion included, nothing else.
      for (final pair in [companion, ...personal, ...release, ...offline]) {
        expect(excludes.where((e) => e == pair).length, 2, reason: '$pair');
      }
      expect(excludes.length, 18);
    });
  });
}
