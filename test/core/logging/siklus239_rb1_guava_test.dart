import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus239 author/reporter identity', () {
    test('comment map authorId/reporterId eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{id: c1, authorId: user239abcrahasia, displayName: Budi239, '
        'body: halo239rahasia, state: visible, reports: '
        '[{reporterId: user239xyzrahasia, reason: spam}]}',
      );
      expect(out, isNot(contains('user239abcrahasia')));
      expect(out, isNot(contains('user239xyzrahasia')));
      expect(out, contains('id: c1'));
      expect(out, contains('state: visible'));
      expect(out, contains('reason: spam'));
    });

    test('payload and equals shapes eaten', () {
      final json = LogRedaction.redact(
        '{"authorId":"user239abcrahasia","reporterId":"user239xyzrahasia",'
        '"state":"visible"}',
      );
      expect(json, isNot(contains('user239abcrahasia')));
      expect(json, isNot(contains('user239xyzrahasia')));
      expect(json, contains('"state":"visible"'));
      final eq = LogRedaction.redact(
        'authorId=user239abcrahasia reporterId=user239xyzrahasia mode=auto',
      );
      expect(eq, isNot(contains('user239abcrahasia')));
      expect(eq, isNot(contains('user239xyzrahasia')));
      expect(eq, contains('mode=auto'));
    });

    test('old pins and bare neighbours survive', () {
      const s = '{userId: 42, hostId: 7, name: lobby, tags: [a], eps: 12}';
      expect(LogRedaction.redact(s), s);
      const bare = '{author: someone, reporter: someone, status: visible}';
      expect(LogRedaction.redact(bare), bare);
      expect(
        LogRedaction.redact('boot code=200 code=net mode=auto'),
        contains('code=200'),
      );
    });
  });
}
