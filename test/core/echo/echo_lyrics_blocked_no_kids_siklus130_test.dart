import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

void main() {
  test('pin130 lyricsBlocked tanpa Kids, incognito/opt-in utuh', () async {
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final start = injector.indexOf('lyricsBlocked: () =>');
    expect(start, greaterThanOrEqualTo(0));
    final end = injector.indexOf(');', start);
    expect(end, greaterThan(start));
    final wiring = injector.substring(start, end);
    expect(wiring.contains('isKids'), isFalse);
    expect(wiring.contains('kidsProfile'), isFalse);
    expect(wiring.contains('IncognitoMode.on'), isTrue);

    const track = EchoTrack(
      extensionKey: 'repo@music',
      id: 't1',
      title: 'Song',
      trackJson: {},
    );
    // Incognito leg utuh: blocked callback menutup lyricsFor.
    final blocked = EchoManager(
      dio: Dio(),
      lyricsBlocked: () => true,
      androidSupported: true,
    );
    expect(blocked.lyricsBlocked, isTrue);
    expect(await blocked.lyricsFor(track), isNull);
    // Tanpa blocked, gate terbuka.
    final open = EchoManager(
      dio: Dio(),
      lyricsBlocked: () => false,
      androidSupported: true,
    );
    expect(open.lyricsBlocked, isFalse);
    // Gate umur dihapus total: tidak ada leg explicit/opt-in
    // pada wiring lyricsBlocked (incognito saja).
  });
}
