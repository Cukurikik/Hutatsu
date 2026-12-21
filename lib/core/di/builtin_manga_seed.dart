import 'package:flutter/services.dart' show rootBundle;

import '../provider/provider_registry.dart';

/// Built-in manga sources (P0, owner 21 Dec): a fresh install with
/// zero input must already show readable manga, so these nine sources
/// ship in the app and are seeded on every boot (a user's enabled
/// toggle survives the re-seed). Each was studied live on its site
/// 2026-12-21 before coding (catalog/detail/chapter/pages proven).
/// Other sources still come from repos the user adds.
const builtinMangaSources = <(String, String)>[
  ('mangadex', 'MangaDex'),
  ('mangakatana', 'MangaKatana'),
  ('mangagoku', 'MangaGoku'),
  ('mangapill', 'MangaPill'),
  ('mangasushi', 'MangaSushi'),
  ('mangaread', 'MangaRead'),
  ('mangafreak', 'MangaFreak'),
  ('mgeko', 'Mgeko'),
  ('comizy', 'Comizy'),
];

Future<void> seedBuiltinManga(ProviderRegistry registry) async {
  // Drop legacy `bundled://` entries from older installs, keeping ours.
  await registry.purgeBundled(
    keep: {for (final (name, _) in builtinMangaSources) name},
  );
  for (final (name, displayName) in builtinMangaSources) {
    await registry.installFromBundled(
      name: name,
      jsSource: await rootBundle.loadString('providers/$name.js'),
      displayName: displayName,
    );
  }
}
