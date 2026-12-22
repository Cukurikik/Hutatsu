import 'package:flutter/material.dart';
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';

import '../mangayomi/mangayomi_source_id.dart';
import '../models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The app-wide content mode. Anime is the default and covers the whole
/// existing video app (anime + movie sources); manga/novel are reading modes.
enum ContentMode {
  // "Streaming", not "Anime": this mode covers all video — anime, movies and
  // series — so the switcher/history read "Streaming" rather than the narrower
  // "Anime". (The enum value stays `anime` — only the user-facing label moved.)
  anime('Streaming', Icons.play_circle_outline_rounded),
  manga('Manga', Icons.auto_stories_outlined),
  novel('Novel', Icons.menu_book_outlined);

  const ContentMode(this.label, this.icon);

  final String label;
  final IconData icon;

  bool get isReading => this != ContentMode.anime;

  /// Which provider types belong to this mode. Anime mode keeps both video
  /// types so today's mixed anime/movie source list is unchanged.
  bool matchesProvider(ProviderType t) => switch (this) {
    ContentMode.anime => t == ProviderType.anime || t == ProviderType.movie,
    ContentMode.manga => t == ProviderType.manga,
    ContentMode.novel => t == ProviderType.novel,
  };
}

bool sourceIdMatchesContentMode(SourceId sourceId, ContentMode mode) {
  final mangayomiType = mangayomiContentTypeOf(sourceId);
  if (mangayomiType != null) {
    return switch (mode) {
      ContentMode.anime => mangayomiType == MangayomiContentType.video,
      ContentMode.manga => mangayomiType == MangayomiContentType.manga,
      ContentMode.novel => mangayomiType == MangayomiContentType.novel,
    };
  }
  // The bundled MangaDex source (seeded every boot, see injector) has a
  // bare ID with no ecosystem prefix; without this it fell into Streaming
  // and Manga mode showed the install guide on a fresh install.
  if (sourceId == 'mangadex' || sourceId == 'mangakatana' ||
      sourceId == 'mangagoku' ||
      sourceId == 'mangapill' || sourceId == 'mangasushi' ||
      sourceId == 'mangaread' || sourceId == 'mangafreak' ||
      sourceId == 'mgeko' || sourceId == 'comizy') {
    return mode == ContentMode.manga;
  }
  // Built-in streaming/novel bare IDs (Lucy P0 seed): without this the
  // novel source falls into Streaming and is absent from Novel mode.
  if (sourceId == 'samehadaku' ||
      sourceId == 'anoboy' ||
      sourceId == 'nimegami') {
    return mode == ContentMode.anime;
  }
  if (sourceId == 'readnovelfull') {
    return mode == ContentMode.novel;
  }
  return switch (mode) {
    ContentMode.anime =>
      !sourceId.startsWith('mihon:') &&
      !sourceId.startsWith('lnr:') &&
      !sourceId.startsWith('tsun:') &&
      !sourceId.startsWith('iread:') &&
      !sourceId.startsWith('kota:') &&
      !sourceId.startsWith('shos:') &&
      !sourceId.startsWith('echo:'),
    ContentMode.manga =>
      sourceId.startsWith('mihon:') || sourceId.startsWith('kota:'),
    ContentMode.novel =>
      sourceId.startsWith('lnr:') ||
      sourceId.startsWith('tsun:') ||
      sourceId.startsWith('iread:') ||
      sourceId.startsWith('shos:'),
  };
}

/// Filters a source map to the entries visible in [mode]. In anime mode this
/// is a no-op over an anime/movie-only source set — the hard requirement that
/// today's anime-mode source list never changes.
Map<String, T> filterSourcesForMode<T>(
  Map<String, T> sources,
  ContentMode mode,
  ProviderType Function(T) typeOf,
) => Map.fromEntries(
  sources.entries.where((e) => mode.matchesProvider(typeOf(e.value))),
);
