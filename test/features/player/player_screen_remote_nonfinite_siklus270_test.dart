import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/player/player_screen_remote.dart';

// Siklus270: Episode.number non-finite must not kill the
// phone-remote state. ScreenRemotePlayer.psEpisodeLabel
// called number?.toInt(), which throws Unsupported
// operation for Infinity/-Infinity/NaN, and state()
// builds the whole episode list through it, so one bad
// number kills the remote panel. Non-finite is treated
// like a null number (index fallback); finite/null
// unchanged.
void main() {
  Episode ep(double? number) => Episode(
        id: EntityId('ep-1'),
        title: 'The Battle',
        number: number,
        url: WebUrl('https://example.com/ep-1'),
      );

  test('non-finite number falls back to index label', () {
    for (final n in [double.infinity, double.negativeInfinity, double.nan]) {
      expect(
        ScreenRemotePlayer.psEpisodeLabel(ep(n), 2),
        'Episode 3 · The Battle',
        reason: 'number=$n',
      );
    }
  });

  test('finite and null numbers keep exact labels', () {
    expect(ScreenRemotePlayer.psEpisodeLabel(ep(7.5), 2),
        'Episode 7 · The Battle');
    expect(ScreenRemotePlayer.psEpisodeLabel(ep(7), 2),
        'Episode 7 · The Battle');
    expect(ScreenRemotePlayer.psEpisodeLabel(ep(null), 2),
        'Episode 3 · The Battle');
    expect(ScreenRemotePlayer.psEpisodeLabel(ep(1), 0),
        'Episode 1 · The Battle');
  });
}
