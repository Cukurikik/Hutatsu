// Privacy and advanced: DNS, incognito, logs, API keys.
part of 'settings_screen.dart';

// ---------------------------------------------------------------------------
// Privacy
// ---------------------------------------------------------------------------

/// NSFW-source toggle. Enabling pops a confirmation; disabling demotes the
/// active source if it's now hidden.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen>
    with WidgetsBindingObserver {
  bool get _nsfw => sl<PlaybackPrefs>().nsfwSources;
  bool get _nsfwAni => sl<PlaybackPrefs>().showNsfwAniyomi;
  bool get _adultMeta => sl<PlaybackPrefs>().adultMetadata;
  bool get _liveTitles => sl<PlaybackPrefs>().liveActivityShowTitles;
  bool get _spotlight => sl<PlaybackPrefs>().spotlightIndexing;
  bool get _bgTasks => sl<DownloadPrefs>().bgTasksEnabled;
  bool get _bgWifiOnly => sl<DownloadPrefs>().bgWifiOnly;
  bool get _widgetTitles => sl<PlaybackPrefs>().widgetShowTitles;
  bool get _shareExt => sl<PlaybackPrefs>().shareExtensionEnabled;
  bool get _analyticsOn => !sl<PlaybackPrefs>().analyticsOptOut;

  /// Turning Analytics back ON is an adult-account decision: the
  /// opt-out is device-wide, so a Kids/guest session must not be
  /// able to re-enable collection for the adult who turned it off.
  /// Turning it off is always allowed.
  bool get _canEnableAnalytics =>
      sl<ViewerProfileStore>().isLoadedForCurrentUser &&
      !sl<ViewerProfileStore>().activeProfile.isKids &&
      sl<AuthCubit>().state.isLoggedIn &&
      !sl<AuthCubit>().state.needsReconnect;

  bool get _remoteConfigOn => !RemoteConfigOptOut.optedOut;

  /// Turning Remote Config back on undoes a device-wide opt-out,
  /// so it needs a loaded, signed-in, non-Kids profile (the F2
  /// rule): a Kids or guest session must not re-enable downloads
  /// an adult turned off. Turning it off is always allowed.
  bool get _canUndoRemoteConfigOptOut =>
      sl.isRegistered<ViewerProfileStore>() &&
      sl.isRegistered<AuthCubit>() &&
      sl<ViewerProfileStore>().isLoadedForCurrentUser &&
      sl<AuthCubit>().state.isLoggedIn &&
      !sl<AuthCubit>().state.needsReconnect &&
      !sl<ViewerProfileStore>().activeProfile.isKids;

  Future<void> _onRemoteConfigChanged(bool value) async {
    if (value && !_canUndoRemoteConfigOptOut) {
      if (mounted) setState(() {});
      return;
    }
    await RemoteConfigOptOut.set(!value);
    if (sl.isRegistered<RemoteConfigService>()) {
      unawaited(sl<RemoteConfigService>().sync());
    }
    if (mounted) setState(() {});
  }

  bool get _crashReportsOn => !CrashlyticsOptOut.optedOut;

  /// Turning crash reports back on undoes a device-wide opt-out,
  /// so it needs a loaded, signed-in, non-Kids profile (the F2
  /// rule): a Kids or guest session must not re-enable reporting
  /// an adult turned off. Turning it off is always allowed.
  bool get _canUndoCrashReportsOptOut =>
      sl.isRegistered<ViewerProfileStore>() &&
      sl.isRegistered<AuthCubit>() &&
      sl<ViewerProfileStore>().isLoadedForCurrentUser &&
      sl<AuthCubit>().state.isLoggedIn &&
      !sl<AuthCubit>().state.needsReconnect &&
      !sl<ViewerProfileStore>().activeProfile.isKids;

  Future<void> _onCrashReportsChanged(bool value) async {
    if (value && !_canUndoCrashReportsOptOut) {
      if (mounted) setState(() {});
      return;
    }
    await CrashlyticsOptOut.set(!value);
    if (sl.isRegistered<CrashlyticsService>()) {
      unawaited(sl<CrashlyticsService>().sync());
    }
    if (mounted) setState(() {});
  }

  bool get _pushNotificationsOn => !PushOptOut.optedOut;

  /// Turning push notifications back on undoes a device-wide
  /// opt-out, so it needs a loaded, signed-in, non-Kids
  /// profile (the F2 rule): a Kids or guest session must not
  /// re-enable notifications an adult turned off. Turning it
  /// off is always allowed.
  bool get _canUndoPushOptOut =>
      sl.isRegistered<ViewerProfileStore>() &&
      sl.isRegistered<AuthCubit>() &&
      PushGate(
        supported: pushPlatformSupported,
        firebaseReady: pushFirebaseReady.value,
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        signedInHealthy:
            sl<AuthCubit>().state.isLoggedIn &&
            !sl<AuthCubit>().state.needsReconnect,
        isKids: sl<ViewerProfileStore>().activeProfile.isKids,
        incognito: IncognitoMode.on,
        optedOut: PushOptOut.optedOut,
      ).canUndoOptOut;

  Future<void> _onPushNotificationsChanged(bool value) async {
    if (value && !_canUndoPushOptOut) {
      if (mounted) setState(() {});
      return;
    }
    await PushOptOut.set(!value);
    if (sl.isRegistered<PushService>()) {
      unawaited(sl<PushService>().sync());
    }
    if (mounted) setState(() {});
  }

  String _pushNotificationsStatusText(PushStatus status) => switch (status) {
    PushStatus.active => context.l10n.pushNotificationsStatusActive,
    PushStatus.closed => context.l10n.pushNotificationsStatusClosed,
    PushStatus.permissionDenied =>
      context.l10n.pushNotificationsStatusPermissionDenied,
    PushStatus.failed => context.l10n.pushNotificationsStatusFailed,
    PushStatus.unsupported => context.l10n.pushNotificationsStatusUnsupported,
  };

  String _crashReportsStatusText(CrashlyticsStatus status) => switch (status) {
    CrashlyticsStatus.active => context.l10n.crashReportsStatusActive,
    CrashlyticsStatus.closed => context.l10n.crashReportsStatusClosed,
    CrashlyticsStatus.failed => context.l10n.crashReportsStatusFailed,
    CrashlyticsStatus.unsupported =>
      context.l10n.crashReportsStatusUnsupported,
  };

  String _remoteConfigStatusText(RemoteConfigStatus status) =>
      switch (status) {
        RemoteConfigStatus.active => context.l10n.remoteConfigStatusActive,
        RemoteConfigStatus.closed => context.l10n.remoteConfigStatusClosed,
        RemoteConfigStatus.fetching =>
          context.l10n.remoteConfigStatusFetching,
        RemoteConfigStatus.fetchFailed =>
          context.l10n.remoteConfigStatusFailed,
        RemoteConfigStatus.unsupported =>
          context.l10n.remoteConfigStatusUnsupported,
      };

  /// Continue widget exists on Android + iPhone (ronde 75).
  bool get _widgetTileVisible =>
      localLiveActivityPlatformSupported ||
      PlatformInfo.system().isAndroid;

  /// Background tasks never run for Kids, so the tiles are not
  /// offered to a Kids profile at all (nor before identity
  /// loads, when the opt-in would land on no account).
  bool get _bgTilesVisible =>
      iosBackgroundTasksSupported &&
      sl<ViewerProfileStore>().isLoadedForCurrentUser &&
      !sl<ViewerProfileStore>().activeProfile.isKids;

  /// Adult (18+) tiles are fail-closed: enabling needs a loaded
  /// identity, a healthy signed-in session, a non-Kids profile, and
  /// incognito off (see [SettingsAdultGate]). Unregistered stores
  /// read as not-loaded / Kids so a missing identity can never
  /// enable. Disabling is always allowed.
  SettingsAdultGate get _adultGate => SettingsAdultGate(
    identityLoaded:
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser,
    signedInHealthy:
        sl.isRegistered<AuthCubit>() &&
        sl<AuthCubit>().state.isLoggedIn &&
        !sl<AuthCubit>().state.needsReconnect,
    isKids:
        !sl.isRegistered<ViewerProfileStore>() ||
        sl<ViewerProfileStore>().activeProfile.isKids,
    incognito: IncognitoMode.on,
  );

  bool get _canEnableAdult => _adultGate.canEnable;

  /// A tile/switch/checkbox is disabled only in the enable
  /// direction: when the setting is already on it stays tappable so
  /// it can always be turned back off, gate or no gate.
  bool _adultControlEnabled(bool current) => current || _canEnableAdult;

  /// Installed Continue-widget status for the pin tile.
  /// Loading/unknown/installed stay distinct (unknown is
  /// never shown as zero); the loader is the fail-closed pin
  /// service, so Kids/incognito/unloaded identity/TV answer
  /// unknown without touching the plugin.
  late final HomeWidgetStatusController _widgetStatus =
      HomeWidgetStatusController(
        load: () => _pinService().installedContinueCount(),
        onChanged: () {
          if (mounted) setState(() {});
        },
      );

  HomeWidgetPinService _pinService() => HomeWidgetPinService(
    identityLoaded: () =>
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser,
    isKids: () =>
        !sl.isRegistered<ViewerProfileStore>() ||
        sl<ViewerProfileStore>().activeProfile.isKids,
    incognito: () => IncognitoMode.on,
    isTv: () => sl.isRegistered<AppMode>() && sl<AppMode>().isTv,
  );

  /// Pin tile only where pinning can actually be offered:
  /// Android phone, never TV (iOS has no pin API; the owner
  /// App Group gate keeps the existing WidgetKit transport).
  bool get _widgetPinVisible => _pinService().pinOffered;

  void _refreshWidgetStatus() {
    if (_widgetPinVisible) unawaited(_widgetStatus.refresh());
  }

  /// Gate flip (incognito, profile/identity change): a count
  /// earned under the old state must not stay on screen under
  /// the new one, and an in-flight check from before the flip
  /// must not land after it.
  void _onWidgetGateChanged() {
    _widgetStatus.invalidate();
    _refreshWidgetStatus();
  }

  @override
  void initState() {
    super.initState();
    // Incognito can flip from this very screen (or elsewhere) while
    // it is open; rebuild so the adult tiles' disabled state follows.
    IncognitoMode.notifier.addListener(_onIncognitoChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.addListener(
        _onWidgetGateChanged,
      );
      sl<ViewerProfileStore>().identityRevision.addListener(
        _onWidgetGateChanged,
      );
    }
    WidgetsBinding.instance.addObserver(this);
    _refreshWidgetStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.removeListener(
        _onWidgetGateChanged,
      );
      sl<ViewerProfileStore>().identityRevision.removeListener(
        _onWidgetGateChanged,
      );
    }
    IncognitoMode.notifier.removeListener(_onIncognitoChanged);
    _widgetStatus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from the launcher pin dialog (or removing a
    // widget on the home screen) resumes the app: re-check
    // instead of showing the count from before.
    if (state == AppLifecycleState.resumed) _refreshWidgetStatus();
  }

  void _onIncognitoChanged() {
    _onWidgetGateChanged();
    if (mounted) setState(() {});
  }

  /// The catalogue's own 18+ switch, separate from the source ones above: this
  /// governs what AniList, MAL and TMDB may return, not which sources appear.
  Future<void> _onAdultMetaChanged(bool value) async {
    final prefs = sl<PlaybackPrefs>();
    if (value) {
      if (!_canEnableAdult) {
        if (mounted) setState(() {});
        return;
      }
      final ok = await AppDialog.confirm(
        context,
        title: context.l10n.enableAdultCatalogue,
        message: context.l10n.enableAdultCatalogueBody,
        confirmLabel: context.l10n.enable,
      );
      if (ok != true) return;
      // The gate may have flipped while the dialog was up (Kids
      // switch, sign-out, incognito): re-check before enabling.
      if (!_canEnableAdult) {
        if (mounted) setState(() {});
        return;
      }
    }
    await prefs.setAdultMetadata(value);
    if (sl.isRegistered<HomeCubit>()) {
      unawaited(sl<HomeCubit>().reloadAfterAdultMetadataChange());
    }
    if (mounted) setState(() {});
  }

  Future<void> _onLiveTitlesChanged(bool value) async {
    await sl<PlaybackPrefs>().setLiveActivityShowTitles(value);
    if (sl.isRegistered<LocalLiveActivity>()) {
      sl<LocalLiveActivity>().refresh();
    }
    if (mounted) setState(() {});
  }

  Future<void> _onSpotlightChanged(bool value) async {
    await sl<PlaybackPrefs>().setSpotlightIndexing(value);
    if (sl.isRegistered<SpotlightIndexService>()) {
      if (value) {
        sl<SpotlightIndexService>().refresh();
      } else {
        unawaited(sl<SpotlightIndexService>().clearNow());
      }
    }
    if (mounted) setState(() {});
  }

  /// Android only: ask the launcher to pin the Continue
  /// widget (home_widget seam). The service re-gates live
  /// (loaded identity, non-Kids, incognito off, phone), so a
  /// gated/unsupported launcher is reported honestly instead
  /// of pretending the widget was added.
  Future<void> _onAddWidget() async {
    final result = await _pinService().requestPin();
    if (!mounted) return;
    // Requested only means the launcher was asked; Android
    // gives no confirmation the user accepted, so say exactly
    // that and re-check the installed count (resume refresh
    // covers the answer after the launcher dialog).
    _refreshWidgetStatus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result == HomeWidgetPinResult.requested
              ? context.l10n.widgetAddRequested
              : context.l10n.widgetAddUnsupported,
        ),
      ),
    );
  }

  String get _widgetStatusText => switch (_widgetStatus.status.kind) {
    HomeWidgetStatusKind.loading => context.l10n.widgetStatusChecking,
    HomeWidgetStatusKind.unknown => context.l10n.widgetStatusUnknown,
    HomeWidgetStatusKind.installed => context.l10n.widgetInstalledCount(
      _widgetStatus.status.count!,
    ),
  };

  Future<void> _onWidgetTitlesChanged(bool value) async {
    await sl<PlaybackPrefs>().setWidgetShowTitles(value);
    if (sl.isRegistered<ContinueWidgetService>()) {
      if (value) {
        sl<ContinueWidgetService>().refresh();
      } else {
        // Opting out downgrades to generic immediately, cover
        // file included (clear, then rebuild generic).
        await sl<ContinueWidgetService>().clearNow();
        sl<ContinueWidgetService>().refresh();
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _onShareExtChanged(bool value) async {
    await sl<PlaybackPrefs>().setShareExtensionEnabled(value);
    if (sl.isRegistered<OpenLinkService>()) {
      await sl<OpenLinkService>().syncShareGate();
      if (value) {
        unawaited(sl<OpenLinkService>().pickupShareInbox());
        unawaited(sl<OpenLinkService>().pickupAndroidShare());
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _onAnalyticsChanged(bool value) async {
    // Device-wide opt-out (F2). The prefs notifier makes the
    // injector close/reset the Analytics gate immediately when
    // this turns off. Turning it on requires a loaded signed-in
    // non-Kids profile, so Kids/guest cannot undo an adult opt-out.
    if (value && !_canEnableAnalytics) return;
    try {
      await sl<PlaybackPrefs>().setAnalyticsOptOut(!value);
    } catch (_) {
      // The in-memory override already applied for this session;
      // a failed persist must not crash Settings.
    }
    if (mounted) setState(() {});
  }

  /// Turning Presence ON is an adult-account decision (same rule
  /// as Analytics); turning it off is always allowed.
  Future<void> _onWatchPresenceChanged(bool value) async {
    if (value && !_canEnableAnalytics) return;
    await WatchPresencePrefs.set(value);
    if (mounted) setState(() {});
  }

  Future<void> _onBgTasksChanged(bool value) async {
    await sl<DownloadPrefs>().setBgTasksEnabled(value);
    if (sl.isRegistered<IosBackgroundTaskService>()) {
      await sl<IosBackgroundTaskService>().syncSchedule();
    }
    if (mounted) setState(() {});
  }

  Future<void> _onBgWifiOnlyChanged(bool value) async {
    await sl<DownloadPrefs>().setBgWifiOnly(value);
    if (sl.isRegistered<IosBackgroundTaskService>()) {
      await sl<IosBackgroundTaskService>().syncSchedule();
    }
    if (mounted) setState(() {});
  }

  Future<void> _onNsfwChanged(bool value) async {
    final prefs = sl<PlaybackPrefs>();
    if (value) {
      if (!_canEnableAdult) {
        if (mounted) setState(() {});
        return;
      }
      final ok = await AppDialog.confirm(
        context,
        title: context.l10n.enableNSFWSources,
        message: context.l10n.enableNsfwSourcesBody,
        confirmLabel: context.l10n.enable,
      );
      if (ok != true) return;
      // The gate may have flipped while the dialog was up (Kids
      // switch, sign-out, incognito): re-check before enabling.
      if (!_canEnableAdult) {
        if (mounted) setState(() {});
        return;
      }
      await prefs.setNsfwSources(true);
    } else {
      await prefs.setNsfwSources(false);
      _demoteNsfwActiveSource();
    }
    if (mounted) setState(() {});
  }

  Future<void> _onNsfwAniChanged(bool value) async {
    final prefs = sl<PlaybackPrefs>();
    if (value) {
      if (!_canEnableAdult) {
        if (mounted) setState(() {});
        return;
      }
      final ok = await AppDialog.confirm(
        context,
        title: context.l10n.showNSFWAniyomiSources,
        message: context.l10n.showNsfwAniyomiSourcesBody,
        confirmLabel: context.l10n.enable,
      );
      if (ok != true) return;
      // The gate may have flipped while the dialog was up (Kids
      // switch, sign-out, incognito): re-check before enabling.
      if (!_canEnableAdult) {
        if (mounted) setState(() {});
        return;
      }
      await prefs.setShowNsfwAniyomi(true);
    } else {
      await prefs.setShowNsfwAniyomi(false);
      _demoteNsfwAniActiveSource();
    }
    if (mounted) setState(() {});
  }

  /// When NSFW is turned off and the active source is now hidden, switch to the
  /// first non-NSFW enabled source so Home stops showing it.
  void _demoteNsfwActiveSource() {
    final registry = sl<ProviderRegistry>();
    final active = sl<ActiveSourceCubit>();
    final blocked = registry.nsfwSourceIds();
    if (!blocked.contains(active.state)) return;
    for (final e in registry.getAll()) {
      if (e.enabled && !blocked.contains(e.name)) {
        active.setSource(EntityId(e.name));
        return;
      }
    }
  }

  /// When the Aniyomi NSFW toggle is turned off and the active source is an
  /// NSFW Aniyomi provider, switch to the first non-NSFW enabled source.
  void _demoteNsfwAniActiveSource() {
    final active = sl<ActiveSourceCubit>();
    if (!active.state.startsWith('ani:')) return;
    final aniManager = sl<AniyomiManager>();
    final currentProvider = aniManager.get(SourceId(active.state));
    if (currentProvider is! AniyomiProvider || !currentProvider.info.nsfw) {
      return;
    }
    // Try another non-NSFW Aniyomi source first.
    for (final p in aniManager.all) {
      if (p is AniyomiProvider && !p.info.nsfw) {
        active.setSource(EntityId(p.sourceId));
        return;
      }
    }
    // Fall back to first enabled JS source.
    final registry = sl<ProviderRegistry>();
    for (final e in registry.getAll()) {
      if (e.enabled) {
        active.setSource(EntityId(e.name));
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(context.l10n.privacy),
      body: SettingsSearchList(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          const HutatsuPluginInstallBanner(),
          SettingsCard(
            children: [
              SettingsTile(
                autofocus: true,
                icon: Icons.visibility_off_outlined,
                title: context.l10n.incognitoMode,
                subtitle: context.l10n.pauseHistoryTrackingDiscordPresence,
                onTap: () => IncognitoMode.set(!IncognitoMode.on),
                trailing: ValueListenableBuilder<bool>(
                  valueListenable: IncognitoMode.notifier,
                  builder: (_, on, _) => Switch.adaptive(
                    value: on,
                    activeTrackColor: AppColors.accent,
                    activeThumbColor: AppColors.textPrimary,
                    inactiveTrackColor: AppColors.surface2,
                    inactiveThumbColor: AppColors.textSecondary,
                    onChanged: (v) => IncognitoMode.set(v),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              context.l10n.incognitoModeBlurb,
              style: AppText.caption,
            ),
          ),
          // Parental controls (B18 UI): local per-profile limits,
          // default off. The screen itself fail-closes for
          // Kids/incognito/unloaded identity; the tile stays
          // visible so the locked state is honest, not hidden.
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.family_restroom_outlined,
                title: context.l10n.parentalControlsTitle,
                subtitle: context.l10n.parentalControlsSubtitle,
                subtitleMaxLines: null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ParentalControlsScreen(),
                  ),
                ),
              ),
            ],
          ),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.groups_2_outlined,
                title: context.l10n.watchParty,
                // Presence opt-in (default off): only the generic
                // "watching" state is shared, never title/position.
                subtitle:
                    'Show me as watching in watch parties (off by default)',
                onTap: () => _onWatchPresenceChanged(
                  !WatchPresencePrefs.optedIn,
                ),
                trailing: ValueListenableBuilder<bool>(
                  valueListenable: WatchPresencePrefs.notifier,
                  builder: (_, on, _) => Switch.adaptive(
                    value: on,
                    activeTrackColor: AppColors.accent,
                    activeThumbColor: AppColors.textPrimary,
                    inactiveTrackColor: AppColors.surface2,
                    inactiveThumbColor: AppColors.textSecondary,
                    onChanged: (on || _canEnableAnalytics)
                        ? _onWatchPresenceChanged
                        : null,
                  ),
                ),
              ),
            ],
          ),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.analytics_outlined,
                title: context.l10n.analyticsTitle,
                subtitle: context.l10n.analyticsBody,
                onTap: () => _onAnalyticsChanged(!_analyticsOn),
                trailing: Switch.adaptive(
                  value: _analyticsOn,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: (_analyticsOn || _canEnableAnalytics)
                      ? _onAnalyticsChanged
                      : null,
                ),
              ),
              SettingsTile(
                icon: Icons.tune_outlined,
                title: context.l10n.remoteConfigTitle,
                subtitle: sl.isRegistered<RemoteConfigService>()
                    ? null
                    : context.l10n.remoteConfigStatusUnsupported,
                onTap: remoteConfigPlatformSupported
                    ? () => _onRemoteConfigChanged(!_remoteConfigOn)
                    : null,
                trailing: ValueListenableBuilder<bool>(
                  valueListenable: RemoteConfigOptOut.notifier,
                  builder: (_, optedOut, _) => Switch.adaptive(
                    value: !optedOut,
                    activeTrackColor: AppColors.accent,
                    activeThumbColor: AppColors.textPrimary,
                    inactiveTrackColor: AppColors.surface2,
                    inactiveThumbColor: AppColors.textSecondary,
                    onChanged: remoteConfigPlatformSupported
                        ? _onRemoteConfigChanged
                        : null,
                  ),
                ),
              ),
              if (sl.isRegistered<RemoteConfigService>())
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: ValueListenableBuilder<RemoteConfigStatus>(
                    valueListenable: sl<RemoteConfigService>().status,
                    builder: (_, status, _) => Text(
                      _remoteConfigStatusText(status),
                      style: AppText.caption,
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              context.l10n.analyticsDisclosure,
              style: AppText.caption,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              context.l10n.remoteConfigDisclosure,
              style: AppText.caption,
            ),
          ),
          // Firebase F5: App Check monitor mode. Read-only on
          // purpose — there is no enforcement to toggle and the SDK
          // cannot be deactivated mid-process; the trailing icon is
          // the honest live status, the disclosure below the terms.
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.verified_user_outlined,
                title: context.l10n.appCheckTitle,
                subtitle: context.l10n.appCheckBody,
                trailing: ValueListenableBuilder<AppCheckStatus>(
                  valueListenable: AppCheckMonitor.statusNotifier,
                  builder: (_, status, _) {
                    final (icon, color) = switch (status) {
                      AppCheckStatus.active => (
                        Icons.check_circle_outline,
                        AppColors.success,
                      ),
                      AppCheckStatus.activeNoToken ||
                      AppCheckStatus.failed ||
                      AppCheckStatus.suspendFailed => (
                        Icons.warning_amber_rounded,
                        AppColors.warning,
                      ),
                      AppCheckStatus.unsupported => (
                        Icons.block_outlined,
                        AppColors.textTertiary,
                      ),
                      AppCheckStatus.activating => (
                        Icons.hourglass_empty,
                        AppColors.textSecondary,
                      ),
                      AppCheckStatus.idle ||
                      AppCheckStatus.gateClosed ||
                      AppCheckStatus.suspended => (
                        Icons.pause_circle_outline,
                        AppColors.textSecondary,
                      ),
                    };
                    return Icon(icon, color: color, size: 22);
                  },
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              context.l10n.appCheckDisclosure,
              style: AppText.caption,
            ),
          ),
          // Firebase F6: Performance Monitoring. Read-only status;
          // the Analytics switch above is its opt-out too, so there
          // is deliberately no second toggle to drift out of sync.
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.speed_outlined,
                title: context.l10n.performanceTitle,
                subtitle: context.l10n.performanceBody,
                trailing: ValueListenableBuilder<PerformanceStatus>(
                  valueListenable: PerformanceMonitor.statusNotifier,
                  builder: (_, status, _) {
                    final (icon, color) = switch (status) {
                      PerformanceStatus.active => (
                        Icons.check_circle_outline,
                        AppColors.success,
                      ),
                      PerformanceStatus.failed ||
                      PerformanceStatus.closeFailed => (
                        Icons.warning_amber_rounded,
                        AppColors.warning,
                      ),
                      PerformanceStatus.unsupported => (
                        Icons.block_outlined,
                        AppColors.textTertiary,
                      ),
                      PerformanceStatus.idle ||
                      PerformanceStatus.gateClosed ||
                      PerformanceStatus.suspended => (
                        Icons.pause_circle_outline,
                        AppColors.textSecondary,
                      ),
                    };
                    return Icon(icon, color: color, size: 22);
                  },
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              context.l10n.performanceDisclosure,
              style: AppText.caption,
            ),
          ),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.bug_report_outlined,
                title: context.l10n.crashReportsTitle,
                subtitle: sl.isRegistered<CrashlyticsService>()
                    ? null
                    : context.l10n.crashReportsStatusUnsupported,
                onTap: crashlyticsPlatformSupported
                    ? () => _onCrashReportsChanged(!_crashReportsOn)
                    : null,
                trailing: ValueListenableBuilder<bool>(
                  valueListenable: CrashlyticsOptOut.notifier,
                  builder: (_, optedOut, _) => Switch.adaptive(
                    value: !optedOut,
                    activeTrackColor: AppColors.accent,
                    activeThumbColor: AppColors.textPrimary,
                    inactiveTrackColor: AppColors.surface2,
                    inactiveThumbColor: AppColors.textSecondary,
                    onChanged: crashlyticsPlatformSupported
                        ? _onCrashReportsChanged
                        : null,
                  ),
                ),
              ),
              if (sl.isRegistered<CrashlyticsService>())
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: ValueListenableBuilder<CrashlyticsStatus>(
                    valueListenable: sl<CrashlyticsService>().status,
                    builder: (_, status, _) => Text(
                      _crashReportsStatusText(status),
                      style: AppText.caption,
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              context.l10n.crashReportsDisclosure,
              style: AppText.caption,
            ),
          ),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.notifications_outlined,
                title: context.l10n.pushNotificationsTitle,
                subtitle: sl.isRegistered<PushService>()
                    ? null
                    : context.l10n.pushNotificationsStatusUnsupported,
                onTap: pushPlatformSupported
                    ? () =>
                          _onPushNotificationsChanged(!_pushNotificationsOn)
                    : null,
                trailing: ValueListenableBuilder<bool>(
                  valueListenable: PushOptOut.notifier,
                  builder: (_, optedOut, _) => Switch.adaptive(
                    value: !optedOut,
                    activeTrackColor: AppColors.accent,
                    activeThumbColor: AppColors.textPrimary,
                    inactiveTrackColor: AppColors.surface2,
                    inactiveThumbColor: AppColors.textSecondary,
                    onChanged: pushPlatformSupported
                        ? _onPushNotificationsChanged
                        : null,
                  ),
                ),
              ),
              if (sl.isRegistered<PushService>())
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: ValueListenableBuilder<PushStatus>(
                    valueListenable: sl<PushService>().status,
                    builder: (_, status, _) => Text(
                      _pushNotificationsStatusText(status),
                      style: AppText.caption,
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              context.l10n.pushNotificationsDisclosure,
              style: AppText.caption,
            ),
          ),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.shield_outlined,
                title: context.l10n.enableNSFWSources2,
                subtitle: context.l10n.showSourcesMarked18,
                onTap: _adultControlEnabled(_nsfw)
                    ? () => _onNsfwChanged(!_nsfw)
                    : null,
                trailing: Switch.adaptive(
                  value: _nsfw,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _adultControlEnabled(_nsfw)
                      ? _onNsfwChanged
                      : null,
                ),
              ),
              SettingsTile(
                icon: Icons.no_adult_content_outlined,
                title: context.l10n.adultCatalogue,
                subtitle: context.l10n.adultCatalogueSubtitle,
                onTap: _adultControlEnabled(_adultMeta)
                    ? () => _onAdultMetaChanged(!_adultMeta)
                    : null,
                // A checkbox, not a switch: this one gates a capability the
                // search screen then exposes as its own toggle, so it reads as
                // "allowed" rather than "on".
                trailing: Checkbox(
                  value: _adultMeta,
                  activeColor: AppColors.accent,
                  onChanged: _adultControlEnabled(_adultMeta)
                      ? (v) => _onAdultMetaChanged(v ?? false)
                      : null,
                ),
              ),
              // Live Activity exists only on iPhone: showing this on
              // Android/tvOS would promise a surface that is not there.
              if (localLiveActivityPlatformSupported)
              SettingsTile(
                icon: Icons.dynamic_form_outlined,
                title: context.l10n.liveActivityShowTitles,
                subtitle: context.l10n.liveActivityShowTitlesBody,
                onTap: () => _onLiveTitlesChanged(!_liveTitles),
                trailing: Switch.adaptive(
                  value: _liveTitles,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _onLiveTitlesChanged,
                ),
              ),
              // Siri/Spotlight exists only on iPhone (ronde 73).
              if (localLiveActivityPlatformSupported)
              SettingsTile(
                icon: Icons.search_outlined,
                title: context.l10n.siriSpotlightTitle,
                subtitle: context.l10n.siriSpotlightBody,
                onTap: () => _onSpotlightChanged(!_spotlight),
                trailing: Switch.adaptive(
                  value: _spotlight,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _onSpotlightChanged,
                ),
              ),
              // Continue widget titles (ronde 75): Android + iPhone.
              if (_widgetTileVisible)
              SettingsTile(
                icon: Icons.widgets_outlined,
                title: context.l10n.widgetShowTitles,
                subtitle: context.l10n.widgetShowTitlesBody,
                onTap: () => _onWidgetTitlesChanged(!_widgetTitles),
                trailing: Switch.adaptive(
                  value: _widgetTitles,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _onWidgetTitlesChanged,
                ),
              ),
              // Pin the Continue widget (Android launchers that
              // support it; iOS has no pin API — owner App Group
              // gate keeps the existing WidgetKit transport).
              if (_widgetPinVisible)
              SettingsTile(
                icon: Icons.add_to_home_screen_outlined,
                title: context.l10n.widgetAddTitle,
                subtitle:
                    '${context.l10n.widgetAddBody}\n$_widgetStatusText',
                onTap: _onAddWidget,
              ),
              // Share into Hutatsu: iOS Share Extension (ronde 75)
              // and Android ACTION_SEND share-target (Audit B1).
              if (localLiveActivityPlatformSupported ||
                  PlatformInfo.system().isAndroid)
              SettingsTile(
                icon: Icons.ios_share_outlined,
                title: context.l10n.shareExtensionTitle,
                subtitle: context.l10n.shareExtensionBody,
                onTap: () => _onShareExtChanged(!_shareExt),
                trailing: Switch.adaptive(
                  value: _shareExt,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _onShareExtChanged,
                ),
              ),
              if (localLiveActivityPlatformSupported ||
                  PlatformInfo.system().isAndroid)
              SettingsTile(
                icon: Icons.link_outlined,
                title: context.l10n.savedLinksTitle,
                subtitle: context.l10n.savedLinksEmpty,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SavedLinksScreen(),
                  ),
                ),
              ),
              // BGTaskScheduler exists only on iPhone (ronde 74);
              // the subtitle states that iOS timing is not
              // guaranteed instead of promising a schedule.
              if (_bgTilesVisible)
              SettingsTile(
                icon: Icons.schedule_outlined,
                title: context.l10n.bgTasksTitle,
                subtitle: context.l10n.bgTasksBody,
                onTap: () => _onBgTasksChanged(!_bgTasks),
                trailing: Switch.adaptive(
                  value: _bgTasks,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _onBgTasksChanged,
                ),
              ),
              if (_bgTilesVisible)
              SettingsTile(
                icon: Icons.wifi_outlined,
                title: context.l10n.bgWifiOnlyTitle,
                subtitle: context.l10n.bgWifiOnlyBody,
                onTap: () => _onBgWifiOnlyChanged(!_bgWifiOnly),
                trailing: Switch.adaptive(
                  value: _bgWifiOnly,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _onBgWifiOnlyChanged,
                ),
              ),
              SettingsTile(
                icon: Icons.extension_outlined,
                title: context.l10n.showNSFWSources,
                subtitle: context.l10n.adultAniyomiExtensions,
                onTap: _adultControlEnabled(_nsfwAni)
                    ? () => _onNsfwAniChanged(!_nsfwAni)
                    : null,
                trailing: Switch.adaptive(
                  value: _nsfwAni,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _adultControlEnabled(_nsfwAni)
                      ? _onNsfwAniChanged
                      : null,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              context.l10n.sourcesMarked18Hidden,
              style: AppText.caption,
            ),
          ),
        ],
      ),
    );
  }
}

/// Text-entry dialog for the OpenSubtitles API key. Returns the entered string
/// on save (empty clears the key) or null when dismissed. Owns its own
/// [TextEditingController] and disposes it on unmount (after the route's exit
/// animation) — avoids the "used after dispose" crash a caller-owned controller
/// disposed right after `await showDialog` would hit.
class _ApiKeyDialog extends StatefulWidget {
  const _ApiKeyDialog({required this.initial});
  final String initial;

  @override
  State<_ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(context.l10n.opensubtitlesAPIKey, style: AppText.headline),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            cursorColor: AppColors.accent,
            style: AppText.body.copyWith(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: context.l10n.apiKeyLabel,
              hintText: context.l10n.pasteYourKey,
            ),
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
          ),
          const SizedBox(height: 10),
          Text(
            context.l10n.createAFreeKeyAtOpensubtitlesComConsumers,
            style: AppText.caption,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            context.l10n.cancel,
            style: AppText.body.copyWith(color: AppColors.textSecondary),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: AppColors.textPrimary,
          ),
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(context.l10n.save),
        ),
      ],
    );
  }
}
