import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_player.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/echo_eq_preset.dart';

void main() {
  group('echo eq preset', () {
    test('flat adds no filter at all', () {
      expect(echoEqAfChain(EchoEqPreset.flat), '');
    });

    test('bass chain is one equalizer per non-zero band', () {
      expect(
        echoEqAfChain(EchoEqPreset.bass),
        'lavfi=[equalizer=f=31:t=o:w=1:g=6,'
        'equalizer=f=62:t=o:w=1:g=5,'
        'equalizer=f=125:t=o:w=1:g=4,'
        'equalizer=f=250:t=o:w=1:g=2]',
      );
    });

    test('every preset stays inside the closed bounds', () {
      for (final preset in EchoEqPreset.values) {
        expect(preset.gainsDb, hasLength(echoEqBandHz.length));
        for (final gain in preset.gainsDb) {
          expect(gain, inInclusiveRange(-12, 6));
          expect((gain * 2) % 1, 0, reason: '0.5 dB grid');
        }
      }
    });

    test('sanitize only accepts exact preset names', () {
      expect(echoSanitizeEqPreset('bass'), EchoEqPreset.bass);
      expect(echoSanitizeEqPreset('flat'), EchoEqPreset.flat);
      expect(echoSanitizeEqPreset('BASS'), isNull);
      expect(echoSanitizeEqPreset('custom'), isNull);
      expect(echoSanitizeEqPreset(6), isNull);
      expect(echoSanitizeEqPreset(null), isNull);
      expect(echoSanitizeEqPreset('bass;volume=200'), isNull);
    });
  });

  group('echo player eq', () {
    test('choice applies chain and persists per identity', () async {
      final backend = _FakeBackend();
      final store = _FakeEqStore(identityValue: 'owner:default');
      final player = EchoPlayer(
        manager: _FakeManager(),
        backend: backend,
        eqStore: store,
      );
      addTearDown(player.dispose);
      await player.setEqPreset(EchoEqPreset.bass);
      expect(player.eqPreset, EchoEqPreset.bass);
      expect(backend.eqChains.last, echoEqAfChain(EchoEqPreset.bass));
      expect(store.stored['owner:default'], EchoEqPreset.bass);
      await player.setEqPreset(EchoEqPreset.flat);
      expect(backend.eqChains.last, '');
    });

    test('refused chain disables eq for the session, audio plain',
        () async {
      final backend = _FakeBackend()..failEq = true;
      final player = EchoPlayer(
        manager: _FakeManager(),
        backend: backend,
      );
      addTearDown(player.dispose);
      await player.setEqPreset(EchoEqPreset.vocal);
      expect(player.eqSessionDisabled, isTrue);
      expect(backend.eqChains.last, '');
    });

    test('incognito choice applies live but never persists', () async {
      final backend = _FakeBackend();
      final store = _FakeEqStore(
        identityValue: 'owner:default',
        incognito: true,
      );
      final player = EchoPlayer(
        manager: _FakeManager(),
        backend: backend,
        eqStore: store,
      );
      addTearDown(player.dispose);
      await player.setEqPreset(EchoEqPreset.night);
      expect(backend.eqChains.last, echoEqAfChain(EchoEqPreset.night));
      expect(store.stored, isEmpty);
    });
  });
}

class _FakeManager extends EchoManager {
  _FakeManager() : super(dio: Dio(), androidSupported: false);
}

class _FakeEqStore implements EchoEqPersistence {
  _FakeEqStore({this.identityValue, this.incognito = false});

  String? identityValue;
  bool incognito;
  final Map<String, EchoEqPreset> stored = {};

  @override
  String? get identity => identityValue;
  @override
  bool get incognitoOn => incognito;
  @override
  EchoEqPreset? read() =>
      incognito ? null : stored[identityValue];
  @override
  Future<bool> write(
    EchoEqPreset preset, {
    required String identity,
  }) async {
    if (incognito || identity != identityValue) return false;
    stored[identity] = preset;
    return true;
  }
}

class _FakeBackend implements EchoAudioBackend {
  final List<String> eqChains = [];
  var failEq = false;
  final _completed = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();

  @override
  Future<void> open(EchoStream stream) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setEqChain(String chain) async {
    eqChains.add(chain);
    if (failEq && chain.isNotEmpty) throw StateError('no equalizer');
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Stream<bool> get completed => _completed.stream;
  @override
  Stream<Duration> get position => _position.stream;
  @override
  Stream<Duration> get duration => _duration.stream;
  @override
  Future<void> dispose() async {
    await _completed.close();
    await _position.close();
    await _duration.close();
  }
}
