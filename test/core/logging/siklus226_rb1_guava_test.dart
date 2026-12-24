import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus226 snake_case identity keys', () {
    test('map dump family_name eaten, neighbour survives', () {
      final out = LogRedaction.redact('{family_name: SaputraSecret, eps: 12}');
      expect(out, isNot(contains('SaputraSecret')));
      expect(out, contains('eps: 12'));
    });

    test('JSON global_name quoted eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"global_name": "Global Secret Name", "eps": 12}',
      );
      expect(out, isNot(contains('Global Secret Name')));
      expect(out, contains('"eps": 12'));
    });

    test('map dump avatar_url eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{avatar_url: https://cdn.example/avatars/99887766.png, eps: 12}',
      );
      expect(out, isNot(contains('99887766')));
      expect(out, contains('eps: 12'));
    });

    test('key= family_name eaten, neighbour survives', () {
      final out = LogRedaction.redact('family_name=FamilySecret eps=12');
      expect(out, isNot(contains('FamilySecret')));
      expect(out, contains('eps=12'));
    });

    test('prose family_name without separator survives', () {
      const s = 'family_name is a key name here';
      expect(LogRedaction.redact(s), s);
    });

    test('neighbour family global avatar keys survive', () {
      expect(
        LogRedaction.redact('{family: Comedy, eps: 12}'),
        contains('Comedy'),
      );
      expect(
        LogRedaction.redact('{global: true, eps: 12}'),
        contains('global: true'),
      );
      expect(
        LogRedaction.redact('{avatar: placeholder, eps: 12}'),
        contains('placeholder'),
      );
    });
  });
}
