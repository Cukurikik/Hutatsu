import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/app_mode.dart';
import '../../core/error/human_error.dart';
import '../../core/ui/source_icon_tile.dart';
import '../../core/di/injector.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/provider/provider_repo_registry.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_action_chip.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/tv/tv_row_list_nav.dart';
import '../../core/tv/tv_text_field.dart';
import '../../core/ui/source_switcher.dart';
import '../../core/ui/states.dart';
import 'bloc/sources_bloc.dart';
import 'locked_sources_banner.dart';
import 'bloc/sources_event.dart';
import 'bloc/sources_state.dart';
import 'sources_search_field.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';
import 'sources_ui.dart';
import '../../core/ui/app_dialog.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

part 'hutatsu_sources_screen_phone.dart';
part 'hutatsu_sources_screen_tv.dart';

/// Renders a [SourcesState] notice: plain notices verbatim, error
/// notices (P7) as the localized human sentence for their kind,
/// wrapped in the action's prefix. The bloc stores no rendered
/// error string, so no raw system/network text can leak here.
String sourcesNoticeText(BuildContext context, SourcesState state) {
  final l10n = context.l10n;
  final action = state.noticeErrorAction;
  if (action == null) return state.notice ?? '';
  if (action == SourcesNoticeErrorAction.profileLocked) {
    return l10n.profileUsePrimarySourcesOnSubtitle;
  }
  final human = humanErrorMessageForKind(
    l10n,
    state.noticeErrorKind ?? HumanErrorKind.unknown,
  );
  return switch (action) {
    SourcesNoticeErrorAction.install => l10n.installFailed(human),
    SourcesNoticeErrorAction.update => l10n.updateFailed(human),
    SourcesNoticeErrorAction.addRepo => l10n.failedToAddRepo(human),
    SourcesNoticeErrorAction.refreshRepo => l10n.checkFailed(human),
    SourcesNoticeErrorAction.profileLocked =>
      l10n.profileUsePrimarySourcesOnSubtitle,
  };
}

/// Whether [state] carries a notice (plain or structured error)
/// newer than [previous] — the BlocListener trigger for both
/// phone and TV.
bool sourcesNoticeChanged(SourcesState previous, SourcesState state) =>
    (state.notice != null || state.noticeErrorAction != null) &&
    state.noticeSeq != previous.noticeSeq;

/// Dedicated Hutatsu (JS provider) ecosystem screen — Installed and
/// Repositories as two tabs. Self-contained: creates its own [SourcesBloc]
/// so it works whether pushed standalone or from the Providers hub.
///
/// Phone and TV share this file (`if (sl<AppMode>().isTv)`); every lifted
/// widget below is copied byte-identical from `sources_screen.dart` /
/// `sources_screen_tv.dart` — only the host screen around them is new.
class HutatsuSourcesScreen extends StatelessWidget {
  const HutatsuSourcesScreen({
    super.key,
    this.openToRepos = false,
    this.scopeToReading = false,
  });

  /// Opens straight to the Repositories tab (phone only — TV keeps its own
  /// default) — used by the reading-mode source picker's install CTA, which
  /// has nothing to show on Installed anyway.
  final bool openToRepos;

  /// When true, the phone Installed tab leads with manga/novel providers
  /// instead of the full unfiltered list, with a "Show all" toggle back to
  /// everything (Task E3 fix round 1 — a tile that opens an identical
  /// unfiltered screen doesn't read as "different from streaming mode").
  /// Defaults to false so every other call site (the existing Hutatsu row,
  /// Settings → Providers) is untouched. TV never reads this — [_ZTvView]
  /// doesn't take it, so TV is unaffected regardless of the caller.
  final bool scopeToReading;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => SourcesBloc(
        registry: sl<ProviderRegistry>(),
        repos: sl<ProviderReposRegistry>(),
      ),
      child: sl<AppMode>().isTv
          ? const _ZTvView()
          : _ZPhoneView(
              openToRepos: openToRepos,
              scopeToReading: scopeToReading,
            ),
    );
  }
}
