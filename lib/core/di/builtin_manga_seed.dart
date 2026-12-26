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

/// Built-in streaming sources (Lucy P0 delta vc23886): fresh install
/// Streaming was empty because only manga was seeded. Each studied
/// live 2026-12-22 from lime (catalog/detail/episode/embed proven).
const builtinStreamingSources = <(String, String)>[
  // AllAnime (27 Dec 2026, mekanisme Hutatsu baru): direct HLS/MP4
  // streams, bundled so fresh install video does not depend on the
  // default repo seed fetch succeeding.
  ('allanime', 'AllAnime'),
  ('samehadaku', 'Samehadaku'),
  ('anoboy', 'Anoboy'),
  ('nimegami', 'Nimegami'),
];

/// Built-in novel source (Lucy P0 delta vc23886): NovelBin was 503
/// three times from lime and the other candidates were Cloudflare
/// 403; ReadNovelFull was proven live (catalog/detail/chapter/text).
const builtinNovelSources = <(String, String)>[
  ('readnovelfull', 'ReadNovelFull'),
];

/// Every app-shipped source, one definition: the purge keep-set and
/// the seed loop both read this, so seeding one mode can never purge
/// another mode's built-ins.
const builtinAllSources = <(String, String)>[
  ...builtinMangaSources,
  ...builtinStreamingSources,
  ...builtinNovelSources,
];

Future<void> seedBuiltinSources(ProviderRegistry registry) async {
  // Drop legacy `bundled://` entries from older installs, keeping ours.
  await registry.purgeBundled(
    keep: {for (final (name, _) in builtinAllSources) name},
  );
  for (final (name, displayName) in builtinAllSources) {
    await registry.installFromBundled(
      name: name,
      jsSource: await rootBundle.loadString('providers/$name.js'),
      displayName: displayName,
    );
  }
}
