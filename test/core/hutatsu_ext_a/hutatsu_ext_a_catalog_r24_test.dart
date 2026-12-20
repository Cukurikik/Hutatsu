// R24 karakterisasi hutatsuExtAValidateCatalog +
// hutatsuExtAById: test lama hanya memin katalog nyata
// bersih. Di sini dipin deteksi katalog rusak: id duplikat/
// bukan slug, nama/bahasa rusak, tanpa baseURL, baseURL
// non-kanonik/blacklist, host dipakai dua entri.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext_a/hutatsu_ext_a_catalog.dart';

HutatsuExtASite _site({
  String id = 'situs-a',
  String name = 'Situs A',
  List<String> baseUrls = const ['https://a.example.com'],
  List<String> languages = const ['id'],
}) {
  final base = hutatsuExtACatalog.first;
  return HutatsuExtASite(
    id: id,
    name: name,
    baseUrls: baseUrls,
    category: base.category,
    languages: languages,
    mechanisms: base.mechanisms,
    subtitleMode: base.subtitleMode,
    validation: base.validation,
    difficulty: base.difficulty,
  );
}

void main() {
  test('a clean synthetic catalog validates empty', () {
    expect(
      hutatsuExtAValidateCatalog([
        _site(),
        _site(
          id: 'situs-b',
          name: 'Situs B',
          baseUrls: const ['https://b.example.com/'],
        ),
      ]),
      isEmpty,
    );
  });

  test('duplicate and non-slug ids are reported', () {
    final problems = hutatsuExtAValidateCatalog([
      _site(),
      _site(baseUrls: const ['https://b.example.com']),
      _site(id: 'Bukan Slug!', baseUrls: const ['https://c.example.com']),
    ]);
    expect(problems, contains('id duplikat: situs-a'));
    expect(problems, contains('id bukan slug: Bukan Slug!'));
  });

  test('broken name, languages and missing baseURL are reported', () {
    final problems = hutatsuExtAValidateCatalog([
      _site(name: '  ', languages: const [], baseUrls: const []),
      _site(
        id: 'situs-b',
        languages: const ['ind', 'id', 'id'],
        baseUrls: const ['https://b.example.com'],
      ),
    ]);
    expect(problems, contains('nama rusak: situs-a'));
    expect(problems, contains('bahasa rusak: situs-a'));
    expect(problems, contains('tanpa baseURL: situs-a'));
    expect(problems, contains('bahasa rusak: situs-b'));
  });

  test('non-https, blacklist and shared-host baseURLs are reported', () {
    final problems = hutatsuExtAValidateCatalog([
      _site(baseUrls: const ['http://a.example.com']),
      _site(
        id: 'situs-b',
        baseUrls: const ['https://x.animeindo.cloud'],
      ),
      _site(id: 'situs-c', baseUrls: const ['https://shared.example.com']),
      _site(id: 'situs-d', baseUrls: const ['https://shared.example.com/']),
    ]);
    expect(
      problems.any((p) => p.startsWith('baseURL bukan https bersih')),
      isTrue,
    );
    expect(problems.any((p) => p.startsWith('baseURL blacklist')), isTrue);
    expect(
      problems,
      contains('host dipakai dua entri: shared.example.com'),
    );
  });

  test('byId finds catalog entries and returns null for strangers', () {
    final first = hutatsuExtACatalog.first;
    expect(hutatsuExtAById(first.id), same(first));
    expect(hutatsuExtAById('tidak-ada-situs-ini'), isNull);
    expect(hutatsuExtAById(''), isNull);
  });
}
