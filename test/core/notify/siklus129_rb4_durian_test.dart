// Siklus129 durian: whitespace-only strings restored from a
// backup/sync must fail closed in fromMap, not resurrect as a
// phantom subscription (url '   ' passes all()'s isNotEmpty
// filter) or block the source-name fallback in notify sync
// (sourceName '   ' is non-null, so the resolver never runs).
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

Map<String, dynamic> entry() => {
  'sourceId': 'src',
  'url': 'https://x/show',
  'title': 'Show',
  'lastCount': 12,
  'mode': 'anime',
  'updatedAt': 1700000000000,
  'sourceName': 'Some Source',
};

void main() {
  test('whitespace-only identity/display strings fail closed', () {
    final s = Subscription.fromMap(
      entry()
        ..['sourceId'] = '  '
        ..['url'] = ' \t '
        ..['title'] = '   '
        ..['sourceName'] = '  ',
    );
    expect(s.sourceId, '');
    expect(s.url, '');
    expect(s.title, '');
    expect(s.sourceName, isNull);
  });

  test('valid values incl. padding are preserved exactly', () {
    final s = Subscription.fromMap(
      entry()
        ..['title'] = ' Show '
        ..['sourceName'] = ' Some Source ',
    );
    expect(s.sourceId, 'src');
    expect(s.url, 'https://x/show');
    expect(s.title, ' Show ');
    expect(s.sourceName, ' Some Source ');
    expect(s.lastCount, 12);
    expect(s.updatedAt, 1700000000000);
  });
}
