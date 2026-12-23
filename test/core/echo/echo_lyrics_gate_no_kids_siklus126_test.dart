import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_declarative_lyrics.dart';
import 'package:hutatsu/core/echo/echo_lyrics.dart' hide resolveEchoLyrics;

const _open = EchoLyricsGateContext(
  identityLoaded: true,
  incognito: false,
);

void main() {
  test('pin126 echo lyrics gate tanpa Kids seam, fail-closed lain utuh', () {
    for (final path in [
      'lib/core/echo/echo_declarative_lyrics.dart',
      'lib/core/echo/echo_lrclib_source.dart',
      'lib/core/echo/echo_lyric_view.dart',
      'lib/core/echo/echo_lyrics.dart',
      'lib/features/sources/echo_player_screen.dart',
      'lib/features/sources/echo_lyrics_sheet.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source.contains('isKids'), isFalse, reason: path);
      expect(source.contains('kidsProfile'), isFalse, reason: path);
    }
    const lrc = '[00:01.00] first line\n[00:05.50] second line\n';
    final ok = resolveEchoLyrics(
      gate: _open,
      trackExplicit: false,
      pluginEntries: const [],
      builtin: EchoLyricsCandidate.builtin(lrc: lrc),
    );
    expect(ok.candidate, isNotNull);
    expect(ok.blockReason, isNull);
    for (final gate in const [
      EchoLyricsGateContext(
        identityLoaded: false,
        incognito: false,
      ),
      EchoLyricsGateContext(
        identityLoaded: true,
        incognito: true,
      ),
    ]) {
      final blocked = resolveEchoLyrics(
        gate: gate,
        trackExplicit: false,
        pluginEntries: const [],
        builtin: EchoLyricsCandidate.builtin(lrc: lrc),
      );
      expect(blocked.candidate, isNull);
      expect(blocked.blockReason, isNotNull);
    }
    final explicit = resolveEchoLyrics(
      gate: _open,
      trackExplicit: true,
      pluginEntries: const [],
      builtin: EchoLyricsCandidate.builtin(lrc: lrc),
    );
    // Gate umur dihapus total owner: explicit tampil seperti biasa.
    expect(explicit.candidate, isNotNull);
    expect(explicit.blockReason, isNull);
    // Unknown-explicit display: identity termuat boleh, belum termuat tutup.
    expect(
      echoLyricsDisplayAllowed(identityLoaded: true),
      isTrue,
    );
    expect(
      echoLyricsDisplayAllowed(identityLoaded: false),
      isFalse,
    );
    expect(
      echoLyricsDisplayAllowed(identityLoaded: true),
      isTrue,
    );
  });
}
