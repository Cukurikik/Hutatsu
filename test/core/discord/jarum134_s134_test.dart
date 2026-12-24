import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';

void main() {
  group('jarum134 discordSourceLine baris blank tidak lolos', () {
    test('sumber title judul kosong/whitespace jatuh ke appText', () {
      for (final bad in ['', '   ', '\t\n']) {
        expect(
          discordSourceLine('title',
              title: bad, episode: 'Episode 4', appText: 'Hutatsu'),
          'Hutatsu',
          reason: 'title=${bad.codeUnits}',
        );
      }
    });

    test('sumber episode whitespace jatuh ke judul, judul blank ke appText',
        () {
      expect(
        discordSourceLine('episode',
            title: 'Frieren', episode: '   ', appText: 'Hutatsu'),
        'Frieren',
      );
      expect(
        discordSourceLine('episode',
            title: '  ', episode: '', appText: 'on Hutatsu'),
        'on Hutatsu',
      );
    });

    test('nilai sah utuh', () {
      expect(
        discordSourceLine('title',
            title: 'Frieren', episode: 'Episode 4', appText: 'Hutatsu'),
        'Frieren',
      );
      expect(
        discordSourceLine('episode',
            title: 'Frieren', episode: 'Episode 4', appText: 'Hutatsu'),
        'Episode 4',
      );
      expect(
        discordSourceLine('app',
            title: '', episode: '', appText: 'on Hutatsu'),
        'on Hutatsu',
      );
    });
  });
}
