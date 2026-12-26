import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/builtin_manga_seed.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('built-in seed streaming+novel (Lucy P0)', () {
    test('streaming and novel sources are seeded alongside manga', () {
      expect(
        builtinStreamingSources.map((s) => s.$1),
        containsAll(['allanime', 'samehadaku', 'anoboy', 'nimegami']),
      );
      expect(
        builtinNovelSources.map((s) => s.$1),
        contains('readnovelfull'),
      );
      final all = builtinAllSources.map((s) => s.$1).toSet();
      expect(all.length, builtinAllSources.length);
      expect(all, containsAll(builtinMangaSources.map((s) => s.$1)));
    });

    test('bundled types cover every seeded source', () {
      for (final (name, _) in builtinAllSources) {
        expect(kBundledProviderTypes[name], isNotNull, reason: name);
      }
      expect(kBundledProviderTypes['samehadaku'], 'anime');
      expect(kBundledProviderTypes['readnovelfull'], 'novel');
    });

    test('bare ids land in their content mode bucket only', () {
      expect(
        sourceIdMatchesContentMode(
          const SourceId('samehadaku'),
          ContentMode.anime,
        ),
        isTrue,
      );
      expect(
        sourceIdMatchesContentMode(
          const SourceId('samehadaku'),
          ContentMode.novel,
        ),
        isFalse,
      );
      expect(
        sourceIdMatchesContentMode(
          const SourceId('readnovelfull'),
          ContentMode.novel,
        ),
        isTrue,
      );
      expect(
        sourceIdMatchesContentMode(
          const SourceId('readnovelfull'),
          ContentMode.anime,
        ),
        isFalse,
      );
    });

    test('provider JS assets exist and are declared in pubspec', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final (name, _) in builtinAllSources) {
        expect(File('providers/$name.js').existsSync(), isTrue, reason: name);
        expect(pubspec, contains('- providers/$name.js'), reason: name);
      }
    });
  });
}
