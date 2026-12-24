import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('jarum126 payload name/details/state/large_text dicap 128', () {
    final json = DiscordActivity(
      name: 'n' * 200,
      type: 3,
      details: 'd' * 200,
      state: 's' * 200,
      largeText: 'l' * 200,
      smallText: 'x' * 200,
    ).toJson(AppId('app'));
    expect(json['name'], '${'n' * 127}…');
    expect(json['details'], '${'d' * 127}…');
    expect(json['state'], '${'s' * 127}…');
    final assets = json['assets'] as Map<String, dynamic>;
    expect(assets['large_text'], '${'l' * 127}…');
    expect(assets['small_text'], '${'x' * 127}…');
  });

  test('jarum126 cap payload tidak memotong pasangan surrogate', () {
    final json = DiscordActivity(
      name: '${'a' * 126}😀${'b' * 10}',
      type: 3,
    ).toJson(AppId('app'));
    expect(json['name'], '${'a' * 126}…');
  });

  test('jarum126 field pendek dan tepat 128 utuh', () {
    final json = DiscordActivity(
      name: 'Frieren',
      type: 3,
      details: 'd' * 128,
      state: 'on Hutatsu',
    ).toJson(AppId('app'));
    expect(json['name'], 'Frieren');
    expect(json['details'], 'd' * 128);
    expect(json['state'], 'on Hutatsu');
  });
}
