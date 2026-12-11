import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
import 'package:hutatsu/core/network/network_status.dart';
import 'package:hutatsu/core/theme/app_font_prefs.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';

/// The preference / network listeners that used to live inside the
/// HutatsuApp state (`initState` + `dispose` + the `_on*Changed` handlers).
///
/// Extracted verbatim (ronde 4): same listeners, same registration order,
/// same removal order, no behaviour change. The controller never touches the
/// widget tree and holds no BuildContext: whenever the original code called
/// `setState`, this controller calls the widget-supplied [onRebuild] callback
/// instead (the widget guards it with `mounted`). [attach] registers all
/// seven listeners; [detach] removes them all — the widget calls them from
/// `initState` / `dispose`.
class HutatsuAppListenersController {
  HutatsuAppListenersController({required VoidCallback onRebuild})
    : _onRebuild = onRebuild;

  final VoidCallback _onRebuild;

  bool? _wasOnline;

  void attach() {
    ThemeController.revision.addListener(_onThemeChanged);
    // The UI font is baked into every AppText getter and into ThemeData, so a
    // change has to rebuild MaterialApp — same as an accent change.
    AppFontPrefs.revision.addListener(_onThemeChanged);
    LocaleController.revision.addListener(_onLocaleChanged);
    ZModePrefs.revision.addListener(_onStreamKindChanged);
    MetadataProviderPrefs.revision.addListener(_onMetadataProviderChanged);
    HomeRowsPrefs.revision.addListener(_onHomeRowsChanged);
    NetworkStatus.online.addListener(_onNetworkChanged);
  }

  void detach() {
    ThemeController.revision.removeListener(_onThemeChanged);
    AppFontPrefs.revision.removeListener(_onThemeChanged);
    LocaleController.revision.removeListener(_onLocaleChanged);
    ZModePrefs.revision.removeListener(_onStreamKindChanged);
    MetadataProviderPrefs.revision.removeListener(_onMetadataProviderChanged);
    HomeRowsPrefs.revision.removeListener(_onHomeRowsChanged);
    NetworkStatus.online.removeListener(_onNetworkChanged);
  }

  void _onThemeChanged() {
    _onRebuild(); // accent changed → rebuild so the app recolours
  }

  void _onLocaleChanged() {
    _onRebuild(); // language changed → rebuild MaterialApp.locale
  }

  /// The streaming kind changed: swap Home rows without blanking the screen.
  /// Cached rows for the target kind appear immediately; a fresh fetch runs in
  /// the background.
  void _onStreamKindChanged() {
    // TV shell + HomeCubit listen to [ZModePrefs.revision] / bloc state — a
    // full MaterialApp rebuild here (phone path) stalls the isolate on TV.
    final tv = sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
    if (!tv) _onRebuild();
    if (!sl.isRegistered<HomeCubit>()) return;
    final cubit = sl<HomeCubit>();
    final cached = cubit.sectionsFor(ZModePrefs.streamKind);
    // TV keeps both catalogues mounted — skip cubit work when rows are cached.
    if (tv && cached != null) return;
    sl<HomeCubit>().loadForStreamKindChange();
  }

  /// When the connection really returns, retry Home if it was stuck on the
  /// offline screen. The banner for the flip itself is the NetworkBanner.
  void _onNetworkChanged() {
    final now = NetworkStatus.online.value;
    final was = _wasOnline;
    _wasOnline = now;
    if (was == null || now == null || was == now) return;
    final homeOffline =
        sl.isRegistered<HomeCubit>() &&
        switch (sl<HomeCubit>().state) {
          HomeInitial() || HomeLoading(previous: null) => false,
          HomeLoading(previous: final previous?) => previous.offline,
          HomeLoaded(:final offline) => offline,
        };
    if (now && homeOffline) {
      unawaited(sl<HomeCubit>().load());
    }
  }

  /// Metadata provider changed: rows differ between AniList/MAL/TMDB/Simkl, so
  /// drop any cached streaming-kind rows and hard-reset Home.
  void _onMetadataProviderChanged() {
    if (sl.isRegistered<HomeCubit>()) {
      sl<HomeCubit>().clearStreamKindCache();
      sl<HomeCubit>().load(reset: true);
    }
    _onRebuild();
  }

  /// A home-rows arrangement was saved or reset: re-merge the layout Home
  /// already fetched (no refetch, no scroll reset — provider data is
  /// unchanged, only its arrangement is).
  void _onHomeRowsChanged() {
    if (sl.isRegistered<HomeCubit>()) sl<HomeCubit>().relayout();
    _onRebuild();
  }
}
