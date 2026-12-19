// Audit Skills B7: Echo lyrics — plain fallback, .lrc
// import sanitising/caps, sidecar cache, per-word karaoke
// (stamped + estimated) and bilingual dual lines. All
// fixtures are invented; no network, no real lyrics.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_lyrics.dart';
import 'package:hutatsu/core/echo/echo_lyrics_cache.dart';

void main() {
  group('parse synced', () {
    test('stamps, metadata, sorting, chorus repeat', () {
      final lyrics = parseEchoLyrics(
        '[ti:Fixture Song]\n[ar:Fixture Artist]\n'
        '[00:10.00]second line\n'
        '[00:05.50]first line\n'
        '[00:20.00][00:30.00]chorus again\n',
      )!;
      expect(lyrics.isSynced, isTrue);
      expect(lyrics.title, 'Fixture Song');
      expect(lyrics.artist, 'Fixture Artist');
      expect(
        lyrics.lines.map((l) => l.text),
        ['first line', 'second line', 'chorus again', 'chorus again'],
      );
      expect(lyrics.lines.first.start, const Duration(milliseconds: 5500));
      expect(lyrics.lineIndexAt(const Duration(seconds: 4)), -1);
      expect(lyrics.lineIndexAt(const Duration(seconds: 5, milliseconds: 500)), 0);
      expect(lyrics.lineIndexAt(const Duration(seconds: 25)), 2);
    });

    test('offset positive makes lyrics appear sooner, clamped', () {
      final lyrics = parseEchoLyrics(
        '[offset:+500]\n[00:10.00]line\n',
      )!;
      expect(lyrics.lines.single.start, const Duration(milliseconds: 9500));
      final clamped = parseEchoLyrics(
        '[offset:999999]\n[00:10.00]line\n',
      )!;
      expect(clamped.lines.single.start, Duration.zero);
    });

    test('bilingual dual line at same stamp, third dropped', () {
      final lyrics = parseEchoLyrics(
        '[00:05.00]original words here\n'
        '[00:05.00]translated words here\n'
        '[00:05.00]third text dropped\n'
        '[00:05.00]original words here\n'
        '[00:09.00]next line\n',
      )!;
      expect(lyrics.lines, hasLength(2));
      expect(lyrics.lines.first.text, 'original words here');
      expect(lyrics.lines.first.secondary, 'translated words here');
    });

    test('invalid stamps are not lines', () {
      final lyrics = parseEchoLyrics(
        '[00:99.00]bad seconds\n[999:00.00]too far\n'
        '[00:03.00]good line\n',
      )!;
      expect(lyrics.lines.map((l) => l.text), ['good line']);
    });
  });

  group('plain fallback', () {
    test('no stamps means plain, no invented timing', () {
      final lyrics = parseEchoLyrics(
        '[ti:Plain Song]\nfirst plain\nsecond plain\n',
      )!;
      expect(lyrics.kind, EchoLyricsKind.plain);
      expect(lyrics.lines.map((l) => l.text), ['first plain', 'second plain']);
      expect(lyrics.lines.first.start, isNull);
      expect(lyrics.lineIndexAt(const Duration(minutes: 1)), -1);
    });

    test('synced beats plain in resolve, plain beats nothing', () {
      final plain = parseEchoLyrics('just words')!;
      final synced = parseEchoLyrics('[00:01.00]timed words')!;
      expect(resolveEchoLyrics(primary: plain, fallback: synced), synced);
      expect(resolveEchoLyrics(primary: synced, fallback: plain), synced);
      expect(resolveEchoLyrics(primary: plain), plain);
      expect(resolveEchoLyrics(), isNull);
    });
  });

  group('sanitise and caps', () {
    test('bidi, zero-width and control characters stripped', () {
      final lyrics = parseEchoLyrics(
        '[00:01.00]safe\u202Eevil\u200B text\u0007here\n',
      )!;
      expect(lyrics.lines.single.text, 'safeevil text here');
    });

    test('binary, empty and oversize rejected', () {
      expect(parseEchoLyrics(''), isNull);
      expect(parseEchoLyrics('\u0000\u0001\u0002\u0003binary'), isNull);
      expect(parseEchoLyricsBytes(List.filled(echoLyricsMaxBytes + 1, 65)), isNull);
      expect(parseEchoLyricsBytes([0xFF, 0xFE, 0x41]), isNull);
    });

    test('BOM and CRLF tolerated', () {
      final bytes = utf8.encode('\uFEFF[00:01.00]line one\r\n[00:02.00]line two\r\n');
      final lyrics = parseEchoLyricsBytes(bytes)!;
      expect(lyrics.lines, hasLength(2));
    });

    test('line cap truncates with flag, line length capped', () {
      final many = StringBuffer();
      for (var i = 0; i < echoLyricsMaxLines + 50; i++) {
        many.writeln('plain line $i');
      }
      final lyrics = parseEchoLyrics(many.toString())!;
      expect(lyrics.lines, hasLength(echoLyricsMaxLines));
      expect(lyrics.truncated, isTrue);
      final long = parseEchoLyrics('x' * (echoLyricsMaxLineChars + 100))!;
      expect(long.lines.single.text.length, echoLyricsMaxLineChars);
    });
  });

  group('karaoke per word', () {
    test('enhanced word stamps are real timing', () {
      final lyrics = parseEchoLyrics(
        '[00:05.00]<00:05.00>one <00:05.50>two <00:06.00>three\n'
        '[00:08.00]next\n',
      )!;
      expect(lyrics.lines.first.text, 'one two three');
      final at = lyrics.wordProgressAt(
        0,
        const Duration(milliseconds: 5600),
      );
      expect(at.wordIndex, 1);
      expect(at.estimated, isFalse);
      expect(at.fraction, closeTo(0.2, 0.01));
    });

    test('unstamped words estimated by length, labelled', () {
      final lyrics = parseEchoLyrics(
        '[00:00.00]a longerword here\n[00:10.00]next\n',
      )!;
      final early = lyrics.wordProgressAt(0, const Duration(seconds: 1));
      expect(early.wordIndex, 0);
      expect(early.estimated, isTrue);
      final late = lyrics.wordProgressAt(0, const Duration(seconds: 9));
      expect(late.wordIndex, 2);
      final before = lyrics.wordProgressAt(0, const Duration(seconds: -1));
      expect(before.wordIndex, -1);
    });

    test('non-monotonic word stamps fall back to estimate', () {
      final lyrics = parseEchoLyrics(
        '[00:05.00]<00:06.00>one <00:05.50>two\n[00:09.00]next\n',
      )!;
      final at = lyrics.wordProgressAt(0, const Duration(seconds: 6));
      expect(at.estimated, isTrue);
    });
  });

  group('gates fail closed', () {
    test('display gate mirrors track gate', () {
      bool allowed({
        bool isKids = false,
        bool identityLoaded = true,
        bool nsfwAllowed = false,
        bool explicit = false,
        bool unknown = false,
        bool adultSignal = false,
      }) => echoLyricsDisplayAllowed(
        isKids: isKids,
        identityLoaded: identityLoaded,
        nsfwAllowed: nsfwAllowed,
        trackExplicit: explicit,
        explicitUnknown: unknown,
        hasAdultSignal: adultSignal,
      );
      expect(allowed(), isTrue);
      expect(allowed(explicit: true), isFalse);
      expect(allowed(explicit: true, nsfwAllowed: true), isTrue);
      expect(allowed(adultSignal: true), isFalse);
      expect(allowed(unknown: true, isKids: true), isFalse);
      expect(allowed(unknown: true, identityLoaded: false), isFalse);
      expect(allowed(unknown: true), isTrue);
    });

    test('cache gate: incognito, guest, unloaded all closed', () {
      expect(
        echoLyricsCacheAllowed(
          incognito: false,
          identityLoaded: true,
          isGuest: false,
        ),
        isTrue,
      );
      expect(
        echoLyricsCacheAllowed(
          incognito: true,
          identityLoaded: true,
          isGuest: false,
        ),
        isFalse,
      );
      expect(
        echoLyricsCacheAllowed(
          incognito: false,
          identityLoaded: false,
          isGuest: false,
        ),
        isFalse,
      );
      expect(
        echoLyricsCacheAllowed(
          incognito: false,
          identityLoaded: true,
          isGuest: true,
        ),
        isFalse,
      );
    });
  });

  group('sidecar cache', () {
    late Directory dir;
    late EchoLyricsSidecarCache cache;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('echo_lyrics_test');
      cache = EchoLyricsSidecarCache(directoryProvider: () async => dir);
    });
    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('round-trip synced bilingual stamped words', () async {
      final lyrics = parseEchoLyrics(
        '[ti:Fixture]\n'
        '[00:05.00]<00:05.00>one <00:05.50>two\n'
        '[00:05.00]translation line\n'
        '[00:09.00]plain timed line\n',
      )!;
      final key = EchoLyricsSidecarCache.keyFor(
        profileId: 'profile-a',
        extensionKey: 'repo@ext',
        trackId: 'track-1',
      );
      expect(await cache.write(key, lyrics), isTrue);
      final back = (await cache.read(key))!;
      expect(back.title, 'Fixture');
      expect(back.lines, hasLength(2));
      expect(back.lines.first.secondary, 'translation line');
      expect(back.lines.first.words.map((w) => w.text), ['one', 'two']);
      expect(
        back.lines.first.words.last.start,
        const Duration(milliseconds: 5500),
      );
      // Filename is a hash: no profile/track text on disk name.
      final names = await dir.list().map((e) => e.path).toList();
      expect(names.single, contains(key));
      expect(names.single, isNot(contains('track-1')));
    });

    test('profile-scoped: other profile key misses', () async {
      final lyrics = parseEchoLyrics('[00:01.00]words')!;
      final a = EchoLyricsSidecarCache.keyFor(
        profileId: 'profile-a',
        extensionKey: 'repo@ext',
        trackId: 't',
      );
      final b = EchoLyricsSidecarCache.keyFor(
        profileId: 'profile-b',
        extensionKey: 'repo@ext',
        trackId: 't',
      );
      expect(a, isNot(b));
      await cache.write(a, lyrics);
      expect(await cache.read(b), isNull);
    });

    test('crafted key cannot traverse, corrupt entry self-heals', () async {
      expect(await cache.read('../../etc/passwd'), isNull);
      expect(
        await cache.write('../escape', parseEchoLyrics('words')!),
        isFalse,
      );
      final key = EchoLyricsSidecarCache.keyFor(
        profileId: 'p',
        extensionKey: 'e',
        trackId: 't',
      );
      await File('${dir.path}/$key.lrc').writeAsBytes([0, 1, 2, 3]);
      expect(await cache.read(key), isNull);
      expect(await File('${dir.path}/$key.lrc').exists(), isFalse);
    });

    test('prune evicts oldest beyond entry cap', () async {
      final small = EchoLyricsSidecarCache(
        directoryProvider: () async => dir,
        maxEntries: 2,
      );
      for (var i = 0; i < 4; i++) {
        final key = EchoLyricsSidecarCache.keyFor(
          profileId: 'p',
          extensionKey: 'e',
          trackId: 't$i',
        );
        await small.write(key, parseEchoLyrics('[00:01.00]words $i')!);
        // Distinct mtimes for deterministic eviction order.
        await File(
          '${dir.path}/$key.lrc',
        ).setLastModified(DateTime(2026, 1, 1, 0, i));
      }
      final remaining = await dir
          .list()
          .where((e) => e.path.endsWith('.lrc'))
          .length;
      expect(remaining, 2);
    });
  });
}
