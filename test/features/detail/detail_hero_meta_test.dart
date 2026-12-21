import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/detail/detail_hero_meta.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _app(Widget child, {Locale locale = const Locale('id')}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: locale,
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('detailHeroRating', () {
    test('IMDb wins over the tracker score', () {
      expect(detailHeroRating(imdbRating: '8.5', score: 74), '8.5');
    });

    test('tracker score is shown on a 0-10 scale', () {
      expect(detailHeroRating(score: 74), '7.4');
    });

    test('missing or implausible ratings stay unknown', () {
      expect(detailHeroRating(), isNull);
      expect(detailHeroRating(imdbRating: '0', score: 0), isNull);
      expect(detailHeroRating(imdbRating: 'n/a', score: -5), isNull);
      expect(detailHeroRating(imdbRating: '42', score: 101), isNull);
    });

    test('an implausible IMDb value falls back to a real score', () {
      expect(detailHeroRating(imdbRating: '42', score: 80), '8.0');
    });
  });

  group('detailHeroYear / detailHeroGenres', () {
    test('blank and literal-unknown years stay unknown', () {
      expect(detailHeroYear(null), isNull);
      expect(detailHeroYear('  '), isNull);
      expect(detailHeroYear('unknown'), isNull);
      expect(detailHeroYear('0'), isNull);
      expect(detailHeroYear('0000'), isNull);
      expect(detailHeroYear('N/A'), isNull);
      expect(detailHeroYear(' 2026 '), '2026');
      expect(detailHeroYear('Spring 2026'), '2026');
      expect(detailHeroYear('12026'), isNull);
    });

    test('genres are trimmed, deduped and capped at three', () {
      expect(
        detailHeroGenres([' Action ', 'action', '', 'Drama', 'Comedy', 'Horror']),
        ['Action', 'Drama', 'Comedy'],
      );
    });
  });

  group('age gate deleted (owner order)', () {
    test('detail never blocked by age classification', () {
      for (final isKids in [true, false]) {
        expect(
          detailBlockedForKids(
            isKids: isKids,
            itemIsAdult: true,
            detailIsAdult: true,
            genres: ['Hentai', 'Ecchi'],
            ageRating: 'TV-MA',
          ),
          isFalse,
        );
        expect(
          detailKidsClassification(
            isKids: isKids,
            itemIsAdult: false,
            detailIsAdult: false,
          ),
          DetailKidsClassification.allowed,
        );
      }
      expect(detailIsKidsProfile(), isFalse);
    });

    test('age rating classifier stays as honest label info', () {
      for (final rating in ['18', 'FSK 18', 'R18+', 'MA15+', 'TV-MA', 'R']) {
        expect(detailAgeRatingIsAdult(rating), isTrue, reason: rating);
      }
      for (final rating in ['PG-13', 'TV-14', 'TV-PG', '12', null, '']) {
        expect(detailAgeRatingIsAdult(rating), isFalse, reason: '$rating');
      }
    });
  });

  testWidgets('hero meta shows rating, year, genres and badges', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const DetailHeroMeta(
          imdbRating: '8.5',
          score: 74,
          year: '2026',
          genres: ['Action', 'Fantasy'],
          ageRating: 'TV-14',
          quality: 'hd',
          centered: true,
        ),
      ),
    );

    expect(find.byKey(const ValueKey('detail-hero-meta')), findsOneWidget);
    expect(find.text('8.5'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('ACTION • FANTASY'), findsOneWidget);
    expect(find.text('TV-14'), findsOneWidget);
    expect(find.text('HD'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Rating 8.5, Tahun 2026, Genre Action, Fantasy, TV-14, HD'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('missing hero facts are honest unknowns, never invented', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const DetailHeroMeta()));

    expect(find.text('Rating belum diketahui'), findsOneWidget);
    expect(find.text('Tahun belum diketahui'), findsOneWidget);
    expect(find.text('Genre belum diketahui'), findsOneWidget);
  });

  testWidgets('hero meta wraps on a narrow screen at large text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: DetailHeroMeta(
            score: 91,
            year: '2026',
            genres: ['Science Fiction', 'Adventure', 'Drama'],
            ageRating: 'TV-14',
            quality: '4K',
            extraFacts: ['3 musim'],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('9.1'), findsOneWidget);
    expect(find.text('3 musim'), findsOneWidget);
  });

  testWidgets('Kids blocked page explains itself and offers a way back', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const DetailKidsBlocked()));

    expect(find.byKey(const ValueKey('detail-kids-blocked')), findsOneWidget);
    expect(find.text('Tidak tersedia untuk profil Anak'), findsOneWidget);
    final back = find.widgetWithText(OutlinedButton, 'Kembali');
    expect(back, findsOneWidget);
    expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
  });
}
