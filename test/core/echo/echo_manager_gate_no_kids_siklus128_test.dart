import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';

void main() {
  test('pin128 echo manager gate tanpa Kids, identity fail-closed utuh', () {
    final managerSource = File(
      'lib/core/echo/echo_manager.dart',
    ).readAsStringSync();
    expect(managerSource.contains('isKids'), isFalse);
    expect(managerSource.contains('kidsProfile'), isFalse);
    final player = File('lib/core/echo/echo_player.dart').readAsStringSync();
    expect(player.contains('_manager.isKids'), isFalse);
    final dashboard = File(
      'lib/features/music/music_dashboard_screen.dart',
    ).readAsStringSync();
    expect(dashboard.contains('manager.isKids'), isFalse);
    expect(dashboard.contains('kids: manager'), isFalse);
    final catalogScreen = File(
      'lib/features/sources/echo_catalog_screen.dart',
    ).readAsStringSync();
    expect(catalogScreen.contains('manager.isKids'), isFalse);
    // Injector: wiring echoManager saja, bukan hayase/library.
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final echoStart = injector.indexOf('final echoManager = EchoManager(');
    final echoEnd = injector.indexOf('await echoManager.init();');
    expect(echoStart, greaterThanOrEqualTo(0));
    expect(echoEnd, greaterThan(echoStart));
    final echoWiring = injector.substring(echoStart, echoEnd);
    expect(echoWiring.contains('isKids: ()'), isFalse);
    // Gate umur dihapus total: wiring Echo tanpa leg 18+.
    expect(echoWiring.contains('nsfwAllowed'), isFalse);

    // Snapshot tanpa leg Kids: pra-identity tertutup, identity
    // termuat membuka untuk viewer/bucket yang sama.
    const preIdentity = EchoContextSnapshot(
      viewerIdentity: 'owner:p1',
      sourceProfileId: 'p1',
      identityLoaded: false,
      isGuest: false,
      incognito: false,
    );
    const loaded = EchoContextSnapshot(
      viewerIdentity: 'owner:p1',
      sourceProfileId: 'p1',
      identityLoaded: true,
      isGuest: false,
      incognito: false,
    );
    expect(preIdentity.opensTo(loaded), isTrue);
    expect(loaded.opensTo(preIdentity), isFalse);
    expect(loaded.sameAs(loaded), isTrue);

    // Catalog gate: identity saja, tanpa leg umur.
    var identity = true;
    final manager = EchoManager(
      dio: Dio(),
      identityLoaded: () => identity,
      androidSupported: true,
    );
    addTearDown(manager.dispose);
    expect(manager.catalogGate.identityLoaded, isTrue);
    identity = false;
    expect(manager.catalogGate.identityLoaded, isFalse);
  });
}
