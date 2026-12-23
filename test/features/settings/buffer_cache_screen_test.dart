import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/ui/settings_widgets.dart';
import 'package:hutatsu/features/settings/buffer_cache_screen.dart';

class _Prefs extends PlaybackPrefs {
  bool nativeEnabled = false;
  bool diskEnabled = false;
  int nativeMb = 128;
  @override
  bool get phoneNativeCacheEnabled => nativeEnabled;
  @override
  bool get phoneDiskCacheEnabled => diskEnabled;
  @override
  int get phoneNativeCacheMb => nativeMb;
  @override
  int get phoneDiskCacheGb => 2;
  // The buffer group reads these; the stand-in has no storage box behind it.
  @override
  bool get customBufferEnabled => false;
  @override
  int get customBufMinSecs => 50;
  @override
  int get customBufMaxSecs => 60;
  @override
  int get customBufStartSecs => 3;
  @override
  int get customBufRebufferSecs => 5;
  @override
  int get customBufBackSecs => 30;
  @override
  int get customBufMemoryMb => 128;
  @override
  String get videoBufferSize => 'default';
  @override
  String get videoBufferLength => 'default';
  @override
  Future<void> setPhoneNativeCacheEnabled(bool value) async {
    nativeEnabled = value;
  }

  @override
  Future<void> setPhoneDiskCacheEnabled(bool value) async {
    diskEnabled = value;
  }

  @override
  Future<void> setPhoneNativeCacheMb(int value) async {
    nativeMb = value;
  }
}

void main() {
  const channel = MethodChannel('hutatsu/phone_player');
  late _Prefs prefs;
  final calls = <String>[];
  setUp(() async {
    prefs = _Prefs();
    sl.registerSingleton<PlaybackPrefs>(prefs);
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return call.method == 'cacheInfo'
              ? {'nativeLimitMb': 256, 'javaLimitMb': 64, 'diskBytes': 1048576}
              : false;
        });
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await sl.reset();
  });

  testWidgets(
    'disk cache slider is opt-in and limited; memory cache is a switch',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: BufferCacheScreen()));
      await tester.pumpAndSettle();
      // Only the disk cache has a slider. The memory cache is just a switch (its
      // size is automatic), and the buffer sliders appear when Custom is on.
      final sliders = find.byType(Slider);
      expect(sliders, findsOneWidget);
      expect(tester.widget<Slider>(sliders).max, 20);
      expect(tester.widget<Slider>(sliders).onChanged, isNull);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(prefs.phoneNativeCacheEnabled, isTrue);
      expect(find.text('Player buffer'), findsNothing);
      expect(prefs.videoBufferSize, 'default');
      expect(prefs.videoBufferLength, 'default');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('busy cache clear is explained and does not report success', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BufferCacheScreen()));
    await tester.pumpAndSettle();
    final clear = find.text('Clear playback cache');
    // The page is longer now (buffer group in the middle): scroll to the row.
    await tester.scrollUntilVisible(clear, 300);
    await tester.pumpAndSettle();
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(calls, contains('clearPlaybackCache'));
    expect(
      find.text('Close the Android player before clearing its playback cache.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'unavailable memory cache can still be turned off after restore',
    (tester) async {
      prefs.nativeEnabled = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => {
              'nativeLimitMb': 0,
              'javaLimitMb': 64,
              'diskBytes': 0,
              'cacheError': true,
            },
          );
      await tester.pumpWidget(const MaterialApp(home: BufferCacheScreen()));
      await tester.pumpAndSettle();
      // memory cache, custom buffer, disk cache
      expect(find.byType(Switch), findsNWidgets(3));
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(prefs.phoneNativeCacheEnabled, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
  for (final direction in TextDirection.values) {
    testWidgets(
      'cache cards fit a narrow $direction screen with readable descriptions',
      (tester) async {
        tester.view.physicalSize = const Size(360, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: direction,
              child: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
                child: const BufferCacheScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final memoryCard = find
            .ancestor(
              of: find.byType(Switch).first,
              matching: find.byType(SettingsCard),
            )
            .first;
        final surface = find
            .descendant(of: memoryCard, matching: find.byType(Material))
            .first;
        expect(tester.getRect(surface).left, 16);
        expect(tester.getRect(surface).right, 344);
        final description = find.text(
          'Keep playback buffers in native memory instead of the Java heap, so large files can buffer further without memory pressure. Use more RAM.',
        );
        expect(tester.widget<Text>(description).maxLines, isNull);
        final diskCard = find
            .ancestor(
              of: find.byType(Slider).last,
              matching: find.byType(SettingsCard),
            )
            .first;
        final clearCard = find
            .ancestor(
              of: find.text('Clear playback cache'),
              matching: find.byType(SettingsCard),
            )
            .first;
        expect(
          Directionality.of(tester.element(find.byType(Slider).first)),
          TextDirection.ltr,
        );
        await tester.scrollUntilVisible(
          find.text('Clear playback cache'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          tester.getRect(clearCard).top - tester.getRect(diskCard).bottom,
          greaterThanOrEqualTo(12),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'hung cacheInfo hits deadline: unavailable + Retry, retry recovers',
    (tester) async {
      var hang = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call.method);
            if (hang) return Completer<Object?>().future;
            return Future.value({
              'nativeLimitMb': 256,
              'javaLimitMb': 64,
              'diskBytes': 1048576,
            });
          });
      await tester.pumpWidget(
        const MaterialApp(
          home: BufferCacheScreen(loadTimeout: Duration(milliseconds: 100)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      // No eternal spinner: honest unavailable with a way back.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.text('Could not read the playback cache. Try opening this page again.'),
        findsOneWidget,
      );
      final retry = find.text('Retry');
      expect(retry, findsOneWidget);
      hang = false;
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Clear playback cache'), findsOneWidget);
      expect(calls.where((c) => c == 'cacheInfo').length, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('hung clear hits deadline: explained, row alive again', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call.method);
          if (call.method == 'clearPlaybackCache') {
            return Completer<Object?>().future;
          }
          return Future.value({
            'nativeLimitMb': 256,
            'javaLimitMb': 64,
            'diskBytes': 1048576,
          });
        });
    await tester.pumpWidget(
      const MaterialApp(
        home: BufferCacheScreen(clearTimeout: Duration(milliseconds: 100)),
      ),
    );
    await tester.pumpAndSettle();
    final clear = find.text('Clear playback cache');
    await tester.scrollUntilVisible(clear, 300);
    await tester.pumpAndSettle();
    await tester.tap(clear);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(
      find.text('Could not read the playback cache. Try opening this page again.'),
      findsOneWidget,
    );
    // Row is tappable again: a second tap reaches the channel.
    await tester.tap(clear);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(calls.where((c) => c == 'clearPlaybackCache').length, 2);
    expect(tester.takeException(), isNull);
  });
}
