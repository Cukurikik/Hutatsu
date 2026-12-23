// RB4 siklus70 (jarum70): scanner literal-prefix /
// negative-collection meta-gate, dry-layout exact-zero
// + tight-constraint boundary, HomeLoadedEmptyView
// intrinsic collapse, voice live-region node identity
// behaviour (listening -> processing).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/ui/phone_voice_search_sheet.dart';
import 'package:hutatsu/core/ui/states.dart';
import 'package:hutatsu/features/home/home_screen.dart'
    show HomeLoadedEmptyView;

void main() {
  test('scanner siklus70 block pins prefix/negative/collection',
      () {
    final src = File(
      'test/core/notify/android_permission_needle_gate_test.dart',
    ).readAsStringSync();
    final start = src.indexOf('// RB4 siklus70');
    expect(start, isNonNegative,
        reason: 'siklus70 scanner pin block must exist');
    final block = src.substring(start);
    for (final form in [
      r'W($name: nullableHandler);',
      r'W($name: trueValue);',
      r'W($name: falsey);',
      r'final r = ($name: -1);',
      r'final r = ($name: []);',
      r'final r = ($name: {});',
    ]) {
      expect(block, contains(form),
          reason: 'pin form $form must cover every name');
    }
    expect(
      src,
      contains(r'(?:null|true|false)\b(?!\s*(?:\?\?|\?(?![.\[])'),
      reason: 'word-boundary + negative literal in regex tail',
    );
  });

  testWidgets(
      'dry layout exact zero loose, tight size when tight, '
      'both proxies equivalent', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const SizedBox(
                height: 200,
                child: EmptyState(
                  icon: Icons.inbox_outlined,
                  message: 'Nothing here',
                ),
              ),
              SizedBox(
                height: 200,
                child: HomeLoadedEmptyView(
                  mode: ContentMode.anime,
                  sourceName: 'allanime',
                  onRetry: () {},
                  onInstallSources: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    for (final type in [EmptyState, HomeLoadedEmptyView]) {
      final box = tester.renderObject<RenderBox>(
        find.byType(type),
      );
      expect(
        box.getDryLayout(
          const BoxConstraints(maxWidth: 400, maxHeight: 400),
        ),
        Size.zero,
        reason: '$type dry layout loose must be exact zero',
      );
      expect(
        box.getDryLayout(
          const BoxConstraints.tightFor(width: 120, height: 80),
        ),
        const Size(120, 80),
        reason: '$type dry layout tight = tight size '
            '(constrain(Size.zero) boundary, stated)',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'intrinsic boundary: IntrinsicHeight measures home '
      'empty view as zero (documented collapse)',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: IntrinsicHeight(
              child: HomeLoadedEmptyView(
                mode: ContentMode.anime,
                sourceName: 'allanime',
                onRetry: () {},
                onInstallSources: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(HomeLoadedEmptyView)).height,
      0,
      reason: 'boundary pin: never size HomeLoadedEmptyView '
          'by IntrinsicHeight/dialog/table',
    );
  });

  testWidgets(
      'voice status listening->processing updates label on '
      'same live-region node', (tester) async {
    const voice = MethodChannel('hutatsu/phone_voice_search');
    const permissions =
        MethodChannel('flutter.baseflow.com/permissions/methods');
    final calls = <MethodCall>[];
    final result = Completer<String?>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'requestPermissions') {
        return {
          Permission.microphone.value: PermissionStatus.granted.index,
        };
      }
      return PermissionStatus.granted.index;
    });
    messenger.setMockMethodCallHandler(voice, (call) async {
      calls.add(call);
      if (call.method == 'listen') return result.future;
      return true;
    });
    addTearDown(() {
      for (final channel in [voice, permissions]) {
        messenger.setMockMethodCallHandler(channel, null);
      }
    });
    final handle = tester.ensureSemantics();
    tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPhoneVoiceSearchSheet(context),
              child: const Text('Open voice'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open voice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final id = (calls.lastWhere((c) => c.method == 'listen').arguments
        as Map)['sessionId'];
    Future<void> emit(String state) async {
      await messenger.handlePlatformMessage(
        voice.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('state', {'sessionId': id, 'state': state}),
        ),
        (_) {},
      );
      await tester.pump();
    }

    await emit('listening');
    expect(find.text('Listening…'), findsOneWidget);
    final before =
        tester.getSemantics(find.bySemanticsLabel('Listening…'));
    await emit('processing');
    expect(find.text('Finding the words…'), findsOneWidget);
    final after = tester
        .getSemantics(find.bySemanticsLabel('Finding the words…'));
    expect(after.id, before.id,
        reason: 'status change updates the single live node, '
            'not a new announcement node');
    result.complete(null);
    await tester.pumpAndSettle();
    handle.dispose();
  });
}
