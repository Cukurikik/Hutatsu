import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('jarum128 tombol ber-url lebih 512 dihilangkan, presence tetap', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'Open in Hutatsu', url: WebUrl('https://x/${'a' * 600}')),
      ],
    ).toJson(AppId('app'));
    expect(json.containsKey('buttons'), isFalse);
    expect(json.containsKey('metadata'), isFalse);
    expect(json['name'], 'Frieren');
  });

  test('jarum128 campuran hanya tombol url sah yang tersisa sejajar', () {
    final ok = 'https://x/${'a' * 500}';
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'Panjang', url: WebUrl('https://x/${'b' * 600}')),
        (label: 'Open in Hutatsu', url: WebUrl(ok)),
      ],
    ).toJson(AppId('app'));
    expect(json['buttons'], ['Open in Hutatsu']);
    expect((json['metadata'] as Map)['button_urls'], [ok]);
  });

  test('jarum128 url tepat 512 dan pendek utuh', () {
    final exact = 'https://x/${'a' * 502}';
    expect(exact.length, 512);
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'Open in Hutatsu', url: WebUrl(exact)),
        (label: 'Singkat', url: WebUrl('https://hutatsu.vercel.app')),
      ],
    ).toJson(AppId('app'));
    expect(json['buttons'], ['Open in Hutatsu', 'Singkat']);
    expect((json['metadata'] as Map)['button_urls'],
        [exact, 'https://hutatsu.vercel.app']);
  });
}
