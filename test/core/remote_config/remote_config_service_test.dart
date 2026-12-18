import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/remote_config/remote_config_service.dart';

class _FakeBackend implements RemoteConfigBackend {
  int setDefaultsCalls = 0;
  int setIntervalCalls = 0;
  int fetchCalls = 0;
  int getBoolCalls = 0;
  int getIntCalls = 0;
  Map<String, Object>? defaults;
  Duration? interval;
  bool maintenance = true;
  int minVersion = 23700;
  Object? fetchError;
  Completer<bool>? fetchGate;

  int get totalCalls =>
      setDefaultsCalls +
      setIntervalCalls +
      fetchCalls +
      getBoolCalls +
      getIntCalls;

  @override
  Future<void> setDefaults(Map<String, Object> defaults) async {
    setDefaultsCalls++;
    this.defaults = defaults;
  }

  @override
  Future<void> setMinimumFetchInterval(Duration interval) async {
    setIntervalCalls++;
    this.interval = interval;
  }

  @override
  Future<bool> fetchAndActivate() async {
    fetchCalls++;
    final gate = fetchGate;
    if (gate != null) return gate.future;
    final error = fetchError;
    if (error != null) throw error;
    return true;
  }

  @override
  bool getBool(String key) {
    getBoolCalls++;
    expect(key, RemoteConfigParameter.maintenanceMode.key);
    return maintenance;
  }

  @override
  int getInt(String key) {
    getIntCalls++;
    expect(key, RemoteConfigParameter.minSupportedVersionCode.key);
    return minVersion;
  }
}

RemoteConfigGate _gate({
  bool supported = true,
  bool firebaseReady = true,
  bool identityLoaded = true,
  bool signedInHealthy = true,
  bool isKids = false,
  bool incognito = false,
  bool optedOut = false,
}) => RemoteConfigGate(
  supported: supported,
  firebaseReady: firebaseReady,
  identityLoaded: identityLoaded,
  signedInHealthy: signedInHealthy,
  isKids: isKids,
  incognito: incognito,
  optedOut: optedOut,
);

void main() {
  group('RemoteConfigGate', () {
    test('opens only for loaded signed-in healthy non-Kids', () {
      expect(_gate().open, isTrue);
      expect(_gate(supported: false).open, isFalse);
      expect(_gate(firebaseReady: false).open, isFalse);
      expect(_gate(identityLoaded: false).open, isFalse);
      // Guest / unknown / needs-reconnect all arrive here.
      expect(_gate(signedInHealthy: false).open, isFalse);
      expect(_gate(isKids: true).open, isFalse);
      expect(_gate(incognito: true).open, isFalse);
      expect(_gate(optedOut: true).open, isFalse);
    });

    test('only a loaded adult signed-in profile can undo opt-out', () {
      expect(_gate(optedOut: true).canUndoOptOut, isTrue);
      expect(_gate(optedOut: true, isKids: true).canUndoOptOut, isFalse);
      expect(
        _gate(optedOut: true, signedInHealthy: false).canUndoOptOut,
        isFalse,
      );
      expect(
        _gate(optedOut: true, identityLoaded: false).canUndoOptOut,
        isFalse,
      );
      expect(_gate(optedOut: true, incognito: true).canUndoOptOut, isTrue);
    });
  });

  group('RemoteConfigService gate-closed states never touch the SDK', () {
    final closedStates = <String, RemoteConfigGate>{
      'guest/unknown/needs-reconnect': _gate(signedInHealthy: false),
      'identity not loaded': _gate(identityLoaded: false),
      'Kids': _gate(isKids: true),
      'incognito': _gate(incognito: true),
      'opted out': _gate(optedOut: true),
      'firebase not ready': _gate(firebaseReady: false),
    };
    for (final entry in closedStates.entries) {
      test(entry.key, () async {
        final backend = _FakeBackend();
        final service = RemoteConfigService(
          gate: () => entry.value,
          backend: backend,
        );
        await service.sync();
        expect(service.status.value, RemoteConfigStatus.closed);
        expect(backend.totalCalls, 0);
        // Getters answer local defaults without reading the SDK.
        expect(service.maintenanceMode, isFalse);
        expect(service.minSupportedVersionCode, 0);
        expect(backend.totalCalls, 0);
      });
    }

    test('unsupported platform is honest and untouched', () async {
      final backend = _FakeBackend();
      final service = RemoteConfigService(
        gate: () => _gate(supported: false),
        backend: backend,
      );
      await service.sync();
      expect(service.status.value, RemoteConfigStatus.unsupported);
      expect(backend.totalCalls, 0);
      expect(service.maintenanceMode, isFalse);
      expect(service.minSupportedVersionCode, 0);
      expect(backend.totalCalls, 0);
    });
  });

  group('RemoteConfigService gate-open fetch', () {
    test('sets local defaults, throttles, fetches, serves values', () async {
      final backend = _FakeBackend();
      final service = RemoteConfigService(
        gate: () => _gate(),
        backend: backend,
      );
      await service.sync();
      expect(service.status.value, RemoteConfigStatus.active);
      expect(backend.setDefaultsCalls, 1);
      expect(backend.defaults, remoteConfigLocalDefaults);
      expect(backend.interval, RemoteConfigService.fetchInterval);
      expect(backend.fetchCalls, 1);
      expect(service.maintenanceMode, isTrue);
      expect(service.minSupportedVersionCode, 23700);

      // A second sync while fresh is a no-op round-trip-wise.
      await service.sync();
      expect(backend.fetchCalls, 1);
      expect(backend.setDefaultsCalls, 1);
    });

    test('refetches only once the success is stale', () async {
      final backend = _FakeBackend();
      var now = DateTime(2026, 12, 18, 9);
      final service = RemoteConfigService(
        gate: () => _gate(),
        backend: backend,
        now: () => now,
      );
      await service.sync();
      now = now.add(const Duration(hours: 11, minutes: 59));
      await service.sync();
      expect(backend.fetchCalls, 1);
      now = now.add(const Duration(minutes: 2));
      await service.sync();
      expect(backend.fetchCalls, 2);
      expect(service.status.value, RemoteConfigStatus.active);
    });

    test('fetch failure fails to local defaults, retries after 1h', () async {
      final backend = _FakeBackend()..fetchError = StateError('offline');
      var now = DateTime(2026, 12, 18, 9);
      final service = RemoteConfigService(
        gate: () => _gate(),
        backend: backend,
        now: () => now,
      );
      await service.sync();
      expect(service.status.value, RemoteConfigStatus.fetchFailed);
      expect(service.maintenanceMode, isFalse);
      expect(service.minSupportedVersionCode, 0);

      // Resume churn inside the retry window does not refetch.
      await service.sync();
      expect(backend.fetchCalls, 1);

      now = now.add(const Duration(hours: 1, minutes: 1));
      backend.fetchError = null;
      await service.sync();
      expect(backend.fetchCalls, 2);
      expect(service.status.value, RemoteConfigStatus.active);
      expect(service.maintenanceMode, isTrue);
    });

    test('negative Console version code cannot brick the app', () async {
      final backend = _FakeBackend()..minVersion = -5;
      final service = RemoteConfigService(
        gate: () => _gate(),
        backend: backend,
      );
      await service.sync();
      expect(service.minSupportedVersionCode, 0);
    });
  });

  group('RemoteConfigService gate transitions', () {
    test('closing the gate stops serving fetched values at once', () async {
      final backend = _FakeBackend();
      var gate = _gate();
      final service = RemoteConfigService(
        gate: () => gate,
        backend: backend,
      );
      await service.sync();
      expect(service.maintenanceMode, isTrue);

      // Switch to Kids: even before the close sync runs, the live
      // gate check in the getters serves local defaults.
      gate = _gate(isKids: true);
      expect(service.maintenanceMode, isFalse);
      expect(service.minSupportedVersionCode, 0);

      await service.sync();
      expect(service.status.value, RemoteConfigStatus.closed);
      expect(backend.fetchCalls, 1);

      // Back to the adult profile: the close reset the open
      // state, so this sync re-opens with a fresh fetch attempt
      // (the SDK minimum interval throttles the network side).
      // It must not serve values before that sync completes.
      gate = _gate();
      expect(service.maintenanceMode, isFalse);
      await service.sync();
      expect(backend.fetchCalls, 2);
      expect(service.status.value, RemoteConfigStatus.active);
      expect(service.maintenanceMode, isTrue);
    });

    test('gate closing mid-fetch reports closed, serves defaults', () async {
      final backend = _FakeBackend()..fetchGate = Completer<bool>();
      var gate = _gate();
      final service = RemoteConfigService(
        gate: () => gate,
        backend: backend,
      );
      final syncing = service.sync();
      // Let the fetch start, then switch to Kids under it.
      await Future<void>.delayed(Duration.zero);
      expect(backend.fetchCalls, 1);
      gate = _gate(isKids: true);
      backend.fetchGate!.complete(true);
      await syncing;
      expect(service.status.value, RemoteConfigStatus.closed);
      expect(service.maintenanceMode, isFalse);
      expect(service.minSupportedVersionCode, 0);
    });

    test('opt-out after activation closes and stays closed', () async {
      final backend = _FakeBackend();
      var gate = _gate();
      final service = RemoteConfigService(
        gate: () => gate,
        backend: backend,
      );
      await service.sync();
      expect(service.status.value, RemoteConfigStatus.active);

      gate = _gate(optedOut: true);
      await service.sync();
      expect(service.status.value, RemoteConfigStatus.closed);
      await service.sync();
      expect(backend.fetchCalls, 1);
      expect(service.maintenanceMode, isFalse);
    });
  });

  group('allowlisted parameters', () {
    test('only safe non-personal parameters exist, defaults safe', () {
      expect(RemoteConfigParameter.values, hasLength(2));
      expect(remoteConfigLocalDefaults, {
        'hutatsu_maintenance_mode': false,
        'hutatsu_min_supported_version_code': 0,
      });
    });
  });

  group('disclosure l10n', () {
    const keys = [
      'remoteConfigTitle',
      'remoteConfigDisclosure',
      'remoteConfigStatusActive',
      'remoteConfigStatusClosed',
      'remoteConfigStatusFetching',
      'remoteConfigStatusFailed',
      'remoteConfigStatusUnsupported',
    ];

    test('strings exist in exactly 12 ARB files, disclosure names Firebase',
        () {
      final files = Directory('lib/l10n')
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'app_[^.]+\.arb$').hasMatch(f.path))
          .toList();
      expect(files, hasLength(12));
      for (final file in files) {
        final arb =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        for (final key in keys) {
          final value = arb[key];
          expect(value, isA<String>(), reason: '${file.path} missing $key');
          expect((value as String).trim(), isNotEmpty, reason: key);
        }
        expect(
          arb['remoteConfigDisclosure'] as String,
          contains('Firebase'),
          reason: file.path,
        );
      }
    });
  });
}
