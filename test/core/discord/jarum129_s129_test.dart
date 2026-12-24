import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('jarum129 field presence kosong/whitespace tidak terkirim', () {
    final json = DiscordActivity(
      name: '   ',
      type: 3,
      details: '',
      state: '  ',
      largeImage: ImageUrl(''),
      largeText: ' ',
      smallImage: ImageUrl('  '),
      smallText: '',
      buttons: [(label: '  ', url: WebUrl('https://x/open'))],
    ).toJson(AppId('app'));
    expect(json['name'], 'Hutatsu');
    expect(json.containsKey('details'), isFalse);
    expect(json.containsKey('state'), isFalse);
    expect(json.containsKey('assets'), isFalse);
    expect(json.containsKey('buttons'), isFalse);
    expect(json.containsKey('metadata'), isFalse);
  });

  test('jarum129 asset key lebih 256 dihilangkan, presence tetap', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      largeImage: ImageUrl('mp:external/${'a' * 300}'),
      largeText: 'Frieren',
      smallImage: ImageUrl('mp:external/logo'),
    ).toJson(AppId('app'));
    final assets = json['assets'] as Map;
    expect(assets.containsKey('large_image'), isFalse);
    expect(assets['large_text'], 'Frieren');
    expect(assets['small_image'], 'mp:external/logo');
    expect(json['name'], 'Frieren');
  });

  test('jarum129 nilai sah dan asset tepat 256 utuh', () {
    final exact = 'mp:${'a' * 253}';
    expect(exact.length, 256);
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      details: 'Episode 1',
      state: 'on Hutatsu',
      largeImage: ImageUrl(exact),
      largeText: 'Frieren',
      buttons: [(label: 'Open in Hutatsu', url: WebUrl('https://x/open'))],
    ).toJson(AppId('app'));
    expect(json['name'], 'Frieren');
    expect(json['details'], 'Episode 1');
    expect(json['state'], 'on Hutatsu');
    expect((json['assets'] as Map)['large_image'], exact);
    expect(json['buttons'], ['Open in Hutatsu']);
    expect((json['metadata'] as Map)['button_urls'], ['https://x/open']);
  });
}
