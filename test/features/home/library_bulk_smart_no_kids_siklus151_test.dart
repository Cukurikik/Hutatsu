import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/home/library_bulk_smart.dart';

void main() {
  test('siklus151 library bulk gate has no Kids leg', () {
    final src = File(
      'lib/features/home/library_bulk_smart.dart',
    ).readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
  });

  test('siklus151 identity incognito fail-closed utuh', () {
    expect(
      libraryBulkGateOpen(identityLoaded: true, incognito: false),
      isTrue,
    );
    expect(
      libraryBulkGateOpen(identityLoaded: false, incognito: false),
      isFalse,
    );
    expect(
      libraryBulkGateOpen(identityLoaded: true, incognito: true),
      isFalse,
    );
    expect(
      libraryBulkGateOpen(identityLoaded: false, incognito: true),
      isFalse,
    );
  });
}
