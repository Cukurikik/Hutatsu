import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/lifecycle/disposable_scope.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
import 'package:hutatsu/core/network/network_status.dart';
import 'package:hutatsu/core/personal/personal_setup.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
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

  /// Owns the seven borrowed-listenable registrations between [attach]
  /// and [detach]. FIFO: detach removes them in registration order,
  /// exactly as the hand-written list did. Recreated per [attach] so a
  /// detach/attach cycle registers afresh.
  DisposableScope? _scope;

  void attach() {
    // A second attach without detach used to double-register every
    // listener; releasing the previous set first keeps attach
    // idempotent instead of leaking the first registration set.
    detach();
    final scope = DisposableScope(order: DisposableOrder.fifo);
    _scope = scope;
    scope.addListener(ThemeController.revision, _onThemeChanged);
    // The UI font is baked into every AppText getter and into ThemeData, so a
    // change has to rebuild MaterialApp — same as an accent change.
    scope.addListener(AppFontPrefs.revision, _onThemeChanged);
    scope.addListener(LocaleController.revision, _onLocaleChanged);
    scope.addListener(ZModePrefs.revision, _onStreamKindChanged);
    scope.addListener(
      MetadataProviderPrefs.revision,
      _onMetadataProviderChanged,
    );
    scope.addListener(HomeRowsPrefs.revision, _onHomeRowsChanged);
    // D3: genre picks saved / import recorded re-merge the personal
    // rail from sections already loaded; incognito flipping either
    // way must hide/show it immediately, not on next fetch.
    scope.addListener(PersonalSetupStore.revision, _onHomeRowsChanged);
    scope.addListener(IncognitoMode.notifier, _onIncognitoChanged);
    scope.addListener(NetworkStatus.online, _onNetworkChanged);
  }

  void detach() {
    _scope?.dispose();
    _scope = null;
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
  void _onIncognitoChanged() {
    if (sl.isRegistered<HomeCubit>()) sl<HomeCubit>().relayout();
  }

  void _onHomeRowsChanged() {
    if (sl.isRegistered<HomeCubit>()) sl<HomeCubit>().relayout();
    _onRebuild();
  }
}
