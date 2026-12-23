import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/presentation_session.dart';

void main() {
  test('siklus118 seam presentasi/cast tanpa gate Kids', () {
    // Konteks terbuka lolos cast+metadata tanpa field Kids.
    const open = PresentationGate(identityLoaded: true, incognito: false);
    expect(open.castDeny, isNull);
    expect(open.castMetadataAllowed, isTrue);
    expect(open.localDeny, isNull);
    // Identity/incognito/adult fail-closed utuh di seam yang sama.
    expect(
      const PresentationGate(incognito: false).castDeny,
      PresentationDeny.identityNotLoaded,
    );
    expect(
      const PresentationGate(identityLoaded: true).castDeny,
      PresentationDeny.incognito,
    );
    expect(
      const PresentationGate(
        identityLoaded: true,
        incognito: false,
        mediaIsAdult: true,
      ).castDeny,
      PresentationDeny.adultNotAllowed,
    );
    const adult = PresentationGate(
      identityLoaded: true,
      incognito: false,
      adultToggleEnabled: true,
      mediaIsAdult: true,
    );
    expect(adult.castDeny, isNull);
    expect(adult.castMetadataAllowed, isFalse);
    expect(adult.localDeny, isNull);
    final source =
        File('lib/core/cast/presentation_session.dart').readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
    final pip = File(
      'lib/features/player/player_screen_cast_pip.dart',
    ).readAsStringSync();
    expect(pip.contains('isKidsProfile'), isFalse);
  });
}
