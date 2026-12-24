import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('jarum127 label tombol presence dicap 32', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'b' * 100, url: WebUrl('https://hutatsu.vercel.app/open')),
      ],
    ).toJson(AppId('app'));
    expect(json['buttons'], ['${'b' * 31}…']);
  });

  test('jarum127 cap label tombol tidak memotong pasangan surrogate', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (
          label: '${'a' * 30}😀${'b' * 10}',
          url: WebUrl('https://hutatsu.vercel.app/open')
        ),
      ],
    ).toJson(AppId('app'));
    expect(json['buttons'], ['${'a' * 30}…']);
  });

  test('jarum127 label pendek dan tepat 32 utuh', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'Open in Hutatsu', url: WebUrl('https://hutatsu.vercel.app')),
        (label: 'c' * 32, url: WebUrl('https://hutatsu.vercel.app')),
      ],
    ).toJson(AppId('app'));
    expect(json['buttons'], ['Open in Hutatsu', 'c' * 32]);
  });
}
