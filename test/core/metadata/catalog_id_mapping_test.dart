import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';

CatalogIdentity id(
  String title, {
  int? year,
  CatalogMediaType type = CatalogMediaType.anime,
  CatalogAdultStatus adult = CatalogAdultStatus.safe,
  Set<CatalogRef> refs = const {},
  List<String> aliases = const [],
}) => CatalogIdentity(
  title: title,
  year: year,
  mediaType: type,
  adultStatus: adult,
  refs: refs,
  aliases: aliases,
);

CatalogRef ref(CatalogKind kind, Object raw) =>
    CatalogRef.tryParse(kind, raw)!;

const adultGate = CatalogGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);
const kidsGate = CatalogGateContext(
  identityLoaded: true,
  isKids: true,
  isIncognito: false,
);

void main() {
  const mapper = CatalogIdMapper();

  group('CatalogRef.tryParse', () {
    test('menerima int dan string digit positif', () {
      expect(ref(CatalogKind.tmdb, 123).key, 'tmdb:123');
      expect(ref(CatalogKind.mal, ' 456 ').key, 'mal:456');
      expect(ref(CatalogKind.kitsu, '789').key, 'kitsu:789');
    });

    test('menolak nol, negatif, desimal, huruf, nol di depan', () {
      for (final raw in [0, -1, '0', '0123', '12a', '1.5', 1.5, null, true]) {
        expect(
          CatalogRef.tryParse(CatalogKind.tmdb, raw),
          isNull,
          reason: '$raw',
        );
      }
    });

    test('hanya tiga katalog yang ada', () {
      expect(CatalogKind.values.map((k) => k.name), [
        'tmdb',
        'mal',
        'kitsu',
      ]);
    });
  });

  group('normalizeTitle', () {
    test('melipat diakritik, tanda baca, artikel', () {
      expect(
        CatalogIdMapper.normalizeTitle('The Café: Part-II!'),
        'cafe part ii',
      );
    });

    test('tidak membuang penanda musim', () {
      expect(
        CatalogIdMapper.normalizeTitle('Judul Season 2'),
        isNot(CatalogIdMapper.normalizeTitle('Judul Season 3')),
      );
    });
  });

  group('resolve confident', () {
    test('ID katalog sama + judul cocok = tayang', () {
      final source = id(
        'Contoh Anime',
        year: 2020,
        refs: {ref(CatalogKind.mal, 10)},
      );
      final candidate = id(
        'Contoh Anime',
        year: 2020,
        refs: {ref(CatalogKind.mal, 10), ref(CatalogKind.kitsu, 99)},
      );
      final d = mapper.resolve(source, [candidate], gate: adultGate);
      expect(d.status, CatalogMappingStatus.confident);
      expect(d.playable, isTrue);
      expect(d.confidence, greaterThanOrEqualTo(0.85));
    });

    test('lintas katalog judul persis + tahun + jenis sama = tayang', () {
      final source = id(
        'Contoh Anime',
        year: 2020,
        refs: {ref(CatalogKind.mal, 10)},
      );
      final candidate = id(
        'Contoh Anime',
        year: 2020,
        refs: {ref(CatalogKind.kitsu, 99)},
      );
      final d = mapper.resolve(source, [candidate], gate: adultGate);
      expect(d.playable, isTrue);
    });

    test('alias judul cocok dihitung', () {
      final source = id('Judul Asli', year: 2021);
      final candidate = id(
        'Judul Lain',
        year: 2021,
        aliases: ['Judul Asli'],
      );
      expect(mapper.resolve(source, [candidate], gate: adultGate).playable,
          isTrue);
    });
  });

  group('anti-salah-tayang: tidak yakin = tidak tayang', () {
    test('judul persis tanpa tahun tidak cukup', () {
      final d = mapper.resolve(
        id('Contoh Anime'),
        [id('Contoh Anime')],
        gate: adultGate,
      );
      expect(d.status, CatalogMappingStatus.uncertain);
      expect(d.playable, isFalse);
      expect(d.candidate, isNotNull);
    });

    test('dua kandidat sama mirip = ambigu, tidak tayang', () {
      final source = id('Contoh Anime', year: 2020);
      final d = mapper.resolve(
        source,
        [id('Contoh Anime', year: 2020), id('Contoh Anime', year: 2020)],
        gate: adultGate,
      );
      expect(d.status, CatalogMappingStatus.uncertain);
      expect(d.playable, isFalse);
      expect(d.reasons.join(' '), contains('ambigu'));
    });

    test('judul berbeda jauh = ditolak', () {
      final d = mapper.resolve(
        id('Contoh Anime', year: 2020),
        [id('Karya Lain Sekali', year: 2020)],
        gate: adultGate,
      );
      expect(d.status, CatalogMappingStatus.rejected);
      expect(d.playable, isFalse);
      expect(d.candidate, isNull);
    });

    test('remake tahun jauh berjudul sama = konflik keras', () {
      final d = mapper.resolve(
        id('Contoh', year: 1990, type: CatalogMediaType.movie),
        [id('Contoh', year: 2024, type: CatalogMediaType.movie)],
        gate: adultGate,
      );
      expect(d.playable, isFalse);
      expect(d.status, CatalogMappingStatus.rejected);
    });

    test('film vs serial berjudul sama tahun sama = konflik', () {
      final d = mapper.resolve(
        id('Contoh', year: 2020, type: CatalogMediaType.movie),
        [id('Contoh', year: 2020, type: CatalogMediaType.series)],
        gate: adultGate,
      );
      expect(d.playable, isFalse);
    });

    test('manga vs anime berjudul sama = konflik', () {
      final d = mapper.resolve(
        id('Contoh', year: 2020, type: CatalogMediaType.manga),
        [id('Contoh', year: 2020)],
        gate: adultGate,
      );
      expect(d.playable, isFalse);
    });

    test('ID sama tetapi judul bertentangan tidak dipercaya', () {
      final source = id(
        'Contoh Anime',
        year: 2020,
        refs: {ref(CatalogKind.tmdb, 5)},
      );
      final candidate = id(
        'Berita Pagi Hari Ini',
        year: 2020,
        type: CatalogMediaType.series,
        refs: {ref(CatalogKind.tmdb, 5)},
      );
      final d = mapper.resolve(source, [candidate], gate: adultGate);
      expect(d.playable, isFalse);
      expect(d.status, CatalogMappingStatus.rejected);
    });

    test('musim berbeda tidak dianggap sama', () {
      final d = mapper.resolve(
        id('Contoh Season 2', year: 2022),
        [id('Contoh Season 3', year: 2022)],
        gate: adultGate,
      );
      expect(d.playable, isFalse);
    });

    test('tanpa kandidat = ditolak jujur', () {
      final d = mapper.resolve(id('Contoh', year: 2020), [], gate: adultGate);
      expect(d.status, CatalogMappingStatus.rejected);
      expect(d.playable, isFalse);
    });
  });

  group('gate fail-closed', () {
    test('konteks bawaan tertutup total', () {
      const gate = CatalogGateContext();
      expect(gate.allows(CatalogAdultStatus.safe), isFalse);
      expect(gate.allows(CatalogAdultStatus.adult), isFalse);
      expect(gate.allows(CatalogAdultStatus.unknown), isFalse);
    });

    test('identitas belum termuat memblokir', () {
      const gate = CatalogGateContext(
        isKids: false,
        isIncognito: false,
        adultToggle18: true,
      );
      final d = mapper.resolve(
        id('Contoh', year: 2020),
        [id('Contoh', year: 2020)],
        gate: gate,
      );
      expect(d.status, CatalogMappingStatus.blocked);
      expect(d.blockReason, CatalogBlockReason.identityNotLoaded);
      expect(d.playable, isFalse);
    });

    test('incognito memblokir', () {
      const gate = CatalogGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: true,
        adultToggle18: true,
      );
      final d = mapper.resolve(
        id('Contoh', year: 2020),
        [id('Contoh', year: 2020)],
        gate: gate,
      );
      expect(d.status, CatalogMappingStatus.blocked);
      expect(d.blockReason, CatalogBlockReason.incognito);
    });

    test('Kids: kandidat dewasa dan tidak diketahui terblokir', () {
      for (final status in [
        CatalogAdultStatus.adult,
        CatalogAdultStatus.unknown,
      ]) {
        final d = mapper.resolve(
          id('Contoh', year: 2020),
          [id('Contoh', year: 2020, adult: status)],
          gate: kidsGate,
        );
        expect(d.playable, isFalse, reason: '$status');
        expect(d.status, CatalogMappingStatus.blocked);
      }
    });

    test('Kids: kandidat terbukti aman boleh tayang', () {
      final d = mapper.resolve(
        id('Contoh', year: 2020),
        [id('Contoh', year: 2020)],
        gate: kidsGate,
      );
      expect(d.playable, isTrue);
    });

    test('dewasa tanpa toggle 18+ : entri tidak diketahui terblokir', () {
      const gate = CatalogGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
      );
      final d = mapper.resolve(
        id('Contoh', year: 2020, adult: CatalogAdultStatus.unknown),
        [id('Contoh', year: 2020, adult: CatalogAdultStatus.unknown)],
        gate: gate,
      );
      expect(d.status, CatalogMappingStatus.blocked);
      expect(d.blockReason, CatalogBlockReason.adultToggleOff);
    });
  });

  group('review adversarial', () {
    test('kandidat terblokir yang padanan sebenarnya mencegah tayang', () {
      final d = mapper.resolve(
        id('Contoh', year: 2020),
        [
          id('Contoh', year: 2020, adult: CatalogAdultStatus.adult),
          id('Contoh', year: 2020),
        ],
        gate: kidsGate,
      );
      expect(d.playable, isFalse);
      expect(d.status, CatalogMappingStatus.blocked);
      expect(d.candidate, isNull);
    });

    test('anime vs film animasi lintas katalog bukan konflik', () {
      final d = mapper.resolve(
        id('Contoh', year: 2020),
        [id('Contoh', year: 2020, type: CatalogMediaType.movie)],
        gate: adultGate,
      );
      expect(d.playable, isTrue);
    });
  });
}
