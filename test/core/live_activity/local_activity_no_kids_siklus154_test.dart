import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/live_activity/local_live_activity.dart';

void main() {
  test('siklus154 live activity privacy gate has no Kids leg', () {
    const open = LocalActivityPrivacy(showTitlesOptIn: true);
    expect(open.titleAllowed(provenSafe: true), isTrue);
    expect(open.titleAllowed(provenSafe: false), isFalse);
    const incognito = LocalActivityPrivacy(
      incognito: true,
      showTitlesOptIn: true,
    );
    expect(incognito.titleAllowed(provenSafe: true), isFalse);
    const optOut = LocalActivityPrivacy();
    expect(optOut.titleAllowed(provenSafe: true), isFalse);
    final src = File('lib/core/live_activity/local_live_activity.dart')
        .readAsStringSync();
    final gate = src.substring(
      src.indexOf('class LocalActivityPrivacy'),
      src.indexOf('class LocalActivityPrivacy') + 700,
    );
    expect(gate.contains('isKids'), isFalse);
    final caller = File('lib/core/di/injector.dart').readAsStringSync();
    final call = caller.substring(caller.indexOf('LocalActivityPrivacy('));
    expect(call.substring(0, call.indexOf('),')).contains('isKids'), isFalse);
  });
}
