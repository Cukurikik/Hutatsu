// Siklus127 durian: corrupt subscription fields restored from a
// backup/sync must fail closed per field, not become garbage
// strings or negative counts/timestamps that trip the
// constructor asserts (debug) or corrupt sync comparisons
// (release).
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Map<String, dynamic> entry() => {
  'sourceId': 'src',
  'url': 'https://x/show',
  'title': 'Show',
  'cover': 'https://x/cover.jpg',
  'coverHeaders': {'Referer': 'https://x/'},
  'lastCount': 12,
  'mode': 'anime',
  'updatedAt': 1700000000000,
};

void main() {
  test('non-string identity fields fail closed, not garbage', () {
    final m = entry()
      ..['sourceId'] = 42
      ..['url'] = 123
      ..['title'] = ['Show'];
    final s = Subscription.fromMap(m);
    expect(s.sourceId, SourceId(''));
    expect(s.url, WebUrl(''));
    expect(s.title, '');
  });

  test('negative count/timestamp fall back, not assert/corrupt', () {
    final m = entry()
      ..['lastCount'] = -5
      ..['updatedAt'] = -1;
    final s = Subscription.fromMap(m);
    expect(s.lastCount, 0);
    expect(s.updatedAt, isNull);
  });

  test('coverHeaders keeps only string entries', () {
    final m = entry()
      ..['coverHeaders'] = {
        'Referer': 'https://x/',
        'X-Null': null,
        'X-Num': 7,
        9: 'nine',
      };
    final s = Subscription.fromMap(m);
    expect(s.coverHeaders, {'Referer': 'https://x/'});
  });

  test('valid values are preserved exactly', () {
    final s = Subscription.fromMap(entry());
    expect(s.sourceId, SourceId('src'));
    expect(s.url, WebUrl('https://x/show'));
    expect(s.title, 'Show');
    expect(s.coverHeaders, {'Referer': 'https://x/'});
    expect(s.lastCount, 12);
    expect(s.updatedAt, 1700000000000);
    final zero = Subscription.fromMap(
      entry()
        ..['lastCount'] = 0
        ..['updatedAt'] = 0,
    );
    expect(zero.lastCount, 0);
    expect(zero.updatedAt, 0);
  });
}
