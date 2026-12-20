import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/tv/tv_native_key_bridge.dart';
import 'package:hutatsu/core/tv/tv_remote_keys.dart';

Map<String, Object> _payload(int keyCode, [String phase = 'down']) =>
    {'keyCode': keyCode, 'phase': phase};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('android keycode classification', () {
    test('colour, captions and audio-track keys', () {
      expect(tvRemoteActionForAndroidKeyCode(183),
          TvRemoteAction.toggleDanmaku);
      expect(tvRemoteActionForAndroidKeyCode(184),
          TvRemoteAction.openSubtitles);
      expect(tvRemoteActionForAndroidKeyCode(175),
          TvRemoteAction.openSubtitles);
      expect(tvRemoteActionForAndroidKeyCode(185),
          TvRemoteAction.openQuality);
      expect(tvRemoteActionForAndroidKeyCode(222), TvRemoteAction.openAudio);
      // Blue stays deliberately unmapped; unknown codes are not guessed.
      expect(tvRemoteActionForAndroidKeyCode(186), isNull);
      expect(tvRemoteActionForAndroidKeyCode(166), isNull); // channel up
      expect(tvRemoteActionForAndroidKeyCode(23), isNull); // dpad center
    });

    test('media transport keys', () {
      expect(tvRemoteActionForAndroidKeyCode(126), TvRemoteAction.play);
      expect(tvRemoteActionForAndroidKeyCode(127), TvRemoteAction.pause);
      expect(tvRemoteActionForAndroidKeyCode(85), TvRemoteAction.playPause);
      expect(tvRemoteActionForAndroidKeyCode(79), TvRemoteAction.playPause);
      expect(tvRemoteActionForAndroidKeyCode(86), TvRemoteAction.stop);
      expect(tvRemoteActionForAndroidKeyCode(90),
          TvRemoteAction.fastForward);
      expect(tvRemoteActionForAndroidKeyCode(89), TvRemoteAction.rewind);
      expect(tvRemoteActionForAndroidKeyCode(87),
          TvRemoteAction.nextEpisode);
      expect(tvRemoteActionForAndroidKeyCode(88),
          TvRemoteAction.previousEpisode);
    });

    test('logical captions/audio-track keys classify too', () {
      expect(tvRemoteActionFor(LogicalKeyboardKey.closedCaptionToggle),
          TvRemoteAction.openSubtitles);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaAudioTrack),
          TvRemoteAction.openAudio);
    });
  });

  group('dispatcher', () {
    test('top handler only; decline swallows, never falls through', () {
      final d = TvNativeKeyDispatcher();
      final seen = <String>[];
      d.register((a) {
        seen.add('under:$a');
        return true;
      });
      final unregisterTop = d.register((a) {
        seen.add('top:$a');
        return false; // overlay owns the remote
      });
      expect(d.dispatch(_payload(85)), isTrue);
      expect(seen, ['top:TvRemoteAction.playPause']);
      unregisterTop();
      unregisterTop(); // idempotent
      expect(d.dispatch(_payload(85)), isTrue);
      expect(seen.last, 'under:TvRemoteAction.playPause');
    });

    test('phase gate: repeat only seek, up never, blue swallowed', () {
      final d = TvNativeKeyDispatcher();
      final seen = <TvRemoteAction>[];
      d.register((a) {
        seen.add(a);
        return true;
      });
      expect(d.dispatch(_payload(184, 'repeat')), isTrue);
      expect(d.dispatch(_payload(184, 'up')), isTrue);
      expect(seen, isEmpty);
      expect(d.dispatch(_payload(90, 'repeat')), isTrue);
      expect(d.dispatch(_payload(90, 'up')), isTrue);
      expect(seen, [TvRemoteAction.fastForward]);
      expect(d.dispatch(_payload(186)), isTrue); // blue swallow
      expect(seen, hasLength(1));
    });

    test('malformed payloads and no handler are not consumed', () {
      final d = TvNativeKeyDispatcher();
      expect(d.dispatch(_payload(85)), isFalse); // no handler yet
      d.register((_) => true);
      for (final bad in [
        null,
        'nativeKey',
        {'keyCode': '85', 'phase': 'down'},
        {'keyCode': 85},
        {'keyCode': 85, 'phase': 'sideways'},
        {'keyCode': 999, 'phase': 'down'},
        {'phase': 'down'},
      ]) {
        expect(d.dispatch(bad), isFalse, reason: '$bad');
      }
    });

    test('throwing handler is reported and swallowed', () {
      final d = TvNativeKeyDispatcher();
      d.register((_) => throw StateError('boom'));
      expect(d.dispatch(_payload(126)), isTrue);
    });
  });

  group('channel glue', () {
    test('native forwarding on with first handler, off with last', () async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(TvNativeKeyBridge.channel,
          (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(TvNativeKeyBridge.channel, null));

      final un1 = TvNativeKeyBridge.register((_) => true,
          platform: const PlatformInfo.android());
      final un2 = TvNativeKeyBridge.register((_) => true,
          platform: const PlatformInfo.android());
      await pumpEventQueue();
      expect(calls, hasLength(1));
      expect(calls.single.method, 'setEnabled');
      expect(calls.single.arguments, {'enabled': true});

      un1();
      await pumpEventQueue();
      expect(calls, hasLength(1)); // one handler remains
      un2();
      un2(); // idempotent
      await pumpEventQueue();
      expect(calls, hasLength(2));
      expect(calls.last.arguments, {'enabled': false});
    });
  });

  group('native contract', () {
    test('MainActivity forwards exactly the Dart keycode set, gated', () {
      final kt = File(
        'android/app/src/main/kotlin/com/hutatsu/app/MainActivity.kt',
      ).readAsStringSync();
      expect(kt, contains('"hutatsu/tv_native_keys"'));
      expect(kt, contains('tvNativeKeysEnabled && event.keyCode'));
      for (final name in [
        'KEYCODE_HEADSETHOOK',
        'KEYCODE_MEDIA_PLAY_PAUSE',
        'KEYCODE_MEDIA_STOP',
        'KEYCODE_MEDIA_NEXT',
        'KEYCODE_MEDIA_PREVIOUS',
        'KEYCODE_MEDIA_REWIND',
        'KEYCODE_MEDIA_FAST_FORWARD',
        'KEYCODE_MEDIA_PLAY',
        'KEYCODE_MEDIA_PAUSE',
        'KEYCODE_CAPTIONS',
        'KEYCODE_PROG_RED',
        'KEYCODE_PROG_GREEN',
        'KEYCODE_PROG_YELLOW',
        'KEYCODE_PROG_BLUE',
        'KEYCODE_MEDIA_AUDIO_TRACK',
      ]) {
        expect(kt, contains(name), reason: name);
      }
      expect(tvNativeForwardedKeyCodes, hasLength(15));
    });

    test('TvPlayerActivity transport: stop, headset, repeat guard, menu',
        () {
      final kt = File(
        'android/app/src/main/kotlin/com/hutatsu/app/TvPlayerActivity.kt',
      ).readAsStringSync();
      expect(kt, contains('KEYCODE_MEDIA_STOP'));
      expect(kt, contains('KEYCODE_HEADSETHOOK'));
      expect(kt, contains('event.repeatCount == 0'));
      expect(kt, contains('if (handleMediaTransport(event)) return true'));
    });
  });
}
