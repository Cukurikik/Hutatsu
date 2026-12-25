import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/tv/watch_next_channel.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

HistoryEntry _entry(double? episode) => HistoryEntry(
  sourceId: SourceId('src-a'),
  showId: ShowId('show-1'),
  showTitle: 'Clean Show',
  showUrl: ShowUrl('https://example.com/show-1'),
  category: 'anime',
  episodeId: EpisodeId('ep-1'),
  episodeNumber: episode,
  episodeUrl: EpisodeUrl('https://example.com/show-1/ep'),
  position: const Duration(minutes: 5),
  duration: const Duration(minutes: 24),
  updatedAt: 1000,
);

// Persis label produksi injector WatchNextService: truncate()
// melempar untuk NaN/Infinity, jadi builder tidak boleh
// meneruskan nomor non-finite ke label maupun payload native.
String _prodLabel(double? number) => number == null
    ? 'Episode'
    : 'Episode ${number == number.truncate() ? '${number.toInt()}' : '$number'}';

WatchNextProgram _program(double? episode) => buildWatchNextPlan(
  [_entry(episode)],
  gate: const WatchNextGate(identityLoaded: true, incognito: false),
  episodeLabel: _prodLabel,
).programs.single;

void main() {
  group('watch next non-finite episodeNumber siklus264', () {
    test('non-finite number is unnumbered, never throws', () {
      for (final episode in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final program = _program(episode);
        expect(program.episodeTitle, 'Episode', reason: '$episode');
        expect(program.episodeNumber, isNull, reason: '$episode');
        expect(
          program.toPayload().containsKey('episodeNumber'),
          isFalse,
          reason: '$episode',
        );
      }
    });

    test('finite and null numbers keep their exact program', () {
      final fractional = _program(4.5);
      expect(fractional.episodeTitle, 'Episode 4.5');
      expect(fractional.episodeNumber, 4.5);
      expect(fractional.toPayload()['episodeNumber'], 4.5);

      final whole = _program(4);
      expect(whole.episodeTitle, 'Episode 4');
      expect(whole.episodeNumber, 4);
      expect(whole.toPayload()['episodeNumber'], 4.0);

      final unnumbered = _program(null);
      expect(unnumbered.episodeTitle, 'Episode');
      expect(unnumbered.episodeNumber, isNull);
      expect(unnumbered.toPayload().containsKey('episodeNumber'), isFalse);
    });
  });
}
