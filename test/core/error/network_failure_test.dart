import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/error/network_failure.dart';

void main() {
  ay71BlockKindTests();
  final req = RequestOptions(path: '/x');

  tearDown(() => hasRouteOut = _realRouteOut);

  group('isOfflineError', () {
    test('socket failures count as offline', () {
      expect(isOfflineError(const SocketException('no route')), isTrue);
      expect(
        isOfflineError(
          DioException(requestOptions: req, type: DioExceptionType.connectionError),
        ),
        isTrue,
      );
    });

    test('a source saying no is not offline', () {
      // The whole point of the split: a 403 or a bad response is the source
      // failing, and telling someone to check their wifi over it is wrong.
      expect(
        isOfflineError(
          DioException(requestOptions: req, type: DioExceptionType.badResponse),
        ),
        isFalse,
      );
      expect(isOfflineError(Exception('no episodes found')), isFalse);
    });
  });

  group('isOfflineErrorConfirmed', () {
    test('a dead source domain is not reported as offline', () async {
      // DNS failing for one host while the rest of the internet resolves means
      // the extension died, not the connection. This is the case that used to
      // tell someone on good wifi that they were offline.
      hasRouteOut = () async => true;
      expect(
        await isOfflineErrorConfirmed(
          const SocketException('Failed host lookup: dead-source.example'),
        ),
        isFalse,
      );
    });

    test('a real outage still reports offline', () async {
      hasRouteOut = () async => false;
      expect(
        await isOfflineErrorConfirmed(const SocketException('no route')),
        isTrue,
      );
    });

    test('non-network errors never trigger a lookup', () async {
      hasRouteOut = () async => fail('should not probe for a source error');
      expect(await isOfflineErrorConfirmed(Exception('parse failed')), isFalse);
    });
  });
}

final _realRouteOut = hasRouteOut;

void ay71BlockKindTests() {
  group('classifyNetworkBlock (AY71)', () {
    test('host lookup fails but route out works = DNS block class', () {
      final c = classifyNetworkBlock(
        const SocketException('Failed host lookup: source.example'),
        routeOut: true,
      );
      expect(c.kind, NetworkBlockKind.dnsBlocked);
      expect(c.guidance, NetworkBlockGuidance.tryPrivateDnsOrVpn);
    });
    test('host lookup fails and nothing resolves = offline', () {
      final c = classifyNetworkBlock(
        const SocketException('Failed host lookup: source.example'),
        routeOut: false,
      );
      expect(c.kind, NetworkBlockKind.offline);
      expect(c.guidance, NetworkBlockGuidance.checkConnection);
    });
    test('reset/timeout with route out = possible ISP block', () {
      final c = classifyNetworkBlock(
        const SocketException('Connection reset by peer'),
        routeOut: true,
      );
      expect(c.kind, NetworkBlockKind.ispBlocked);
      expect(c.guidance, NetworkBlockGuidance.tryVpnOrProxy);
    });
    test('source saying no is not a block', () {
      final c = classifyNetworkBlock(Exception('HTTP 403'), routeOut: true);
      expect(c.kind, NetworkBlockKind.none);
      expect(c.guidance, NetworkBlockGuidance.none);
    });
  });
}
