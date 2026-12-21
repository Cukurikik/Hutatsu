import 'locked_sources_banner.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/app_mode.dart';
import '../../core/ui/source_icon_tile.dart';
import '../../core/ui/source_switcher.dart' show cloudStreamIconUrls;
import '../../core/di/injector.dart';
import '../../core/provider/cloudstream_provider.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/provider/cs_repo_url.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_action_chip.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/tv/tv_row_list_nav.dart';
import '../../core/tv/tv_text_field.dart';
import '../../core/ui/states.dart';
import 'source_settings_screen.dart';
import 'sources_search_field.dart';
import 'sources_ui.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';
import '../../core/ui/app_dialog.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../core/dexgate/dex_trust.dart';
import '../../core/error/human_error.dart';
import '../../core/profiles/profile_sources.dart';
import 'dex_trust_dialog.dart';

part 'cloudstream_sources_screen_phone.dart';
part 'cloudstream_sources_screen_tv.dart';

/// Whether adult-flagged CloudStream plugins may show: the general
/// 18+ toggle ([PlaybackPrefs.nsfwSources], off by default since
/// ronde 45 — no third toggle for this format). An unregistered pref
/// (minimal-DI tests) reads as filter-on, the ronde-45 pattern.
bool _csShowNsfw() =>
    sl.isRegistered<PlaybackPrefs>() && sl<PlaybackPrefs>().nsfwSources;

/// A repo group's catalogue with adult-flagged plugins
/// (`tvTypes: [NSFW]`, the only signal a plugin list carries) hidden
/// while the 18+ toggle is off — including under search, because the
/// tabs filter before they match the query.
List<CsPluginMeta> _csVisibleCatalog(CsRepoGroup group) => _csShowNsfw()
    ? group.catalog
    : [for (final m in group.catalog) if (!m.isNsfw) m];

/// Installed sources of a group with adult-flagged plugins hidden
/// while the toggle is off, matched back to the catalogue entry that
/// flags them. A source whose plugin is not in the known catalogue
/// (orphan/legacy) carries no flag and stays — that limit is stated
/// in the ronde-46 report, not hidden.
List<CloudStreamProvider> _csVisibleSources(CsRepoGroup group) {
  if (_csShowNsfw()) return group.sources;
  final flagged = {
    for (final m in group.catalog)
      if (m.isNsfw) m.internalName,
  };
  if (flagged.isEmpty) return group.sources;
  return [
    for (final s in group.sources)
      if (!flagged.contains((s.sourcePlugin ?? '').split('@').first)) s,
  ];
}

/// Groups with catalogue + installed sources NSFW-filtered, for the
/// repositories/installed tabs on phone and TV.
List<CsRepoGroup> _csVisibleGroups(List<CsRepoGroup> groups) {
  if (_csShowNsfw()) return groups;
  return [
    for (final g in groups)
      CsRepoGroup(
        url: g.url,
        name: g.name,
        owner: g.owner,
        catalog: _csVisibleCatalog(g),
        sources: _csVisibleSources(g),
      ),
  ];
}

/// Dedicated CloudStream ecosystem screen — Installed + Repositories in one
/// scroll. Self-contained: [CloudStreamManager] is an `sl` singleton, so the
/// whole body is observed via a single [ListenableBuilder] (no BlocProvider
/// needed).
///
/// Phone and TV share this file (`if (sl<AppMode>().isTv)`); every lifted
/// widget below is copied byte-identical from `sources_screen.dart` /
/// `sources_screen_tv.dart` — only the host screen around them is new.
/// CloudStream itself is Android-only: off Android [CloudStreamManager]'s
/// `repoGroups` is always empty, so both views fall through to their normal
/// empty state ("No CloudStream repos added yet") — matching the old tab.
class CloudStreamSourcesScreen extends StatelessWidget {
  const CloudStreamSourcesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sl<CloudStreamManager>(),
      // NOT const: a const child is a canonicalized instance, so the
      // ListenableBuilder would hand Flutter the identical widget on every
      // notifyListeners() and updateChild would skip the whole subtree — the
      // install/enable state would then only refresh on an unrelated rebuild
      // (scroll / collapse-expand / re-open). A fresh instance lets the manager's
      // notifications actually reach the Install/Installed buttons + counts.
      builder: (context, _) {
        return sl<AppMode>().isTv ? _CsTvView() : _CsPhoneView();
      },
    );
  }
}
