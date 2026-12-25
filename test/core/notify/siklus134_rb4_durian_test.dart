import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/inbox_log.dart';

/// Siklus134 RB4 durian: parseExtensionBody must accept only the
/// canonical body recordExtensionsUpdated writes (updated|deferred
/// plain decimal, at least one side positive). int.tryParse also
/// accepts '+3', ' 3', '0x10' and '03', and the range check accepts
/// '0|0', so backup junk rendered as a localized count instead of
/// falling back to plain text like parseDownloadBody promises.
void main() {
  test('non-canonical tryParse variants are rejected', () {
    for (final body in ['+3|1', ' 3|1', '3 |1', '0x10|0', '03|1', '3|+1']) {
      expect(parseExtensionBody(body), isNull, reason: body);
    }
  });

  test('both-zero body the writer never writes is rejected', () {
    expect(parseExtensionBody('0|0'), isNull);
  });

  test('canonical writer bodies parse exactly', () {
    expect(parseExtensionBody('3|1'), (updated: 3, deferred: 1));
    expect(parseExtensionBody('0|2'), (updated: 0, deferred: 2));
    expect(parseExtensionBody('100000|0'), (updated: 100000, deferred: 0));
    expect(parseExtensionBody('100001|0'), isNull);
    expect(parseExtensionBody('-1|2'), isNull);
  });
}
