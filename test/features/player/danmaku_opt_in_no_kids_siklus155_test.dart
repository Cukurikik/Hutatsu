import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_overlay.dart';

void main() {
  test('siklus155 danmaku opt-in gate has no Kids leg', () {
    expect(
      danmakuOptInCanEnable(identityLoaded: true, incognito: false),
      isTrue,
    );
    expect(
      danmakuOptInCanEnable(identityLoaded: false, incognito: false),
      isFalse,
    );
    expect(
      danmakuOptInCanEnable(identityLoaded: true, incognito: true),
      isFalse,
    );
    final src = File('lib/features/player/danmaku_overlay.dart')
        .readAsStringSync();
    final start = src.indexOf('bool danmakuOptInCanEnable');
    final gate = src.substring(start, src.indexOf(';', start));
    expect(gate.contains('isKids'), isFalse);
    for (final path in [
      'lib/features/player/danmaku_quick_button.dart',
      'lib/features/settings/settings_playback.dart',
    ]) {
      final caller = File(path).readAsStringSync();
      final call = caller.substring(caller.indexOf('danmakuOptInCanEnable('));
      expect(call.substring(0, call.indexOf(');')).contains('isKids'), isFalse);
    }
  });
}
