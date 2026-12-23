import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_catalog.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';

EchoCatalogEntity _entity(EchoExplicitState state) => EchoCatalogEntity(
  extensionKey: 'repo@ext',
  kind: EchoCatalogKind.track,
  id: '1',
  title: 'Lagu',
  explicitState: state,
  payload: const {},
);

void main() {
  test('pin127 echo catalog gate tanpa Kids, identity fail-closed utuh', () {
    for (final path in [
      'lib/core/echo/echo_catalog.dart',
      'lib/core/echo/music_library_store.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source.contains('isKids'), isFalse, reason: path);
      expect(source.contains('kidsProfile'), isFalse, reason: path);
    }
    final dashboard = File(
      'lib/features/music/music_dashboard_screen.dart',
    ).readAsStringSync();
    expect(dashboard.contains('isKids: manager.isKids'), isFalse);
    final manager = File(
      'lib/core/echo/echo_manager.dart',
    ).readAsStringSync();
    expect(manager.contains('isKids: isKids ||'), isFalse);

    const open = (identityLoaded: true);
    const preIdentity = (identityLoaded: false);
    // Unknown-explicit: terbuka sesudah identity termuat tanpa
    // opt-in, tertutup fail-closed sebelum identity termuat.
    expect(_entity(EchoExplicitState.unknown).allowedUnder(open), isTrue);
    expect(
      _entity(EchoExplicitState.unknown).allowedUnder(preIdentity),
      isFalse,
    );
    // Gate umur dihapus total: explicit tampil sesudah identity termuat.
    expect(_entity(EchoExplicitState.explicit).allowedUnder(open), isTrue);
    expect(_entity(EchoExplicitState.clean).allowedUnder(preIdentity), isTrue);

    EchoTrack track({bool explicit = false, bool unknown = false}) =>
        EchoTrack(
          extensionKey: 'repo@ext',
          id: '1',
          title: 'Lagu',
          artists: const ['Artis'],
          album: 'Album',
          isExplicit: explicit,
          explicitUnknown: unknown,
          trackJson: const {},
        );
    expect(echoTrackAllowed(track(unknown: true), open), isTrue);
    expect(echoTrackAllowed(track(unknown: true), preIdentity), isFalse);
    expect(echoTrackAllowed(track(explicit: true), open), isTrue);

    // Library tersimpan pengguna: tidak ada gate umur yang menyembunyikan.
    final ref = MusicTrackRef.fromTrack(track(unknown: true));
    expect(ref.explicitUnknown, isTrue);
  });
}
