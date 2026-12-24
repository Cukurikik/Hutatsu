import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus245 title variant + synopsis keys', () {
    test('englishTitle/nativeTitle map dumps eaten, neighbours survive', () {
      final out = LogRedaction.redact(
        '{englishTitle: Secret Show Name, nativeTitle: Himitsu no Namae, '
        'id: 7, actorId: user-9988, hostId: host-1}',
      );
      expect(out, isNot(contains('Secret Show Name')));
      expect(out, isNot(contains('Himitsu no Namae')));
      expect(out, contains('englishTitle: <redacted>'));
      expect(out, contains('nativeTitle: <redacted>'));
      expect(out, contains('id: 7'));
      expect(out, contains('actorId: user-9988'));
      expect(out, contains('hostId: host-1'));
    });

    test('metaTitle/synopsis eaten, equals and quoted shapes', () {
      final out = LogRedaction.redact(
        '{metaTitle: Episode Secret Name, number: 3} '
        'synopsis="A secret plot" id=7 '
        '{synopsis: A secret plot summary here, id: 8} '
        'englishTitle=Secret Show Name eps=12',
      );
      expect(out, isNot(contains('Episode Secret Name')));
      expect(out, isNot(contains('A secret plot')));
      expect(out, isNot(contains('Secret Show Name')));
      expect(out, contains('metaTitle: <redacted>'));
      expect(out, contains('synopsis=<redacted>'));
      expect(out, contains('number: 3'));
      expect(out, contains('id=7'));
      expect(out, contains('eps=12'));
    });

    test('old pins and single-token values survive', () {
      const s = '{userId: 42, hostId: 7, name: lobby, tags: [a], eps: 12} '
          'boot code=200 code=net title=none englishTitle=none '
          'synopsis=none mode=auto';
      expect(LogRedaction.redact(s), s);
    });
  });
}
