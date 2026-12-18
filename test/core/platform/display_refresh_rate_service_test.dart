import 'dart:async';

import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/display_refresh_rate_service.dart';

DisplayMode mode(int id, int width, int height, double hz) =>
    DisplayMode(id: id, width: width, height: height, refreshRate: hz);

final class FakeAdapter implements DisplayRefreshRateAdapter {
  FakeAdapter({
    required this.active,
    required this.supported,
    DisplayMode? preferred,
  }) : preferred = preferred ?? DisplayMode.auto;

  DisplayMode active;
  List<DisplayMode> supported;
  DisplayMode preferred;
  final List<DisplayMode> requests = [];
  int supportedCalls = 0;
  int activeCalls = 0;
  int preferredCalls = 0;
  Object? failure;
  Completer<void>? gate;

  Future<void> _maybeFail() async {
    final pending = gate;
    if (pending != null) await pending.future;
    final error = failure;
    if (error != null) throw error;
  }

  @override
  Future<DisplayMode> activeMode() async {
    activeCalls++;
    await _maybeFail();
    return active;
  }

  @override
  Future<List<DisplayMode>> supportedModes() async {
    supportedCalls++;
    await _maybeFail();
    return supported;
  }

  @override
  Future<DisplayMode> preferredMode() async {
    preferredCalls++;
    await _maybeFail();
    return preferred;
  }

  @override
  Future<void> setPreferredMode(DisplayMode mode) async {
    await _maybeFail();
    requests.add(mode);
    preferred = mode;
  }
}

void main() {
  group('DisplayRefreshRateService', () {
    test('requests fastest mode only at the active resolution', () async {
      final adapter = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [
          DisplayMode.auto,
          mode(1, 1080, 2400, 60),
          mode(2, 1080, 2400, 90),
          mode(3, 1080, 2400, 120),
          mode(4, 1440, 3200, 165),
        ],
      );
      final service = DisplayRefreshRateService(
        supported: () => true,
        adapter: adapter,
      );

      final result = await service.sync();

      expect(result.status, DisplayRefreshRateStatus.requested);
      expect(result.requested?.id, 3);
      expect(adapter.requests.map((m) => m.id), [3]);
    });

    test('unsupported platform never touches the plugin', () async {
      final adapter = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [mode(2, 1080, 2400, 120)],
      );
      final service = DisplayRefreshRateService(
        supported: () => false,
        adapter: adapter,
      );

      final result = await service.sync();

      expect(result.status, DisplayRefreshRateStatus.unsupported);
      expect(adapter.activeCalls, 0);
      expect(adapter.supportedCalls, 0);
      expect(adapter.requests, isEmpty);
    });

    test('already fastest same-resolution mode requests nothing', () async {
      final adapter = FakeAdapter(
        active: mode(3, 1080, 2400, 120),
        supported: [
          mode(1, 1080, 2400, 60),
          mode(3, 1080, 2400, 120),
          mode(4, 1440, 3200, 165),
        ],
      );
      final service = DisplayRefreshRateService(
        supported: () => true,
        adapter: adapter,
      );

      final result = await service.sync();

      expect(result.status, DisplayRefreshRateStatus.alreadyOptimal);
      expect(adapter.requests, isEmpty);
      expect(adapter.preferredCalls, 0);
    });

    test('existing preferred fastest mode is not requested again', () async {
      final fastest = mode(2, 1080, 2400, 120);
      final adapter = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [mode(1, 1080, 2400, 60), fastest],
        preferred: fastest,
      );
      final service = DisplayRefreshRateService(
        supported: () => true,
        adapter: adapter,
      );

      final first = await service.sync();
      final second = await service.sync();

      expect(first.status, DisplayRefreshRateStatus.alreadyPreferred);
      expect(second.status, DisplayRefreshRateStatus.alreadyPreferred);
      expect(adapter.requests, isEmpty);
      expect(adapter.preferredCalls, 2);
    });

    test('same-id corrupt preferred mode does not suppress request', () async {
      final adapter = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [mode(2, 1080, 2400, 120)],
        preferred: mode(2, 1440, 3200, 60),
      );
      final service = DisplayRefreshRateService(
        supported: () => true,
        adapter: adapter,
      );

      final result = await service.sync();

      expect(result.status, DisplayRefreshRateStatus.requested);
      expect(adapter.requests.map((m) => m.id), [2]);
    });

    test('malformed and conflicting modes fail closed', () async {
      final conflicting = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [
          mode(2, 1080, 2400, 120),
          mode(2, 1440, 3200, 120),
        ],
      );
      final oversized = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [
          for (var i = 0; i <= DisplayRefreshRateService.maxSupportedModes; i++)
            mode(i + 2, 1080, 2400, 120),
        ],
      );

      for (final adapter in [conflicting, oversized]) {
        final service = DisplayRefreshRateService(
          supported: () => true,
          adapter: adapter,
        );
        final result = await service.sync();
        expect(result.status, DisplayRefreshRateStatus.failed);
        expect(adapter.requests, isEmpty);
      }
    });

    test('invalid modes are ignored and ties choose smallest id', () {
      final chosen = DisplayRefreshRateService.fastestSameResolutionMode(
        active: mode(1, 1080, 2400, 60),
        supported: [
          mode(0, 1080, 2400, 240),
          mode(9, 1080, 2400, double.nan),
          mode(8, 1080, 2400, 1001),
          mode(7, 1080, 2400, 120),
          mode(5, 1080, 2400, 120),
        ],
      );

      expect(chosen?.id, 5);
    });

    test('plugin failure is swallowed and next sync retries', () async {
      final adapter = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [mode(2, 1080, 2400, 120)],
      )..failure = StateError('no activity');
      final service = DisplayRefreshRateService(
        supported: () => true,
        adapter: adapter,
      );

      expect(
        (await service.sync()).status,
        DisplayRefreshRateStatus.failed,
      );
      adapter.failure = null;
      expect(
        (await service.sync()).status,
        DisplayRefreshRateStatus.requested,
      );
      expect(adapter.requests.map((m) => m.id), [2]);
    });

    test('concurrent syncs share one plugin round-trip', () async {
      final gate = Completer<void>();
      final adapter = FakeAdapter(
        active: mode(1, 1080, 2400, 60),
        supported: [mode(2, 1080, 2400, 120)],
      )..gate = gate;
      final service = DisplayRefreshRateService(
        supported: () => true,
        adapter: adapter,
      );

      final first = service.sync();
      final second = service.sync();
      gate.complete();
      final results = await Future.wait([first, second]);

      expect(
        results.map((r) => r.status),
        everyElement(DisplayRefreshRateStatus.requested),
      );
      expect(adapter.activeCalls, 1);
      expect(adapter.requests, hasLength(1));
    });
  });
}
