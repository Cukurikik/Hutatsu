// Source naming helpers for the detail screen.
// Extracted from detail_screen.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';
import '../../core/models/video_source.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/zmode/metadata_provider_prefs.dart';
import '../../core/ui/app_toast.dart';
import '../../core/di/injector.dart';
import '../../core/provider/cloudstream_provider.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/repository/source_repository.dart';
import '../../core/zmode/metadata_repository.dart';
import '../../core/zmode/zmode_ids.dart';
import 'cubit/detail_cubit.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Future<void> changeDetailEpisodeVersion(
  BuildContext context,
  String category,
) async {
  final switched = await context.read<DetailCubit>().setCategory(category);
  if (!switched && context.mounted) {
    showAppToast(context, context.l10n.somethingWentWrong);
  }
}

/// Last-resort friendly name for a [sourceId] that's neither a loaded JS nor CS
/// provider (e.g. its source was uninstalled): drop the `cs:` prefix and the
/// `@version@tag` file-id suffix so the detail screen never shows "cs:X@31".
String friendlyDetailSourceId(SourceId sourceId) {
  var s = sourceId.startsWith('cs:')
      ? sourceId.substring(3)
      : sourceId.startsWith('ani:')
      ? sourceId.substring(4)
      : sourceId;
  final at = s.indexOf('@');
  if (at > 0) s = s.substring(0, at);
  return s;
}

/// "Source · Repo" label for the detail screen, so the user can see which repo
/// a source came from. Falls back to just the name when no repo is resolvable.
/// The catalogue behind a recorded origin name, or null when it names a source
/// (or a provider this build does not know).
PreferredProvider? detailPreferFromName(String? name) => switch (name) {
  'AniList' => PreferredProvider.anilist,
  'MyAnimeList' => PreferredProvider.mal,
  'TMDB' => PreferredProvider.tmdb,
  'Simkl' => PreferredProvider.simkl,
  _ => null,
};

String detailSourceLabel(
  SourceId sourceId, {
  WebUrl? url,
  PreferredProvider? prefer,
  String? savedFrom,
}) {
  // Z Mode's pseudo source: the provider that answers for THIS title,
  // not the raw "zm" id — and keyed on the title's own kind, since the mode
  // you happen to be browsing in may be a different one entirely.
  if (sourceId == ZmodeIds.sourceId) {
    // A title opened from a tracker is READ from that tracker's catalogue, so
    // the name has to follow the same rule — otherwise the page says
    // MyAnimeList over data that came from AniList.
    switch (prefer) {
      case PreferredProvider.anilist:
        return 'AniList';
      case PreferredProvider.mal:
        return 'MyAnimeList';
      case PreferredProvider.tmdb:
        return 'TMDB';
      case PreferredProvider.simkl:
        return 'Simkl';
      case null:
        break;
    }
    // What it was saved from beats the current setting: your list should not
    // relabel itself because you changed provider afterwards.
    if (savedFrom != null && savedFrom.isNotEmpty) return savedFrom;
    final repo = sl<MetadataRepository>();
    final c = url == null ? null : ZmodeIds.parseShow(url);
    return c == null ? repo.displayName(sourceId) : repo.nameForKind(c.kind);
  }
  // Aniyomi sources (ani:<id>) resolve to their extension's display name;
  // otherwise the detail screen would show the raw "ani:4383278740…" id.
  if (sourceId.startsWith('ani:')) {
    final name = sl<SourceRepository>().displayName(sourceId);
    return name == sourceId ? friendlyDetailSourceId(sourceId) : name;
  }
  final js = sl<ProviderRegistry>().entryFor(sourceId);
  if (js != null) {
    final name = js.displayName.isNotEmpty ? js.displayName : js.name;
    final repo = detailRepoLabelFromUrl(js.originRepoUrl);
    return repo != null ? '$name · $repo' : name;
  }
  final cs = sl<CloudStreamManager>().get(sourceId);
  if (cs is CloudStreamProvider) {
    // A disambiguated source's displayName already carries its repo tag, so
    // don't append the repo twice.
    final repo = cs.disambiguate
        ? null
        : sl<CloudStreamManager>().repoNameForSourceId(sourceId);
    return repo != null ? '${cs.displayName} · $repo' : cs.displayName;
  }
  return cs?.displayName ?? friendlyDetailSourceId(sourceId);
}

/// Short repo label from a manifest URL (GitHub repo name, else owner, else
/// host). Null for bundled/blank URLs. Mirrors the source switcher's logic.
String? detailRepoLabelFromUrl(RepoUrl? repoUrl) {
  if (repoUrl == null || repoUrl.isEmpty || repoUrl.startsWith('bundled://')) {
    return null;
  }
  try {
    final u = Uri.parse(repoUrl);
    final segs = u.pathSegments.where((s) => s.isNotEmpty).toList();
    if (u.host.contains('github')) {
      if (segs.length >= 2) return segs[1];
      if (segs.isNotEmpty) return segs.first;
    }
    return u.host.isEmpty ? null : u.host;
  } catch (_) {
    return null;
  }
}

/// A readable name for a download source row. Providers like 4khdhub set a
/// rich [VideoSource.label]; AllAnime sets neither label nor quality, so fall
/// back to the host (or a numbered server) instead of rendering a blank row.
String downloadSourceName(AppLocalizations l10n, VideoSource s, int index) {
  final l = s.label?.trim();
  if (l != null && l.isNotEmpty) return l;
  final q = s.quality?.trim();
  if (q != null && q.isNotEmpty) return q;
  final host = (Uri.tryParse(s.url)?.host ?? '').replaceFirst('www.', '');
  return host.isNotEmpty
      ? l10n.serverWithHost(index + 1, host)
      : l10n.serverNumber(index + 1);
}
