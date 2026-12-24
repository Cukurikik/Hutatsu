import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/anilist/anilist_title.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';

// S103 jarum103: judul AniList spasi-saja bukan judul sah yang
// menutupi fallback, spasi tepi judul sah dikanonikkan trim —
// pola trackerEntryTitleText S97/S102 di satu definisi anilist_title.
void main() {
  test('romaji spasi-saja jatuh ke english sah, bukan judul kosong', () {
    const m = {'romaji': '   ', 'english': 'Attack on Titan'};
    expect(aniListTitle(m, TitleLanguage.romaji), 'Attack on Titan');
  });

  test('spasi tepi dikanonikkan; semua spasi-saja jadi null', () {
    const m = {'english': '  Attack on Titan  '};
    expect(aniListTitle(m, TitleLanguage.english), 'Attack on Titan');
    const blank = {'romaji': ' ', 'english': '\t', 'native': '  '};
    expect(aniListTitle(blank, TitleLanguage.romaji), isNull);
  });

  test('alt spasi-saja dilewati dan alt sah ter-trim != shown', () {
    const m = {'romaji': '   ', 'english': '  Attack on Titan  '};
    expect(aniListAltTitle(m, '進撃の巨人'), 'Attack on Titan');
    const same = {'romaji': '  Yuru Camp  ', 'english': 'Laid-Back Camp'};
    expect(aniListAltTitle(same, 'Yuru Camp'), 'Laid-Back Camp');
  });

  test('non-String tetap fallback, tidak di-stringify', () {
    const m = {'romaji': 123, 'english': 'Yuru Camp'};
    expect(aniListTitle(m, TitleLanguage.romaji), 'Yuru Camp');
    expect(aniListAltTitle(m, 'Yuru Camp'), isNull);
  });
}
