import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('jarum131 tombol ber-url kosong/whitespace dihilangkan, presence tetap',
      () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'Open in Hutatsu', url: WebUrl('')),
        (label: 'Singkat', url: WebUrl('   ')),
      ],
    ).toJson(AppId('app'));
    expect(json.containsKey('buttons'), isFalse);
    expect(json.containsKey('metadata'), isFalse);
    expect(json['name'], 'Frieren');
  });

  test('jarum131 tombol ketiga dst tidak terkirim, dua pertama sah utuh', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'Satu', url: WebUrl('https://x/1')),
        (label: 'Dua', url: WebUrl('https://x/2')),
        (label: 'Tiga', url: WebUrl('https://x/3')),
      ],
    ).toJson(AppId('app'));
    expect(json['buttons'], ['Satu', 'Dua']);
    expect((json['metadata'] as Map)['button_urls'],
        ['https://x/1', 'https://x/2']);
  });

  test('jarum131 tombol rusak tidak memakan slot dua tombol sah', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      buttons: [
        (label: 'Rusak', url: WebUrl('')),
        (label: 'Satu', url: WebUrl('https://x/1')),
        (label: 'Dua', url: WebUrl('https://x/2')),
      ],
    ).toJson(AppId('app'));
    expect(json['buttons'], ['Satu', 'Dua']);
    expect((json['metadata'] as Map)['button_urls'],
        ['https://x/1', 'https://x/2']);
  });
}
