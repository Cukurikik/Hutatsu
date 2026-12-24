import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('jarum132 start negatif/nol: timestamps diomit, presence tetap', () {
    for (final start in [-5, 0]) {
      final json = DiscordActivity(
        name: 'Frieren',
        type: 3,
        startMs: start,
        endMs: 1000,
      ).toJson(AppId('app'));
      expect(json.containsKey('timestamps'), isFalse, reason: 'start=$start');
      expect(json['name'], 'Frieren');
    }
  });

  test('jarum132 end nol/negatif sendirian tidak terkirim', () {
    for (final end in [0, -5]) {
      final json = DiscordActivity(
        name: 'Frieren',
        type: 3,
        endMs: end,
      ).toJson(AppId('app'));
      expect(json.containsKey('timestamps'), isFalse, reason: 'end=$end');
      expect(json['name'], 'Frieren');
    }
  });

  test('jarum132 timestamps sah utuh, start-only utuh', () {
    final bar = const DiscordActivity(
      name: 'Frieren',
      type: 3,
      startMs: 1000,
      endMs: 2000,
    ).toJson(AppId('app'));
    expect(bar['timestamps'], {'start': 1000, 'end': 2000});
    final elapsed = const DiscordActivity(
      name: 'Frieren',
      type: 3,
      startMs: 1000,
    ).toJson(AppId('app'));
    expect(elapsed['timestamps'], {'start': 1000});
  });
}
