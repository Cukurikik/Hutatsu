import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_focus_preview.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/core/tv/tv_poster_tile.dart';

Widget _tile({
  VoidCallback? onTap,
  VoidCallback? onLongPress,
  bool withMeta = true,
  bool autofocus = true,
}) {
  return SizedBox(
    width: 180,
    child: TvPosterTile(
      title: 'Frieren',
      autofocus: autofocus,
      scoreBadge: withMeta ? 91 : null,
      qualityBadge: withMeta ? 'HD' : null,
      genres: withMeta ? const ['Fantasy', 'Drama', 'Adventure', 'Extra'] : const [],
      onTap: onTap ?? () {},
      onLongPress: onLongPress,
    ),
  );
}

Widget _app(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

Future<void> _holdOk(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
  await tester.pump(const Duration(milliseconds: 600));
  await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  group('tvPreviewMetaLine / genres / hasInfo', () {
    test('stated values only, score out of ten', () {
      expect(
        tvPreviewMetaLine(releaseYear: 2023, score: 91, quality: ' HD '),
        '2023  ·  ★ 9.1  ·  HD',
      );
      expect(tvPreviewMetaLine(releaseYear: 0, score: 101, quality: ' '), isNull);
      expect(tvPreviewMetaLine(), isNull);
    });

    test('genres trimmed, deduped, capped', () {
      expect(
        tvPreviewGenres(const [' Fantasy ', 'fantasy', '', 'Drama', 'Action', 'X']),
        ['Fantasy', 'Drama', 'Action'],
      );
    });

    test('title alone is not preview info; english title is', () {
      expect(tvPreviewHasInfo(title: 'Frieren'), isFalse);
      expect(
        tvPreviewHasInfo(title: 'Frieren', englishTitle: 'Frieren'),
        isFalse,
      );
      expect(
        tvPreviewHasInfo(
          title: 'Sousou no Frieren',
          englishTitle: 'Frieren',
        ),
        isTrue,
      );
    });
  });

  testWidgets('resting focus reveals silent preview, leaving hides it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _tile(),
            TvFocusable(
              onTap: () {},
              semanticLabel: 'Other',
              child: const SizedBox(width: 80, height: 80),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(TvFocusPreviewPanel), findsNothing);

    // Just short of the dwell: still no preview.
    await tester.pump(kTvFocusPreviewDelay - const Duration(milliseconds: 100));
    expect(find.byType(TvFocusPreviewPanel), findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(kTvFocusPreviewFade);
    expect(find.byType(TvFocusPreviewPanel), findsOneWidget);
    expect(find.textContaining('★ 9.1'), findsOneWidget);
    expect(find.text('Fantasy · Drama · Adventure'), findsOneWidget);

    // D-pad away: preview ends with the rest.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(kTvFocusPreviewFade);
    expect(find.byType(TvFocusPreviewPanel), findsNothing);
  });

  testWidgets('quick focus pass earns no preview', (tester) async {
    await tester.pumpWidget(
      _app(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _tile(),
            TvFocusable(
              onTap: () {},
              semanticLabel: 'Other',
              child: const SizedBox(width: 80, height: 80),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(kTvFocusPreviewDelay + const Duration(milliseconds: 300));
    expect(find.byType(TvFocusPreviewPanel), findsNothing);
  });

  testWidgets('card with no metadata beyond title shows no preview', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_tile(withMeta: false)));
    await tester.pump();
    await tester.pump(kTvFocusPreviewDelay + const Duration(milliseconds: 300));
    expect(find.byType(TvFocusPreviewPanel), findsNothing);
  });

  testWidgets('reduced motion still previews after dwell', (tester) async {
    await tester.pumpWidget(_app(_tile(), disableAnimations: true));
    await tester.pump();
    await tester.pump(kTvFocusPreviewDelay + const Duration(milliseconds: 50));
    await tester.pump();
    expect(find.byType(TvFocusPreviewPanel), findsOneWidget);
  });

  testWidgets(
    'held OK opens context menu; Info pins preview and focus returns',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(_tile(onTap: () => taps++)));
      await tester.pump();

      await _holdOk(tester);
      expect(find.text('View Details'), findsOneWidget);
      expect(find.text('Info'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(taps, 0);

      // Down to Info, OK.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Menu closed, preview pinned without re-earning the dwell, and
      // focus is back on the tile (short OK still opens it).
      expect(find.text('View Details'), findsNothing);
      expect(find.byType(TvFocusPreviewPanel), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(taps, 1);
    },
  );

  testWidgets('context menu View Details opens the title once', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(_app(_tile(onTap: () => taps++)));
    await tester.pump();
    await _holdOk(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, 1);
    expect(find.text('View Details'), findsNothing);
  });

  testWidgets('caller long-press handler is preserved, no default menu', (
    tester,
  ) async {
    var longs = 0;
    await tester.pumpWidget(_app(_tile(onLongPress: () => longs++)));
    await tester.pump();
    await _holdOk(tester);
    expect(longs, 1);
    expect(find.text('View Details'), findsNothing);
  });
}
