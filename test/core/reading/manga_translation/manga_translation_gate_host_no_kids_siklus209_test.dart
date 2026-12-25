import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_translation_gate.dart';

void main() {
  test('manga translation gate host has no kids leg siklus209', () {
    final src = File(
      'lib/core/reading/manga_translation/manga_translation_gate.dart',
    ).readAsStringSync();
    final start = src.indexOf('currentMangaTranslationGateState()');
    expect(start, greaterThanOrEqualTo(0));
    final host = src.substring(start);
    expect(host.contains('adultMetadataAllowed'), isFalse);
    expect(host.contains('activeProfile.isKids'), isFalse);
    expect(
      host.contains('identityLoaded: store?.isLoadedForCurrentUser ?? false'),
      isTrue,
    );
    expect(host.contains('incognito: IncognitoMode.on'), isTrue);
    expect(
      host.contains('adultContentAllowed: store?.isLoadedForCurrentUser ?? false'),
      isTrue,
    );
  });

  test('siklus209 identity incognito adult fail-closed utuh', () {
    const noIdentity = MangaTranslationGateState(
      identityLoaded: false,
      incognito: false,
      isAdultContent: true,
      adultContentAllowed: false,
    );
    expect(
      noIdentity.egressBlock,
      MangaTranslationGateBlock.identityNotLoaded,
    );
    const incognito = MangaTranslationGateState(
      identityLoaded: true,
      incognito: true,
      isAdultContent: true,
      adultContentAllowed: true,
    );
    expect(incognito.egressBlock, MangaTranslationGateBlock.incognito);
    const adultAllowed = MangaTranslationGateState(
      identityLoaded: true,
      incognito: false,
      isAdultContent: true,
      adultContentAllowed: true,
    );
    expect(adultAllowed.egressBlock, isNull);
  });
}
