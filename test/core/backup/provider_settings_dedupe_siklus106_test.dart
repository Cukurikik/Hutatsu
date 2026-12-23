import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus106 jarum105: blok reader provider_settings
// Box<num>/Box<Object> siklus103 terduplikasi persis dua
// kali di _readProviderSettingsRaw (komentar + dua entri
// _readSettingsScalarBox<num>/<Object>) — duplikasi mati
// yang mengundang drift: ubah satu blok, blok kembar
// tertinggal. Satu definisi saja; perilaku reader
// num/Object sendiri dipin test siklus103 yang utuh.
void main() {
  test('siklus106 reader num/Object provider_settings satu definisi', () {
    final src =
        File('lib/core/backup/sources_backup.dart').readAsStringSync();
    expect('_readSettingsScalarBox<num>,'.allMatches(src), hasLength(1));
    expect('_readSettingsScalarBox<Object>,'.allMatches(src), hasLength(1));
    expect(
      'box provider_settings terbuka\n      // Box<num>/Box<Object>'
          .allMatches(src),
      hasLength(1),
    );
  });
}
