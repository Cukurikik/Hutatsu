import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/share_inbox.dart';

ShareInboxItem item(String v, {ShareAction a = ShareAction.search}) =>
    ShareInboxItem(id: 'i1', value: v, action: a, createdAtMs: 1);

void main() {
  const gate = ShareGate(identityLoaded: true);

  test('AY78 discard membawa sebab generik tanpa isi payload', () {
    final blocked = classifyShareItem(item('javascript:alert(1)'), gate);
    expect(blocked, isA<ShareDiscard>());
    expect((blocked as ShareDiscard).reason, ShareDiscardReason.blockedScheme);
    final gated = classifyShareItem(
      item('https://example.com/a', a: ShareAction.save),
      const ShareGate(identityLoaded: true, incognito: true),
    );
    expect((gated as ShareDiscard).reason, ShareDiscardReason.gate);
  });

  test('AY78 teks panjang satu nasib: cari dari kepala 500', () {
    final long = 'Frieren ${'x' * 600}';
    final d = classifyShareItem(item(long), gate);
    expect(d, isA<ShareSearch>());
    expect((d as ShareSearch).query.length, lessThanOrEqualTo(500));
  });

  test('AY78 inbox oversize/malformed terhitung, tidak senyap', () {
    final report = ShareInboxItem.parseInboxReport([
      {'id': 'a', 'value': 'https://example.com/a', 'action': 'save', 'createdAtMs': 1},
      {'id': 'b', 'value': 'x' * 3000, 'action': 'save', 'createdAtMs': 2},
      {'id': 'c', 'value': '', 'action': 'save', 'createdAtMs': 3},
    ]);
    expect(report.items.length, 1);
    expect(report.dropped, 2);
  });
}
