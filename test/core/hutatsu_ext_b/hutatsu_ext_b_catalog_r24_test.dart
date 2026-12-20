// R24 karakterisasi katalog klaster B: hutatsuExtBById,
// activationHeld/directStreamProven, dan validateCatalog
// khusus B (mekanisme kosong) yang belum dipin test lama
// selain katalog nyata + satu entri rusak.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext_b/hutatsu_ext_b_catalog.dart';

HutatsuExtBSite _site({
  String id = 'situs-a',
  List<String> baseUrls = const ['https://a.example.com'],
  List<HutatsuExtBMechanism>? mechanisms,
  HutatsuExtBValidation validation = HutatsuExtBValidation.proven,
}) {
  final base = hutatsuExtBCatalog.first;
  return HutatsuExtBSite(
    id: id,
    name: 'Situs A',
    baseUrls: baseUrls,
    category: base.category,
    languages: const ['id'],
    mechanisms: mechanisms ?? base.mechanisms,
    subtitleMode: base.subtitleMode,
    validation: validation,
    difficulty: base.difficulty,
    nsfw: HutatsuExtBNsfw.unassessed,
  );
}

void main() {
  test('byId finds catalog entries and returns null for strangers', () {
    for (final site in hutatsuExtBCatalog) {
      expect(hutatsuExtBById(site.id), same(site), reason: site.id);
    }
    expect(hutatsuExtBById('tidak-ada-situs-ini'), isNull);
    expect(hutatsuExtBById(''), isNull);
  });

  test('held/proven flags follow validation state exactly', () {
    final proven = _site();
    expect(proven.activationHeld, isFalse);
    expect(proven.directStreamProven, isTrue);

    final held = _site(validation: HutatsuExtBValidation.sourceUnproven);
    expect(held.activationHeld, isTrue);
    expect(held.directStreamProven, isFalse);
    expect(held.subtitleConfirmed, isFalse,
        reason: 'subtitle tidak pernah diklaim terkonfirmasi');
  });

  test('validateCatalog reports empty mechanisms (B-specific)', () {
    final problems = hutatsuExtBValidateCatalog([
      _site(mechanisms: const []),
    ]);
    expect(problems, ['tanpa mekanisme: situs-a']);
  });

  test('validateCatalog reports duplicate id and shared host', () {
    final problems = hutatsuExtBValidateCatalog([
      _site(),
      _site(baseUrls: const ['https://a.example.com/']),
    ]);
    expect(problems, contains('id duplikat: situs-a'));
    expect(problems, contains('host dipakai dua entri: a.example.com'));
  });

  test('clean synthetic catalog validates empty', () {
    expect(
      hutatsuExtBValidateCatalog([
        _site(),
        _site(id: 'situs-b', baseUrls: const ['https://b.example.com']),
      ]),
      isEmpty,
    );
  });
}
