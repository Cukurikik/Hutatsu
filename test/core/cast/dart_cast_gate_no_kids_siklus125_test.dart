import 'dart:io';

import 'package:dart_cast/dart_cast.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/dart_cast_adapter.dart';

const _open = DartCastGateContext(
  identityLoaded: true,
  isIncognito: false,
  adultToggle18: true,
);

class _FakeEngine implements DartCastEngine {
  int discoverCalls = 0;
  @override
  Stream<List<dc.CastDevice>> discover(
    Set<dc.CastProtocol> protocols,
    Duration timeout,
  ) {
    discoverCalls++;
    return Stream.value([
      dc.CastDevice(
        id: 'tv-1',
        name: 'Living Room TV',
        protocol: dc.CastProtocol.dlna,
        address: InternetAddress('192.168.1.50'),
        port: 8009,
      ),
    ]);
  }

  @override
  void stopDiscovery() {}
  @override
  Future<dc.CastSession> connect(dc.CastDevice target) =>
      throw UnimplementedError();
  @override
  Future<void> dispose() async {}
}

void main() {
  test('pin125 cast gate tanpa Kids seam, fail-closed lain utuh', () async {
    for (final path in [
      'lib/core/cast/dart_cast_adapter.dart',
      'lib/core/cast/dart_cast_plugin_planner.dart',
      'lib/features/player/player_dart_cast_panel.dart',
      'lib/features/player/player_screen_cast_pip.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source.contains('isKids'), isFalse, reason: path);
      expect(source.contains('kidsProfile'), isFalse, reason: path);
    }
    final engine = _FakeEngine();
    final adapter = DartCastAdapter(engine: engine);
    final ok = await adapter.discover(_open);
    expect(ok.status, DartCastDiscoveryStatus.found);
    expect(engine.discoverCalls, 1);
    final cases = <(DartCastGateContext, bool, DartCastBlock)>[
      (
        const DartCastGateContext(
          identityLoaded: false,
          isIncognito: false,
          adultToggle18: true,
        ),
        false,
        DartCastBlock.identityNotLoaded,
      ),
      (
        const DartCastGateContext(
          identityLoaded: true,
          isIncognito: true,
          adultToggle18: true,
        ),
        false,
        DartCastBlock.incognito,
      ),
      (
        const DartCastGateContext(
          identityLoaded: true,
          isIncognito: false,
          adultToggle18: false,
        ),
        true,
        DartCastBlock.nsfwNeedsAdultToggle,
      ),
    ];
    for (final (context, nsfw, block) in cases) {
      final result = await adapter.discover(context, mediaIsNsfw: nsfw);
      expect(result.status, DartCastDiscoveryStatus.blocked);
      expect(result.block, block);
    }
    expect(engine.discoverCalls, 1);
  });
}
