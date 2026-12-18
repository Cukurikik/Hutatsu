// Rendering seam for Echo synced lyrics (flutter_lyric).
// Fixtures are invented; no real lyrics or network.
import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_declarative_lyrics.dart';
import 'package:hutatsu/core/echo/echo_lyric_view.dart';

const _openGate = EchoLyricsGateContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
  adultContentEnabled: false,
);

const _lrc = '[00:01.00] first line\n'
    '[00:05.50] second line\n'
    '[00:09.000]\n'
    '[00:12.25] last line\n';

EchoLyricsResolution _resolved({
  EchoLyricsGateContext gate = _openGate,
  bool trackExplicit = false,
  bool candidateExplicit = false,
}) {
  final builtin = EchoLyricsCandidate.builtin(
    lrc: _lrc,
    isExplicit: candidateExplicit,
  );
  return resolveEchoLyrics(
    gate: gate,
    trackExplicit: trackExplicit,
    pluginEntries: const [],
    builtin: builtin,
  );
}

Widget _host({
  EchoLyricsGateContext gate = _openGate,
  bool? trackExplicit = false,
  EchoLyricsResolution? resolution,
  Duration position = Duration.zero,
  ValueNotifier<Duration>? positionListenable,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 400,
        height: 600,
        child: EchoSyncedLyricsView(
          gate: gate,
          trackExplicit: trackExplicit,
          resolution: resolution ?? _resolved(),
          position: position,
          positionListenable: positionListenable,
        ),
      ),
    ),
  );
}

void main() {
  group('echoLyricDocumentFor', () {
    test('maps validated lines with ends and no metadata tags', () {
      final document = echoLyricDocumentFor(
        gate: _openGate,
        trackExplicit: false,
        resolution: _resolved(),
      )!;
      expect(document.tags, isEmpty);
      expect(document.title, isEmpty);
      expect(document.artist, isEmpty);
      expect(document.offset, Duration.zero);
      expect(
        document.lines.map((l) => l.start.inMilliseconds),
        [1000, 5500, 9000, 12250],
      );
      expect(
        document.lines.map((l) => l.end?.inMilliseconds),
        [5500, 9000, 12250, null],
      );
      expect(document.lines[2].text, isEmpty);
    });

    test('fail-closed: identity, Kids and incognito produce nothing',
        () {
      for (final gate in const [
        EchoLyricsGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
          adultContentEnabled: true,
        ),
        EchoLyricsGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          adultContentEnabled: true,
        ),
        EchoLyricsGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          adultContentEnabled: true,
        ),
      ]) {
        expect(
          echoLyricDocumentFor(
            gate: gate,
            trackExplicit: false,
            resolution: _resolved(),
          ),
          isNull,
        );
      }
    });

    test('explicit or unknown track needs the 18+ gate open', () {
      expect(
        echoLyricDocumentFor(
          gate: _openGate,
          trackExplicit: true,
          resolution: _resolved(),
        ),
        isNull,
      );
      // Unknown explicit status is treated as explicit.
      expect(
        echoLyricDocumentFor(
          gate: _openGate,
          trackExplicit: null,
          resolution: _resolved(),
        ),
        isNull,
      );
      const adultGate = EchoLyricsGateContext(
        identityLoaded: true,
        isKids: false,
        incognito: false,
        adultContentEnabled: true,
      );
      expect(
        echoLyricDocumentFor(
          gate: adultGate,
          trackExplicit: null,
          resolution: _resolved(gate: adultGate),
        ),
        isNotNull,
      );
    });

    test('explicit candidate is refused under a closed 18+ gate '
        'even if the resolution was built elsewhere', () {
      // Hand-built resolution bypassing resolveEchoLyrics
      // filtering: the adapter must still refuse.
      final candidate =
          EchoLyricsCandidate.builtin(lrc: _lrc, isExplicit: true)!;
      expect(
        echoLyricDocumentFor(
          gate: _openGate,
          trackExplicit: false,
          resolution: EchoLyricsResolution(candidate: candidate),
        ),
        isNull,
      );
    });

    test('blocked or empty resolution produces nothing', () {
      expect(
        echoLyricDocumentFor(
          gate: _openGate,
          trackExplicit: false,
          resolution: const EchoLyricsResolution(
            blockReason: EchoLyricsBlockReason.kidsProfile,
          ),
        ),
        isNull,
      );
      expect(
        echoLyricDocumentFor(
          gate: _openGate,
          trackExplicit: false,
          resolution: const EchoLyricsResolution(),
        ),
        isNull,
      );
    });
  });

  group('EchoSyncedLyricsView', () {
    testWidgets('mounts the lyric view when the gate is open',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pump();
      expect(find.byType(LyricView), findsOneWidget);
    });

    testWidgets('mounts nothing for Kids, incognito or unknown '
        'explicit status', (tester) async {
      for (final gate in const [
        EchoLyricsGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          adultContentEnabled: true,
        ),
        EchoLyricsGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          adultContentEnabled: true,
        ),
        EchoLyricsGateContext(
          identityLoaded: false,
          isKids: false,
          incognito: false,
          adultContentEnabled: true,
        ),
      ]) {
        await tester.pumpWidget(_host(gate: gate));
        await tester.pump();
        expect(find.byType(LyricView), findsNothing);
      }
      await tester.pumpWidget(_host(trackExplicit: null));
      await tester.pump();
      expect(find.byType(LyricView), findsNothing);
    });

    testWidgets('gate closing mid-playback unmounts and purges',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pump();
      expect(find.byType(LyricView), findsOneWidget);

      const kidsGate = EchoLyricsGateContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        adultContentEnabled: false,
      );
      await tester.pumpWidget(_host(gate: kidsGate));
      await tester.pump();
      expect(find.byType(LyricView), findsNothing);

      // Reopening with the same resolution shows lyrics again:
      // the purge cleared the controller, it did not wedge it.
      await tester.pumpWidget(_host());
      await tester.pump();
      expect(find.byType(LyricView), findsOneWidget);
    });

    testWidgets('position listenable drives the view without '
        'remounting it', (tester) async {
      final position = ValueNotifier<Duration>(Duration.zero);
      addTearDown(position.dispose);
      await tester.pumpWidget(_host(positionListenable: position));
      await tester.pump();
      expect(find.byType(LyricView), findsOneWidget);
      position.value = const Duration(seconds: 6);
      await tester.pump();
      expect(find.byType(LyricView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  
    testWidgets('position parameter change on rebuild is safe',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pump();
      await tester.pumpWidget(
        _host(position: const Duration(seconds: 6)),
      );
      await tester.pump();
      expect(find.byType(LyricView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('active line is exposed to semantics only while '
        'the gate is open', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(position: const Duration(seconds: 6)),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('second line'), findsOneWidget);

      const kidsGate = EchoLyricsGateContext(
        identityLoaded: true,
        isKids: true,
        incognito: false,
        adultContentEnabled: false,
      );
      await tester.pumpWidget(
        _host(gate: kidsGate, position: const Duration(seconds: 6)),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('second line'), findsNothing);
      handle.dispose();
    });
  });
}
