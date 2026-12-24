// siklus196: fakta jaringan detail mistyped/legacy dari
// kanal native tidak boleh throw dan membuang fakta sah
// lain; baca sebagai jalur fakta-absen existing (null
// tidak pernah upgrade ke unmetered), bool sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/metered_download_policy.dart';

void main() {
  test('mistyped network fact reads as absent, valid bool exact', () {
    expect(networkFactBool('yes'), isNull);
    expect(networkFactBool(1), isNull);
    expect(networkFactBool(['x']), isNull);
    expect(networkFactBool(null), isNull);
    expect(networkFactBool(true), isTrue);
    expect(networkFactBool(false), isFalse);
  });

  test('one mistyped fact keeps valid siblings fail-closed', () {
    // expensive mistyped: satisfied valid, verdict unknown,
    // never unmetered.
    expect(
      downloadNetworkFromFacts(
        satisfied: networkFactBool(true),
        expensive: networkFactBool('no'),
      ),
      DownloadNetwork.unknown,
    );
    // constrained mistyped does not discard proven unmetered.
    expect(
      downloadNetworkFromFacts(
        satisfied: networkFactBool(true),
        expensive: networkFactBool(false),
        constrained: networkFactBool(0),
      ),
      DownloadNetwork.unmetered,
    );
    // roaming mistyped on metered path stays metered.
    expect(
      downloadNetworkFromFacts(
        satisfied: networkFactBool(true),
        expensive: networkFactBool(true),
        roaming: networkFactBool('roaming'),
      ),
      DownloadNetwork.metered,
    );
  });
}
