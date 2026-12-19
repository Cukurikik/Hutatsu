import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/connectivity_gate.dart';

// Audit-skills B2: the connectivity gate blocks a new non-critical
// fetch ONLY on a positive no-transport report. Transport presence is
// never dressed up as internet proof, and every probe failure fails
// open so a broken plugin cannot lock the catalogue.
void main() {
  group('verdictForTransports', () {
    test('none and empty are noTransport', () {
      expect(
        verdictForTransports([ConnectivityResult.none]),
        ConnectivityVerdict.noTransport,
      );
      expect(verdictForTransports([]), ConnectivityVerdict.noTransport);
    });

    test('bluetooth counts as transport (tethering fails open)', () {
      expect(
        verdictForTransports([ConnectivityResult.bluetooth]),
        ConnectivityVerdict.transportPresent,
      );
      expect(
        verdictForTransports([
          ConnectivityResult.bluetooth,
          ConnectivityResult.none,
        ]),
        ConnectivityVerdict.transportPresent,
      );
    });

    test('any real transport is transportPresent', () {
      for (final result in [
        ConnectivityResult.wifi,
        ConnectivityResult.mobile,
        ConnectivityResult.ethernet,
        ConnectivityResult.vpn,
        ConnectivityResult.satellite,
        ConnectivityResult.other,
      ]) {
        expect(
          verdictForTransports([ConnectivityResult.none, result]),
          ConnectivityVerdict.transportPresent,
          reason: '$result',
        );
      }
    });
  });

  group('ConnectivityGate', () {
    test('noTransport blocks starting a fetch', () async {
      final gate = ConnectivityGate(
        probe: () async => ConnectivityVerdict.noTransport,
      );
      expect(await gate.shouldStartNetworkFetch(), isFalse);
    });

    test('transportPresent allows starting a fetch', () async {
      final gate = ConnectivityGate(
        probe: () async => ConnectivityVerdict.transportPresent,
      );
      expect(await gate.shouldStartNetworkFetch(), isTrue);
    });

    test('a throwing probe fails open as unknown', () async {
      final gate = ConnectivityGate(
        probe: () async => throw StateError('plugin gone'),
      );
      expect(await gate.verdict(), ConnectivityVerdict.unknown);
      expect(await gate.shouldStartNetworkFetch(), isTrue);
    });

    test('a hanging probe times out fail-open', () async {
      final gate = ConnectivityGate(
        probe: () => Completer<ConnectivityVerdict>().future,
        probeTimeout: const Duration(milliseconds: 20),
      );
      expect(await gate.verdict(), ConnectivityVerdict.unknown);
      expect(await gate.shouldStartNetworkFetch(), isTrue);
    });
  });
}
