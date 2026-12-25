import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/metered_download_policy.dart';

void main() {
  test('downloads offline gate has no kids leg siklus158', () {
    final screen =
        File('lib/features/downloads/downloads_screen.dart')
            .readAsStringSync();
    expect(screen.contains('isKids'), isFalse);
    expect(screen.contains('isLoadedForCurrentUser'), isTrue);
    final blocked = OfflineProfileReport.build(
      reports: const [],
      activeProfileId: 'p1',
      gateBlocked: true,
    );
    expect(blocked.blocked, isTrue);
    expect(blocked.items, isEmpty);
    final open = OfflineProfileReport.build(
      reports: const [],
      activeProfileId: 'p1',
      gateBlocked: false,
    );
    expect(open.blocked, isFalse);
  });
}
