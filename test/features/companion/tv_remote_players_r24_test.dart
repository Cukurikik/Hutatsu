// R24 karakterisasi TvRemotePlayers/TvRemoteSettings:
// registry player TV untuk remote companion sebelumnya nol
// test langsung. Dipin: state kosong, player aktif menambah
// player+settingsVersion, player belum siap diteruskan apa
// adanya, unregister hanya untuk player yang sama, command
// tanpa player throw, dan peta supports/outline per player.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/companion/tv_remote_settings.dart';

class _FakePlayer implements TvRemotePlayer {
  _FakePlayer(this.kind, this._state);
  @override
  final String kind;
  Map<String, dynamic> _state;
  final List<Map<String, dynamic>> commands = [];

  @override
  Map<String, dynamic> state() => _state;

  @override
  Future<void> command(Map<String, dynamic> command) async {
    commands.add(command);
    _state = {..._state, 'playing': true};
  }

  @override
  Map<String, dynamic> liveValues() => const {};

  @override
  Future<void> applySetting(String key, Object value) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final channelCalls = <MethodCall>[];

  setUp(() {
    channelCalls.clear();
    TvRemotePlayers.current = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('hutatsu/companion'),
      (call) async {
        channelCalls.add(call);
        return null;
      },
    );
  });

  tearDown(() {
    TvRemotePlayers.current = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('hutatsu/companion'),
      null,
    );
  });

  test('no player: inactive state, command throws honest error', () async {
    expect(TvRemotePlayers.state(), {'active': false});
    await expectLater(
      TvRemotePlayers.command({'cmd': 'toggle'}),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'Start a video on the TV first',
        ),
      ),
    );
  });

  test('register active player: state gains player + settingsVersion',
      () async {
    final player = _FakePlayer('mpv', {'active': true, 'title': 'Film'});
    TvRemotePlayers.register(player);
    await Future<void>.delayed(Duration.zero);
    expect(TvRemotePlayers.state(), {
      'active': true,
      'title': 'Film',
      'player': 'mpv',
      'settingsVersion': TvRemoteSettings.version,
    });
    expect(
      channelCalls.map((c) => (c.method, c.arguments)),
      [('receiverDartPlayer', true)],
    );
  });

  test('not-ready player state passes through without version stamp',
      () async {
    TvRemotePlayers.register(_FakePlayer('mpv', {'active': false}));
    await Future<void>.delayed(Duration.zero);
    expect(TvRemotePlayers.state(), {'active': false});
  });

  test('unregister only clears the identical player', () async {
    final a = _FakePlayer('mpv', {'active': true});
    final b = _FakePlayer('mpv', {'active': true});
    TvRemotePlayers.register(a);
    TvRemotePlayers.unregister(b);
    expect(identical(TvRemotePlayers.current, a), isTrue);
    TvRemotePlayers.unregister(a);
    await Future<void>.delayed(Duration.zero);
    expect(TvRemotePlayers.current, isNull);
    expect(channelCalls.last.arguments, isFalse);
  });

  test('command runs on player and returns fresh state with ok', () async {
    final player = _FakePlayer('mpv', {'active': true, 'playing': false});
    TvRemotePlayers.register(player);
    final result = await TvRemotePlayers.command({'cmd': 'toggle'});
    expect(player.commands, [
      {'cmd': 'toggle'},
    ]);
    expect(result['ok'], isTrue);
    expect(result['playing'], isTrue);
    expect(result['player'], 'mpv');
  });

  test('supports/outline maps differ per player kind as documented', () {
    expect(TvRemoteSettings.version, 1);
    expect(TvRemoteSettings.supports.keys, containsAll(['native', 'mpv']));
    // Delay subtitle/audio hanya mpv; native tidak menawarkannya.
    expect(TvRemoteSettings.supports['mpv'], contains('subtitleDelayMs'));
    expect(
      TvRemoteSettings.supports['native'],
      isNot(contains('subtitleDelayMs')),
    );
    expect(TvRemoteSettings.supports['native'], contains('sleepMinutes'));
    expect(TvRemoteSettings.outlineTypes['native'], contains('raised'));
    expect(TvRemoteSettings.outlineTypes['mpv'], contains('glow'));
    expect(
      TvRemoteSettings.outlineTypes['mpv'],
      isNot(contains('raised')),
    );
    // Tidak ada kunci duplikat di daftar dukungan mana pun.
    for (final entry in TvRemoteSettings.supports.entries) {
      expect(entry.value.toSet(), hasLength(entry.value.length),
          reason: entry.key);
    }
  });
}
