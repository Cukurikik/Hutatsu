import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Rect, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_overscan.dart';
import 'package:hutatsu/core/tv/tv_remote_keys.dart';

KeyEvent _event(LogicalKeyboardKey key, String phase) {
  const physical = PhysicalKeyboardKey.keyA;
  return switch (phase) {
    'down' => KeyDownEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    ),
    'repeat' => KeyRepeatEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    ),
    _ => KeyUpEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    ),
  };
}

void main() {
  group('colour keys', () {
    test('red danmaku, green subtitles, yellow quality', () {
      expect(
        tvRemoteActionFor(LogicalKeyboardKey.colorF0Red),
        TvRemoteAction.toggleDanmaku,
      );
      expect(
        tvRemoteActionFor(LogicalKeyboardKey.colorF1Green),
        TvRemoteAction.openSubtitles,
      );
      expect(
        tvRemoteActionFor(LogicalKeyboardKey.colorF2Yellow),
        TvRemoteAction.openQuality,
      );
    });

    test('blue and D-pad/OK/Back stay unmapped', () {
      for (final key in [
        LogicalKeyboardKey.colorF3Blue,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.goBack,
        LogicalKeyboardKey.contextMenu,
      ]) {
        expect(tvRemoteActionFor(key), isNull, reason: '$key');
      }
    });
  });

  group('media keys', () {
    test('transport mapping', () {
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaPlay),
          TvRemoteAction.play);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaPause),
          TvRemoteAction.pause);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaPlayPause),
          TvRemoteAction.playPause);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaStop),
          TvRemoteAction.stop);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaFastForward),
          TvRemoteAction.fastForward);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaRewind),
          TvRemoteAction.rewind);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaTrackNext),
          TvRemoteAction.nextEpisode);
      expect(tvRemoteActionFor(LogicalKeyboardKey.mediaTrackPrevious),
          TvRemoteAction.previousEpisode);
    });

    test('only seek repeats; one-shot actions fire on down only', () {
      const green = LogicalKeyboardKey.colorF1Green;
      final action = tvRemoteActionFor(green)!;
      expect(tvRemoteActionAccepts(action, _event(green, 'down')), isTrue);
      expect(tvRemoteActionAccepts(action, _event(green, 'repeat')), isFalse);
      expect(tvRemoteActionAccepts(action, _event(green, 'up')), isFalse);

      const ff = LogicalKeyboardKey.mediaFastForward;
      final seek = tvRemoteActionFor(ff)!;
      expect(tvRemoteActionAccepts(seek, _event(ff, 'down')), isTrue);
      expect(tvRemoteActionAccepts(seek, _event(ff, 'repeat')), isTrue);
      expect(tvRemoteActionAccepts(seek, _event(ff, 'up')), isFalse);
    });
  });

  group('overscan', () {
    test('5% per axis, degenerate sizes safe', () {
      final insets = tvOverscanInsets(const Size(1920, 1080));
      expect(insets.left, 96);
      expect(insets.top, 54);
      expect(tvOverscanInsets(Size.zero).left, 0);
      expect(tvOverscanInsets(const Size(double.infinity, 1080)).left, 0);
    });

    test('rect safety', () {
      const size = Size(1000, 500);
      expect(
        tvRectIsOverscanSafe(const Rect.fromLTRB(50, 25, 950, 475), size),
        isTrue,
      );
      expect(
        tvRectIsOverscanSafe(const Rect.fromLTRB(0, 25, 950, 475), size),
        isFalse,
      );
    });
  });

  group('Google TV launcher audit', () {
    test('manifest declares leanback launcher, banner, optional features',
        () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android.intent.category.LEANBACK_LAUNCHER'));
      expect(manifest, contains('android:banner="@drawable/tv_banner"'));
      // TV features must stay optional so the same APK installs on phones.
      expect(
        manifest,
        contains(
          'android:name="android.software.leanback" android:required="false"',
        ),
      );
      expect(
        manifest,
        contains(
          'android:name="android.hardware.touchscreen" android:required="false"',
        ),
      );
    });

    test('tv banner is 320x180 (xhdpi launcher banner size)', () {
      final bytes = File(
        'android/app/src/main/res/drawable-xhdpi/tv_banner.png',
      ).readAsBytesSync();
      final data = ByteData.sublistView(bytes);
      expect(data.getUint32(16), 320);
      expect(data.getUint32(20), 180);
    });
  });
}
