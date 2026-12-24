import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';

void main() {
  final now = DateTime.fromMillisecondsSinceEpoch(1_700_000_000_000);

  test('jarum130 position lewat duration: end tidak di masa lalu', () {
    final ts = discordPlaybackTimestamps(
      position: const Duration(minutes: 30),
      duration: const Duration(minutes: 24),
      playing: true,
      now: now,
    );
    expect(ts.endMs, now.millisecondsSinceEpoch);
    expect(ts.startMs, now.millisecondsSinceEpoch - 24 * 60 * 1000);
  });

  test('jarum130 position absurd: start negatif tidak terkirim', () {
    final ts = discordPlaybackTimestamps(
      position: const Duration(days: 36500),
      duration: Duration.zero,
      playing: true,
      now: now,
    );
    expect(ts.startMs, isNull);
    expect(ts.endMs, isNull);
  });

  test('jarum130 nilai sah utuh', () {
    final ts = discordPlaybackTimestamps(
      position: const Duration(minutes: 5),
      duration: const Duration(minutes: 24),
      playing: true,
      now: now,
    );
    expect(ts.startMs, now.millisecondsSinceEpoch - 5 * 60 * 1000);
    expect(ts.endMs, ts.startMs! + 24 * 60 * 1000);
  });
}
