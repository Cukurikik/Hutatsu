import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/features/detail/detail_media_gallery.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  group('detailSensitiveMediaAllowed (fail-closed)', () {
    test('non-adult media stays available under every gate', () {
      for (final adultMeta in [true, false]) {
        for (final kids in [true, false]) {
          for (final incognito in [true, false]) {
            expect(
              detailSensitiveMediaAllowed(
                isAdult: false,
                adultMetadata: adultMeta,
                isKids: kids,
                incognito: incognito,
              ),
              isTrue,
            );
          }
        }
      }
    });

    test('adult media needs adult-metadata on, non-Kids, incognito off', () {
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          adultMetadata: true,
          isKids: false,
          incognito: false,
        ),
        isTrue,
      );
      // Each single closed gate refuses on its own.
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          adultMetadata: false,
          isKids: false,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          adultMetadata: true,
          isKids: true,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          adultMetadata: true,
          isKids: false,
          incognito: true,
        ),
        isFalse,
      );
    });
  });

  group('detailSensitiveMediaAllowedForPrefs (toggle wiring)', () {
    late Directory dir;
    late PlaybackPrefs prefs;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('detail_gate');
      Hive.init(dir.path);
      await Hive.openBox(PlaybackPrefs.boxName);
      prefs = PlaybackPrefs();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    bool allowed({
      PlaybackPrefs? withPrefs,
      bool nullPrefs = false,
      bool profileLoaded = true,
      bool isKids = false,
      bool incognito = false,
    }) => detailSensitiveMediaAllowedForPrefs(
      isAdult: true,
      prefs: nullPrefs ? null : (withPrefs ?? prefs),
      profileLoaded: profileLoaded,
      isKids: isKids,
      incognito: incognito,
    );

    test('catalogue off + NSFW sources on stays closed', () async {
      await prefs.setAdultMetadata(false);
      await prefs.setNsfwSources(true);
      expect(allowed(), isFalse);
    });

    test('catalogue on + NSFW sources off opens (non-Kids, no incognito)',
        () async {
      await prefs.setAdultMetadata(true);
      await prefs.setNsfwSources(false);
      expect(allowed(), isTrue);
      // Kids / incognito still close it with the catalogue on.
      expect(allowed(isKids: true), isFalse);
      expect(allowed(incognito: true), isFalse);
    });

    test('setAdultMetadata bumps adultMetadataChanges for live flip',
        () async {
      final before = PlaybackPrefs.adultMetadataChanges.value;
      await prefs.setAdultMetadata(true);
      expect(PlaybackPrefs.adultMetadataChanges.value, before + 1);
      await prefs.setAdultMetadata(false);
      expect(PlaybackPrefs.adultMetadataChanges.value, before + 2);
    });

    test('unloaded profile and missing prefs count as closed', () async {
      await prefs.setAdultMetadata(true);
      // Stored profile may be Kids; until load lands the non-Kids
      // fallback must not open the gate.
      expect(allowed(profileLoaded: false), isFalse);
      expect(allowed(nullPrefs: true), isFalse);
    });
  });

  group('detailTrailerId', () {
    test('trims and rejects blank ids', () {
      expect(detailTrailerId(' abc123 '), 'abc123');
      expect(detailTrailerId('   '), isNull);
      expect(detailTrailerId(''), isNull);
      expect(detailTrailerId(null), isNull);
    });
  });

  group('DetailGatedTrailerBackdrop (hero gate flip)', () {
    testWidgets(
      'gate closing unmounts and disposes the resolved player',
      (tester) async {
        var disposed = 0;
        final future = Future<String?>.value(' abc123 ');
        Widget host(bool gateAllowed) => MaterialApp(
          home: DetailGatedTrailerBackdrop(
            allowed: gateAllowed,
            trailer: future,
            cover: const Text('cover'),
            playerBuilder: (id) =>
                _PlayerProbe(id: id, onDispose: () => disposed++),
          ),
        );

        await tester.pumpWidget(host(true));
        await tester.pump();
        // Trimmed id reaches the player.
        expect(find.text('player:abc123'), findsOneWidget);
        expect(disposed, 0);

        // Same resolved future, gate now closed: the stale-snapshot
        // trap. The player must leave the tree and dispose, not keep
        // autoplaying under the cover branch.
        await tester.pumpWidget(host(false));
        await tester.pump();
        expect(find.text('player:abc123'), findsNothing);
        expect(find.text('cover'), findsOneWidget);
        expect(disposed, 1);

        // Reopening remounts on the same resolved future.
        await tester.pumpWidget(host(true));
        await tester.pump();
        await tester.pump();
        expect(find.text('player:abc123'), findsOneWidget);
      },
    );

    testWidgets('whitespace-only id never mounts a player', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DetailGatedTrailerBackdrop(
            allowed: true,
            trailer: Future<String?>.value('   '),
            cover: const Text('cover'),
            playerBuilder: (id) => Text('player:$id'),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('cover'), findsOneWidget);
      expect(find.textContaining('player:'), findsNothing);
    });
  });

  group('detailGalleryArt', () {
    test('poster then backdrop, trimmed and deduplicated', () {
      final art = detailGalleryArt(
        poster: ' https://img.example/p.jpg ',
        backdrop: 'https://img.example/b.jpg',
      );
      expect(art.map((a) => a.kind), [
        DetailArtKind.poster,
        DetailArtKind.backdrop,
      ]);
      expect(art.first.url, 'https://img.example/p.jpg');
      expect(
        detailGalleryArt(
          poster: 'https://img.example/same.jpg',
          backdrop: 'https://img.example/same.jpg',
        ),
        hasLength(1),
      );
    });

    test('missing metadata is honestly empty, never a placeholder', () {
      expect(detailGalleryArt(), isEmpty);
      expect(detailGalleryArt(poster: '  ', backdrop: ''), isEmpty);
      expect(
        detailGalleryArt(backdrop: 'https://img.example/b.jpg').single.kind,
        DetailArtKind.backdrop,
      );
    });
  });

  group('DetailGallerySection', () {
    Widget host({
      required bool Function() canOpen,
      Listenable? gateChanges,
    }) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: DetailGallerySection(
          art: detailGalleryArt(
            poster: 'https://img.example/p.jpg',
            backdrop: 'https://img.example/b.jpg',
          ),
          headers: null,
          canOpen: canOpen,
          gateChanges: gateChanges,
        ),
      ),
    );

    testWidgets('shows both thumbnails and opens the zoom viewer', (
      tester,
    ) async {
      await tester.pumpWidget(host(canOpen: () => true));
      await tester.pump();
      expect(find.text('Gallery'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('detail-gallery-poster')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('detail-gallery-backdrop')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('detail-gallery-poster')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsWidgets);
      expect(find.text('1 / 2'), findsOneWidget);
    });

    testWidgets('a gate closed at tap time refuses the open', (tester) async {
      var allowed = true;
      await tester.pumpWidget(host(canOpen: () => allowed));
      await tester.pump();
      allowed = false;
      await tester.tap(find.byKey(const ValueKey('detail-gallery-poster')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
    });

    testWidgets('open viewer withdraws art when the gate flips closed', (
      tester,
    ) async {
      var allowed = true;
      final changes = ValueNotifier<int>(0);
      addTearDown(changes.dispose);
      await tester.pumpWidget(
        host(canOpen: () => allowed, gateChanges: changes),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('detail-gallery-poster')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsWidgets);

      // Async flip while the route is already pushed (profile merge
      // landing as Kids, toggle): no swipe/rebuild needed.
      allowed = false;
      changes.value++;
      await tester.pump();
      expect(find.byType(InteractiveViewer), findsNothing);
    });

    testWidgets('empty art renders nothing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: DetailGallerySection(
              art: [],
              headers: null,
              canOpen: _always,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Gallery'), findsNothing);
    });
  });
}

bool _always() => true;

/// Stand-in for the hero trailer player: proves unmount via dispose.
class _PlayerProbe extends StatefulWidget {
  const _PlayerProbe({required this.id, required this.onDispose});

  final String id;
  final VoidCallback onDispose;

  @override
  State<_PlayerProbe> createState() => _PlayerProbeState();
}

class _PlayerProbeState extends State<_PlayerProbe> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text('player:${widget.id}');
}
