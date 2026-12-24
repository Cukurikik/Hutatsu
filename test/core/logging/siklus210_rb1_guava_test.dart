import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin210 param query URL q/query AY79 residual', () {
    test('?q= judul pencarian tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        'route detail url=https://api.example/anime?q=Judul%20Rahasia'
        '&limit=1&fields=num_episodes sourceId=abc',
      );
      expect(out, isNot(contains('Judul')));
      expect(out, contains('q=<redacted>'));
      expect(out, contains('limit=1'));
      expect(out, contains('fields=num_episodes'));
      expect(out, contains('sourceId=abc'));
    });

    test('&q= dan ?query= kata pencarian tidak bocor', () {
      final out = LogRedaction.redact(
        'GET https://api.example/search?extended=full&q=kata+pribadi'
        '&limit=12 lalu hutatsu://search?query=halo%20dunia&src=tv',
      );
      expect(out, isNot(contains('kata+pribadi')));
      expect(out, isNot(contains('halo')));
      expect(out, contains('extended=full'));
      expect(out, contains('limit=12'));
      expect(out, contains('src=tv'));
    });

    test('prosa q= tanpa jangkar URL dan param lain persis', () {
      expect(
        LogRedaction.redact('[boot] q=1 page=2 sort=title'),
        '[boot] q=1 page=2 sort=title',
      );
      expect(
        LogRedaction.redact('https://x.example/v?limit=12&page=3'),
        'https://x.example/v?limit=12&page=3',
      );
    });
  });
}
