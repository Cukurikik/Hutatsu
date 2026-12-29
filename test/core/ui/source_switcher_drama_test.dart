import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';

void main() {
  test('manifest type drama maps to movie behavior', () {
    expect(providerTypeFromManifestType('drama'), ProviderType.movie);
    expect(
      ContentMode.anime.matchesProvider(
        providerTypeFromManifestType('drama'),
      ),
      isTrue,
    );
    expect(providerTypeFromManifestType('anime'), ProviderType.anime);
    expect(providerTypeFromManifestType('movie'), ProviderType.movie);
    expect(providerTypeFromManifestType('manga'), ProviderType.manga);
    expect(providerTypeFromManifestType('novel'), ProviderType.novel);
    expect(providerTypeFromManifestType(null), ProviderType.anime);
    expect(providerTypeFromManifestType('unknown'), ProviderType.anime);
  });
}
