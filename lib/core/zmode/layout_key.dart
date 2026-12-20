/// Home-layout storage key, extracted from features/home (audit
/// R19) so core/zmode home_layouts can key layouts without
/// importing features. home_rows_composer re-exports it.
library;

import 'package:hutatsu/core/types/id_url_types.dart';

import 'zmode_ids.dart';

/// The storage key for the arrangement of one way Home can be composed.
///
/// Z Mode layouts are keyed by provider + browse kind (`'anilist::anime'`,
/// `'mal::manga'`, `'simkl::movie'`), because that pair decides which rows can
/// exist at all. Everything else is keyed by source id — the provider decides
/// its own sections, so one source is one layout.
///
/// [browseKind] comes from `browseKindFor`; null (or [zModeOn] false) means a
/// source-backed home. The provider prefs decide anilist-vs-mal and
/// tmdb-vs-simkl; a provider *fallback* (outage) answers with the other
/// catalogue's rows, whose titles won't match the saved section ids — they
/// sanitize to a fresh default for that one load, never corrupting the saved
/// arrangement.
String layoutKeyFor({
  required SourceId sourceId,
  required bool zModeOn,
  ZKind? browseKind,
  bool malPreferred = false,
  bool simklPreferred = false,
}) {
  if (!zModeOn || browseKind == null) return 'source:$sourceId';
  final isVideo = browseKind == ZKind.movie || browseKind == ZKind.tv;
  final provider = isVideo
      ? (simklPreferred ? 'simkl' : 'tmdb')
      : (malPreferred ? 'mal' : 'anilist');
  return '$provider::${browseKind.name}';
}

