import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_translation_gate.dart';

void main() {
  test('siklus149 manga translation gate has no Kids leg', () {
    final src = File(
      'lib/core/reading/manga_translation/manga_translation_gate.dart',
    ).readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
  });

  test('siklus149 identity incognito adult fail-closed utuh', () {
    const allowed = MangaTranslationGateState(
      identityLoaded: true,
      incognito: false,
    );
    expect(allowed.egressBlock, isNull);
    expect(allowed.egressAllowed, isTrue);
    const noIdentity = MangaTranslationGateState(
      identityLoaded: false,
      incognito: true,
    );
    expect(
      noIdentity.egressBlock,
      MangaTranslationGateBlock.identityNotLoaded,
    );
    const incognito = MangaTranslationGateState(
      identityLoaded: true,
      incognito: true,
    );
    expect(incognito.egressBlock, MangaTranslationGateBlock.incognito);
    const adultBlocked = MangaTranslationGateState(
      identityLoaded: true,
      incognito: false,
      isAdultContent: true,
      adultContentAllowed: false,
    );
    expect(
      adultBlocked.egressBlock,
      MangaTranslationGateBlock.adultContentNotAllowed,
    );
    const adultAllowed = MangaTranslationGateState(
      identityLoaded: true,
      incognito: false,
      isAdultContent: true,
      adultContentAllowed: true,
    );
    expect(adultAllowed.egressBlock, isNull);
  });
}
