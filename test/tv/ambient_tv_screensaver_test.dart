// T10 ambient TV: night schedule + safe-artwork pool gate.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/home_screen_tv.dart';

MediaItem _item(
  String title, {
  bool isAdult = false,
  List<String> genres = const ['Action'],
  String sourceId = 'zm',
  String? englishTitle,
  String? savedFrom,
}) => MediaItem(
  id: EntityId(title),
  title: title,
  englishTitle: englishTitle,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  genres: genres,
  isAdult: isAdult,
  savedFrom: savedFrom,
);

List<String> _titles(List<MediaItem> items) => [
  for (final item in items) item.title,
];

void main() {
  group('T10 night schedule', () {
    test('night window wraps midnight 22:00-07:00', () {
      expect(tvScreensaverIsNight(DateTime(2026, 12, 20, 21, 59)), isFalse);
      expect(tvScreensaverIsNight(DateTime(2026, 12, 20, 22)), isTrue);
      expect(tvScreensaverIsNight(DateTime(2026, 12, 20, 23, 59)), isTrue);
      expect(tvScreensaverIsNight(DateTime(2026, 12, 21, 0, 30)), isTrue);
      expect(tvScreensaverIsNight(DateTime(2026, 12, 21, 6, 59)), isTrue);
      expect(tvScreensaverIsNight(DateTime(2026, 12, 21, 7)), isFalse);
      expect(tvScreensaverIsNight(DateTime(2026, 12, 21, 12)), isFalse);
    });

    test('night starts sooner, holds longer, dims; day does not', () {
      final day = DateTime(2026, 12, 20, 12);
      final night = DateTime(2026, 12, 20, 23);
      expect(tvScreensaverIdleAfter(day), kTvScreensaverAfter);
      expect(tvScreensaverIdleAfter(night), kTvScreensaverNightAfter);
      expect(
        tvScreensaverIdleAfter(night),
        lessThan(tvScreensaverIdleAfter(day)),
      );
      expect(tvScreensaverSlideFor(day), kTvScreensaverSlide);
      expect(tvScreensaverSlideFor(night), kTvScreensaverNightSlide);
      expect(tvScreensaverDimAlpha(day), 0);
      expect(tvScreensaverDimAlpha(night), kTvScreensaverNightDimAlpha);
    });

    test('clock text is zero-padded 24h', () {
      expect(tvScreensaverClockText(DateTime(2026, 1, 1, 3, 5)), '03:05');
      expect(tvScreensaverClockText(DateTime(2026, 1, 1, 23, 59)), '23:59');
      expect(tvScreensaverClockText(DateTime(2026, 1, 1)), '00:00');
    });
  });

  group('T10 safe artwork pool', () {
    final sections = [
      HomeSection(
        title: 'Trending',
        items: [
          _item('Safe'),
          _item('Flagged', isAdult: true),
          _item('GenreMarked', genres: const ['Hentai']),
          _item('CompoundGenre', genres: const ['AdultAnimation']),
          _item('Sex Education'),
          _item('AliasMarked', englishTitle: 'Hentai Nights'),
          _item('NsfwSource', sourceId: 'bad-source'),
          _item('SavedFromNsfw', savedFrom: 'bad-source'),
          _item('Young Adult Tale', genres: const ['Young Adult']),
        ],
      ),
    ];

    test('adult markers never reach ambient, adult profile included', () {
      final pool = tvScreensaverPoolFor(
        sections,
        nsfwSourceIds: {SourceId('bad-source')},
      );
      expect(_titles(pool), ['Safe', 'Young Adult Tale']);
    });

    test('kids pool is proven-safe only: genre data required, no Ecchi', () {
      final kidsSections = [
        HomeSection(
          title: 'Trending',
          items: [
            _item('ProvenSafe'),
            _item('NoGenres', genres: const []),
            _item('EcchiPick', genres: const ['Ecchi', 'Comedy']),
          ],
        ),
      ];
      expect(
        _titles(tvScreensaverPoolFor(kidsSections, isKids: true)),
        ['ProvenSafe'],
      );
      // The same titles are fine for a non-Kids profile: Ecchi is a
      // non-adult genre and missing genre data is not a marker.
      expect(_titles(tvScreensaverPoolFor(kidsSections)), [
        'ProvenSafe',
        'NoGenres',
        'EcchiPick',
      ]);
    });

    test('dedupe across sections keeps first occurrence', () {
      final dupes = [
        HomeSection(title: 'A', items: [_item('Safe'), _item('Other')]),
        HomeSection(title: 'B', items: [_item('Safe')]),
      ];
      expect(_titles(tvScreensaverPoolFor(dupes)), ['Safe', 'Other']);
    });
  });
}
