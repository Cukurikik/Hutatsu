import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('boot ios recovery host gate has no kids leg siklus186', () {
    final src = File('lib/core/boot/hutatsu_app.dart').readAsStringSync();
    final start = src.indexOf('iOS foreground recovery');
    final end = src.indexOf('Gated boot resume of torrent', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('iosBackgroundTasksSupported'), isTrue);
    expect(gate.contains('AppLifecycleState.resumed'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
    expect(gate.contains('recoverBackgroundHlsJobs'), isTrue);
    expect(gate.contains('dataProfileId'), isTrue);
    expect(gate.contains('resumeInterrupted'), isTrue);
  });
}
