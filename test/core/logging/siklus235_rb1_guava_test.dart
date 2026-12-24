import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('siklus235 keyed chat text and comment body', () {
    test('map dump chat text eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{text: halo semua ini pesan rahasia235, createdAt: 123}',
      );
      expect(out, isNot(contains('pesan rahasia235')));
      expect(out, contains('createdAt: 123'));
    });

    test('payload chat text eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"text":"halo semua ini pesan rahasia235","createdAt":123}',
      );
      expect(out, isNot(contains('pesan rahasia235')));
      expect(out, contains('"createdAt":123'));
    });

    test('map dump comment body eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{body: komentar pribadi saya235, state: visible, rating: 5}',
      );
      expect(out, isNot(contains('pribadi saya235')));
      expect(out, contains('state: visible'));
      expect(out, contains('rating: 5'));
    });

    test('payload comment body eaten, neighbour survives', () {
      final out = LogRedaction.redact(
        '{"body":"komentar pribadi saya235","state":"visible"}',
      );
      expect(out, isNot(contains('pribadi saya235')));
      expect(out, contains('"state":"visible"'));
    });

    test('single word chat text eaten like bio', () {
      final out = LogRedaction.redact('{text: rahasia235, eps: 12}');
      expect(out, isNot(contains('rahasia235')));
      expect(out, contains('eps: 12'));
    });

    test('neighbour keys and prose survive', () {
      expect(
        LogRedaction.redact('{context: boot, status: active, mode: lobby}'),
        contains('context: boot'),
      );
      const s = 'prosa text dan body tanpa separator selamat';
      expect(LogRedaction.redact(s), s);
    });
  });
}
