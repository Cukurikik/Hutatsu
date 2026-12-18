import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/detail/detail_media_gallery.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  group('detailSensitiveMediaAllowed (fail-closed)', () {
    test('non-adult media stays available under every gate', () {
      for (final nsfw in [true, false]) {
        for (final kids in [true, false]) {
          for (final incognito in [true, false]) {
            expect(
              detailSensitiveMediaAllowed(
                isAdult: false,
                nsfwAllowed: nsfw,
                isKids: kids,
                incognito: incognito,
              ),
              isTrue,
            );
          }
        }
      }
    });

    test('adult media needs NSFW on, non-Kids, incognito off — all three', () {
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          nsfwAllowed: true,
          isKids: false,
          incognito: false,
        ),
        isTrue,
      );
      // Each single closed gate refuses on its own.
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          nsfwAllowed: false,
          isKids: false,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          nsfwAllowed: true,
          isKids: true,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        detailSensitiveMediaAllowed(
          isAdult: true,
          nsfwAllowed: true,
          isKids: false,
          incognito: true,
        ),
        isFalse,
      );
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
    Widget host({required bool Function() canOpen}) => MaterialApp(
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
