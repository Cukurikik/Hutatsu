import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/inbox_log.dart';

/// Siklus135 RB4 durian: parseDownloadBody must accept only the
/// canonical body recordDownload writes: marker plus the sanitized
/// item title (whitespace collapsed, trimmed, control and bidi
/// characters stripped). A whitespace-only or non-canonical title
/// is backup junk the writer never wrote, so it must fall back to
/// plain text. The empty title stays valid: sanitize can empty a
/// title and both screens render that case explicitly.
void main() {
  test('whitespace-only and non-canonical titles are rejected', () {
    for (final body in [
      'done|   ',
      'failed| ',
      'done| Ep 1',
      'done|Ep  1',
      'done|Ep\t1',
      'done|Ep\n1',
      'done|Ep\u202e1',
      'done|Ep\u200b1',
    ]) {
      expect(parseDownloadBody(body), isNull, reason: body);
    }
  });

  test('canonical writer bodies parse exactly', () {
    expect(parseDownloadBody('done|'), (done: true, itemTitle: ''));
    expect(parseDownloadBody('failed|'), (done: false, itemTitle: ''));
    expect(parseDownloadBody('done|Ep 1'), (done: true, itemTitle: 'Ep 1'));
    expect(
      parseDownloadBody('failed|Chapter | Part 2'),
      (done: false, itemTitle: 'Chapter | Part 2'),
    );
    expect(parseDownloadBody('done'), isNull);
    expect(parseDownloadBody('junk|Ep 1'), isNull);
  });

  test('store cap truncation trailing space still parses', () {
    // AnnouncementStore caps the body at 4000 runes; a canonical
    // long title cut right after a space keeps one trailing space.
    final title = '${'a' * 3994} ';
    expect('done|$title'.length, 4000);
    expect(parseDownloadBody('done|$title'), (done: true, itemTitle: title));
  });
}
