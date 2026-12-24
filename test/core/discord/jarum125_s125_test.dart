import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  Episode ep(String title) =>
      Episode(id: EntityId('1'), title: title, url: WebUrl('u'));

  test('jarum125 truncasi tidak memotong pasangan surrogate emoji', () {
    final label = discordEpisodeLabel(ep('${'a' * 126}😀${'b' * 10}'));
    expect(label, '${'a' * 126}…');
    expect(label!.length, 127);
  });

  test('jarum125 emoji utuh di dalam batas tetap utuh', () {
    final label = discordEpisodeLabel(ep('${'a' * 125}😀${'b' * 10}'));
    expect(label, '${'a' * 125}😀…');
  });

  test('jarum125 truncasi ascii biasa utuh 127+ellipsis', () {
    expect(discordEpisodeLabel(ep('a' * 200)), '${'a' * 127}…');
    expect(discordEpisodeLabel(ep('Movie')), 'Movie');
  });
}
