import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/features/companion/companion_settings_screen.dart';
import 'package:hutatsu/features/companion/remote_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  RemoteSession session() {
    final s = RemoteSession();
    s.channelDeadline = const Duration(milliseconds: 300);
    s.commandDeadline = const Duration(milliseconds: 300);
    s.stateDeadline = const Duration(milliseconds: 300);
    addTearDown(s.dispose);
    return s;
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(RemoteSession.channel, null);
  });

  test('hung command hits deadline and the queue stays alive', () async {
    var hang = true;
    var calls = 0;
    messenger.setMockMethodCallHandler(RemoteSession.channel, (call) {
      calls++;
      if (hang) return Completer<String>().future;
      return Future<String>.value('{"ok":true}');
    });
    final s = session()..connected = true;
    await expectLater(
      s.command('catalogues'),
      throwsA(isA<TimeoutException>()),
    );
    expect(s.error, contains('Timed out'));
    // The serial queue is not wedged behind the hung call.
    hang = false;
    final reply = await s.command('catalogues');
    expect(reply['ok'], isTrue);
    expect(calls, 2);
  });

  test('hung connect clears reconnecting with an honest error', () async {
    messenger.setMockMethodCallHandler(
      RemoteSession.channel,
      (call) => Completer<dynamic>().future,
    );
    final s = session();
    await expectLater(
      s.connect({'address': '192.168.1.2:1234', 'pin': '123456'}),
      throwsA(isA<TimeoutException>()),
    );
    expect(s.reconnecting, isFalse);
    expect(s.connected, isFalse);
    expect(s.error, contains('Timed out'));
    // refreshConnection also returns instead of hanging the poller.
    await s.refreshConnection();
  });

  testWidgets('TV receiver hang shows error and the switch lives again', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    addTearDown(() => sl.reset());
    var hang = true;
    messenger.setMockMethodCallHandler(RemoteSession.channel, (call) {
      if (call.method == 'receiverState' && hang) {
        return Completer<Map<String, dynamic>>().future;
      }
      if (call.method == 'receiverState') {
        return Future<Map<String, dynamic>>.value({'hosting': false});
      }
      return Future<dynamic>.value(null);
    });
    await tester.pumpWidget(
      const MaterialApp(home: CompanionSettingsScreen()),
    );
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 46));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('Timed out'), findsOneWidget);
    final tile = tester.widget<Switch>(find.byType(Switch).first);
    expect(tile.onChanged, isNotNull);
    hang = false;
    expect(tester.takeException(), isNull);
  });
}
