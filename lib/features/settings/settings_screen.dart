import 'buffer_cache_screen.dart';
import '../../core/ui/coach_mark_banner.dart';
import '../../core/ui/coach_marks.dart';
import 'dart:async';
import '../../core/theme/theme_controller.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_config.dart';
import '../../core/app_check/app_check_monitor.dart';
import '../../core/performance/performance_monitor.dart';
import '../../core/app_mode.dart';
import '../../core/metadata/streaming_providers.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/ui/streaming_prefs.dart';
import '../../core/zmode/metadata_provider_prefs.dart';
import '../../core/cache/media_cache.dart';
import '../../core/logging/app_logger.dart';
import '../../core/logging/crash_reports.dart';
import '../../core/logging/log_report_service.dart';
import '../player/in_app_mini_player.dart';
import '../player/player_screen.dart' show openSubtitleStyleSheet;
import '../player/shader_presets.dart';
import '../player/tv_exo_spike_screen.dart';
import '../../core/di/injector.dart';
import '../../core/platform/apple_tv.dart';
import '../../core/playback/external_player.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/mpv_quality_preset.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/remote_config/remote_config_service.dart';
import '../../core/notify/push_service.dart';
import '../watch_together/watch_presence_prefs.dart';
import '../../core/app_intents/spotlight_index.dart';
import '../../core/platform/platform_info.dart';
import '../share/open_link_service.dart';
import '../../core/widget/continue_widget_service.dart';
import '../../core/widget/home_widget_pin_service.dart';
import '../../core/widget/home_widget_status.dart';
import 'saved_links_screen.dart';
import '../../core/live_activity/local_live_activity.dart';
import '../../core/background/ios_background_tasks.dart';
import '../../core/download/download_prefs.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/profiles/viewer_profile_avatar.dart';
import '../../core/playback/search_prefs.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/aniyomi/aniyomi_provider.dart';
import '../../core/provider/cs_dns.dart';
import '../../core/provider/provider_manager.dart';
import 'appearance_screen.dart';
import 'accessibility_screen.dart';
import 'reader_settings_screen.dart';
import '../../core/provider/provider_downloader.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/storage/local_storage_health.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/eq_haptics_labels.dart';
import '../../l10n/l10n.dart';
import '../home/cubit/home_cubit.dart';
import '../../l10n/ui_strings.dart';
import '../../core/ui/subtitle_language_picker.dart';
import '../../core/theme/app_text.dart';
import '../../core/update/update_service.dart';
import '../update/update_dialog.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/settings_widgets.dart';
import '../../core/ui/settings_search_target.dart';
import '../downloads/download_location_screen.dart';
import '../../core/tv/tv_list_focusable.dart';

import '../../core/ui/dock_visibility.dart';
import '../../core/ui/team_section.dart';
import '../auth/account_screen.dart';
import 'contributors_screen.dart';
import 'support_screen.dart';
import '../auth/auth_cubit.dart';
import '../profiles/viewer_profiles_screen.dart';
import '../onboarding/how_it_works.dart';
import 'player_controls_screen.dart';
import 'connected_services_screen.dart';
import '../player/danmaku_provider.dart';
import 'danmaku_toggle_row.dart';
import '../player/danmaku_overlay.dart' show danmakuOptInCanEnable;
import 'plugin_settings_screen.dart';
import '../sources/settings_adult_gate.dart';
import '../../core/routing/settings_route.dart';
import 'settings_search_index.dart';
import 'cubit/settings_cubit.dart';
import '../../core/tv/tv_focusable.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'settings_entries.dart';
import 'hutatsu_plugin_install_banner.dart';
import '../../core/ui/haptics.dart';
import 'mode_preset_header.dart';

part 'settings_playback.dart';
part 'settings_storage.dart';
part 'settings_about.dart';
part 'settings_privacy.dart';
part 'settings_tv_pickers.dart';

/// Top-level Settings screen — a grouped list of cards mirroring the
/// iOS Settings look in our dark/coral language.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.showBackButton = false,
    this.actionTimeout = const Duration(seconds: 30),
    this.writeOverride,
  });

  final bool showBackButton;

  /// Deadline for the main-screen picker writes below. A hung prefs
  /// write must surface an honest error instead of a silent dead tap
  /// (P0 RB4 isi ulang 26); tests shrink it to prove the timeout path.
  final Duration actionTimeout;

  /// Test seam: replaces a picker write so hang/throw paths are
  /// provable without a hung Hive box. Null runs the real write.
  final Future<void> Function(Future<void> Function() write)? writeOverride;

  static Route<void> route({
    bool showBackButton = false,
    Rect? originRect,
    bool fromIcon = false,
    RouteSettings? settings,
  }) => SettingsContainerExpandRoute<void>(
    originRect: originRect,
    fromIcon: fromIcon,
    builder: (_) => SettingsScreen(showBackButton: showBackButton),
    settings: settings,
  );

  /// Test hook: forces the Android/iOS-only "TV remote" entry on or off.
  /// [Platform] cannot be faked in widget tests. Null uses the real platform.
  @visibleForTesting
  static bool? debugShowTvRemoteEntry;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Opt-in in-app DNS-over-HTTPS for CloudStream sources (Android-only). Loaded
  // from native on open; CsDns.off (default) until then.
  int _dnsChoice = CsDns.off;

  /// One busy flag for every main-screen picker write + log report:
  /// while a write is in flight the other entries refuse to open, so
  /// a choice is never silently dropped or raced (isi ulang 26).
  bool _mainWriteBusy = false;

  void _showMainWriteError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.l10n.somethingWentWrong)),
      );
  }

  /// Deadline + busy + honest error for a picker write. Returns
  /// whether the write landed; callers only refresh their row then.
  Future<bool> _runMainWrite(Future<void> Function() write) async {
    if (_mainWriteBusy) return false;
    setState(() => _mainWriteBusy = true);
    try {
      await (widget.writeOverride?.call(write) ?? write())
          .timeout(widget.actionTimeout);
      return true;
    } catch (_) {
      _showMainWriteError();
      return false;
    } finally {
      if (mounted) setState(() => _mainWriteBusy = false);
    }
  }

  final TextEditingController _searchCtrl = TextEditingController();
  // Search text + which section's sub-page is open. Held in a Cubit so the
  // drill-down/search state is testable; the async prefs mirror below
  // (_dnsChoice) and subtitle refreshes stay local setState.
  late final SettingsCubit _settingsCubit = SettingsCubit();
  final GlobalKey _switcherKey = GlobalKey();
  Rect? _sectionOriginRect;

  /// Nested navigator for TV leaf screens (Playback, Downloads, …) so they
  /// stay in the content pane beside the left rail instead of covering it.
  final List<_TvSettingsLeaf> _tvLeaves = [];

  /// Key of that nested navigator, so Back can pop a screen a leaf pushed
  /// on top of itself (Providers → CloudStream) before removing the leaf.
  final GlobalKey<NavigatorState> _tvNavKey = GlobalKey<NavigatorState>();

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  /// The metadata rows show the CURRENT provider, and it can now be changed
  /// from outside this screen (the Home wordmark shortcut). Without this the
  /// rows kept whatever they read when the screen was built and only caught
  /// up when their own picker ran.
  void _onProviderChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    MetadataProviderPrefs.revision.addListener(_onProviderChanged);
    if (Platform.isAndroid) {
      CsDns.get()
          .then((c) {
            if (mounted) setState(() => _dnsChoice = c);
          })
          .catchError((_) {
            // Keep the default choice; a failed native read must not
            // surface as an unhandled error on open (isi ulang 26).
          });
    }
  }

  @override
  void dispose() {
    MetadataProviderPrefs.revision.removeListener(_onProviderChanged);
    _searchCtrl.dispose();
    _settingsCubit.close();
    for (final leaf in _tvLeaves) {
      if (!leaf.done.isCompleted) leaf.done.complete();
    }
    _tvLeaves.clear();
    dockHiddenBySection.value = false; // never leave the dock stuck hidden
    shellBackIntercepted.value = false;
    super.dispose();
  }

  ProviderRegistry get _registry => sl<ProviderRegistry>();

  Rect? _originFor(BuildContext rowContext, {bool inSwitcher = false}) =>
      inSwitcher
      ? settingsOriginRect(
          rowContext,
          ancestor: _switcherKey.currentContext?.findRenderObject(),
        )
      : settingsNavigatorOriginRect(rowContext);

  Future<void> _push(Widget screen, {Rect? originRect}) =>
      _pushBuilder((_) => screen, originRect: originRect);

  /// Pushes onto the TV nested navigator (or the root navigator on phone).
  /// [builder] is re-invoked when Settings rebuilds so section pages stay fresh.
  Future<void> _pushBuilder(
    Widget Function(BuildContext context) builder, {
    Rect? originRect,
  }) {
    if (_isTv) {
      final nav = _tvNavKey.currentState;
      if (nav != null) {
        Route<dynamic>? top;
        nav.popUntil((route) {
          top = route;
          return true;
        });
        // Ignore rapid OK double-taps while the current TV leaf is opening.
        final currentTop = top;
        if (currentTop is TransitionRoute &&
            currentTop.animation?.status == AnimationStatus.forward) {
          return Future<void>.value();
        }
      }
      final done = Completer<void>();
      final key = UniqueKey();
      setState(() {
        _tvLeaves.add(
          _TvSettingsLeaf(
            key: key,
            builder: builder,
            done: done,
            originRect: originRect,
          ),
        );
      });
      _syncShellBackIntercept();
      return done.future;
    }
    return pushSettingsRoute<void>(
      context,
      AppRoutes.settingsLeafRoute(
        originRect: originRect,
        builder: builder,
      ),
    );
  }

  /// Pops the nested navigator's top route when a leaf pushed it with
  /// Navigator.push (it has no page). Returns whether it did.
  bool _popTvPagelessRoute() {
    final nav = _tvNavKey.currentState;
    if (nav == null) return false;
    Route<dynamic>? top;
    nav.popUntil((route) {
      top = route;
      return true;
    });
    if (top == null || top!.settings is Page) return false;
    nav.maybePop();
    return true;
  }

  void _removeTvLeaf(Page<dynamic> page) {
    final i = _tvLeaves.indexWhere((l) => l.key == page.key);
    if (i < 0) return;
    final leaf = _tvLeaves.removeAt(i);
    if (!leaf.done.isCompleted) leaf.done.complete();
  }

  /// Tell the TV/phone shell when Settings owns Back (section, search, or a
  /// nested leaf route on TV).
  void _syncShellBackIntercept({SettingsState? state}) {
    final s = state ?? _settingsCubit.state;
    final nestedCanPop = _isTv && _tvLeaves.isNotEmpty;
    shellBackIntercepted.value =
        s.openSection != null || s.query.isNotEmpty || nestedCanPop;
    if (!_isTv) {
      dockHiddenBySection.value = s.openSection != null;
    }
  }

  /// TV multi-item section list — same Material page push/pop as Playback.
  Widget _tvSectionPage(BuildContext context, String section) {
    final enabledCount = _registry.getAll().where((e) => e.enabled).length;
    final connectedCount = ConnectedServicesScreen.connectedTrackerCount;
    final items = _entriesBuilder(context.l10n).build(
      context: this.context,
      l10n: context.l10n,
      enabledCount: enabledCount,
      connectedCount: connectedCount,
    ).where((e) => e.section == section).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(settingsSectionTitle(context.l10n, section)),
      body: ListView(
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          SettingsCard(
            children: [
              for (var i = 0; i < items.length; i++)
                items[i].toTile(autofocus: i == 0),
            ],
          ),
        ],
      ),
    );
  }

  /// The metadata provider store is registered by `registerHutatsuMode`,
  /// which runs late in boot — and this screen is built eagerly as the dock's
  /// Profile tab. Guarded so it reads as the default rather than throwing if
  /// it is built first. Same guard `SourceRepository._domainOverride` uses.
  static MetadataProviderPrefs? get _providerPrefs =>
      sl.isRegistered<MetadataProviderPrefs>()
      ? sl<MetadataProviderPrefs>()
      : null;

  static String _animeProviderLabel() =>
      _providerPrefs?.anime == AnimeProvider.mal ? 'MyAnimeList' : 'AniList';

  static String _videoProviderLabel() =>
      _providerPrefs?.video == VideoProvider.simkl ? 'Simkl' : 'TMDB';

  /// MAL browsing works signed out (public reads), but the *list* does not.
  /// The switch-time toast only fires once, so someone who picked MAL months
  /// ago, or signed out since, gets no explanation for the missing list. Say
  /// it on the row instead, where it stays true.
  static bool get _malNeedsLogin =>
      _providerPrefs?.anime == AnimeProvider.mal &&
      !(sl.isRegistered<TrackerHub>() &&
          sl<TrackerHub>().connected.any(
            (t) => t.displayName.toLowerCase().contains('myanimelist'),
          ));

  /// Label for the title-language row. Romaji and Native are proper nouns for
  /// what they are, so only the third needs translating.
  String _titleLanguageLabel(AppLocalizations l10n) =>
      switch (_providerPrefs?.titleLanguage ?? TitleLanguage.english) {
        TitleLanguage.romaji => 'Romaji',
        TitleLanguage.english => 'English',
        TitleLanguage.native => l10n.titleLanguageNative,
      };

  /// Which of AniList's three titles to show. Seeded from the account on
  /// sign-in, so most people never open this.
  Future<void> _pickTitleLanguage() async {
    if (_mainWriteBusy) return;
    final prefs = _providerPrefs;
    if (prefs == null) return;
    final l10n = context.l10n;
    final options = TitleLanguage.values
        .map(
          (t) => (
            t,
            switch (t) {
              TitleLanguage.romaji => 'Romaji',
              TitleLanguage.english => 'English',
              TitleLanguage.native => l10n.titleLanguageNative,
            },
          ),
        )
        .toList();

    final TitleLanguage? picked;
    if (_isTv) {
      picked = await showDialog<TitleLanguage>(
        context: context,
        barrierColor: Colors.black54,
        builder: (ctx) => _TvOptionPicker<TitleLanguage>(
          title: ctx.l10n.titleLanguage,
          options: options,
          current: prefs.titleLanguage,
        ),
      );
    } else {
      picked = await showModalBottomSheet<TitleLanguage>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 14),
              Text(sheet.l10n.titleLanguage, style: AppText.headline),
              const SizedBox(height: 10),
              for (final t in TitleLanguage.values)
                ListTile(
                  title: Text(switch (t) {
                    TitleLanguage.romaji => 'Romaji',
                    TitleLanguage.english => 'English',
                    TitleLanguage.native => sheet.l10n.titleLanguageNative,
                  }, style: AppText.body),
                  trailing: prefs.titleLanguage == t
                      ? Icon(Icons.check_rounded, color: AppColors.accent)
                      : null,
                  onTap: () => Navigator.of(sheet).pop(t),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    }
    if (picked == null) return;
    final value = picked;
    await _runMainWrite(() => prefs.setTitleLanguage(value));
  }

  /// Send the diagnostic log straight to us, falling back to the share sheet.
  ///
  /// Sharing put the work on the reporter — find the file, pick an app, send it
  /// somewhere — so reports arrived as screen recordings with no log attached.
  /// This sends it in one tap and hands back a short code to quote.
  ///
  /// The fallback matters: the upload needs the Worker deployed AND a network,
  /// and where it can't reach (blocked networks, offline) the old behaviour is
  /// still there rather than a dead button.
  Future<void> _sendLogReport() async {
    if (_mainWriteBusy) return;
    final reporter = sl<LogReportService>();
    if (!reporter.configured) return _shareLogs();

    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(context.l10n.sendingReport)));

    setState(() => _mainWriteBusy = true);
    String? ref;
    try {
      ref = await reporter.send();
    } catch (_) {
      ref = null; // fall through to the share-sheet fallback below
    } finally {
      if (mounted) setState(() => _mainWriteBusy = false);
    }
    if (!mounted) return;
    messenger.clearSnackBars();
    if (ref == null) return _shareLogs();
    final reportRef = ref;

    await AppDialog.show<void>(
      context,
      title: context.l10n.reportSent,
      body: Text(context.l10n.reportSentBody(reportRef)),
      actions: [
        TvAlertAction(
          label: context.l10n.copy,
          onTap: () {
            Clipboard.setData(ClipboardData(text: reportRef))
                .catchError((_) {});
            Navigator.of(context, rootNavigator: true).pop();
          },
        ),
        TvAlertAction(
          label: context.l10n.ok,
          primary: true,
          autofocus: true,
          onTap: () => Navigator.of(context, rootNavigator: true).pop(),
        ),
      ],
    );
  }

  Future<void> _shareLogs() async {
    if (_mainWriteBusy) return;
    setState(() => _mainWriteBusy = true);
    try {
      final file = await AppLogger.instance
          .exportFile()
          .timeout(widget.actionTimeout);
      if (!mounted) return;
      if (file == null) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.couldNotExportLogs)),
          );
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: context.l10n.settingsHutatsuLogs,
        ),
      );
    } catch (_) {
      _showMainWriteError();
    } finally {
      if (mounted) setState(() => _mainWriteBusy = false);
    }
  }

  Future<void> _pickDns() async {
    if (_mainWriteBusy) return;
    final int? picked;
    if (_isTv) {
      picked = await showDialog<int>(
        context: context,
        barrierColor: Colors.black54,
        builder: (ctx) => _TvOptionPicker<int>(
          title: ctx.l10n.dns,
          options: CsDns.labels.entries.map((e) => (e.key, e.value)).toList(),
          current: _dnsChoice,
        ),
      );
    } else {
      picked = await showModalBottomSheet<int>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) {
          final sheetL10n = ctx.l10n;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textTertiary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(sheetL10n.dns, style: AppText.headline),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(sheetL10n.dnsBlurb, style: AppText.caption),
                  ),
                ),
                const Divider(color: AppColors.hairline, height: 1),
                for (final e in CsDns.labels.entries)
                  ListTile(
                    title: Text(e.value, style: AppText.body),
                    trailing: e.key == _dnsChoice
                        ? Icon(Icons.check_rounded, color: AppColors.accent)
                        : null,
                    onTap: () => Navigator.pop(ctx, e.key),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
    }
    if (picked == null || picked == _dnsChoice) return;
    final value = picked;
    final ok = await _runMainWrite(() => CsDns.set(value));
    if (ok && mounted) setState(() => _dnsChoice = value);
  }

  /// Selects the TV keyboard presentation independently of result layout.
  Future<void> _pickTvSearchStyle() async {
    if (_mainWriteBusy) return;
    final prefs = sl<SearchPrefs>();
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => _TvOptionPicker<String>(
        title: context.l10n.settingsSearchStyle,
        options: [
          ('classic', context.l10n.batchDownloadClassic),
          ('new', context.l10n.settingsSearchStyleNew),
        ],
        current: prefs.tvSearchStyle,
      ),
    );
    if (selected == null) return;
    final ok = await _runMainWrite(() => prefs.setTvSearchStyle(selected));
    if (ok && mounted) setState(() {});
  }

  /// Picks the result layout independently of the TV keyboard style.
  Future<void> _pickSearchLayout() async {
    if (_mainWriteBusy) return;
    final prefs = sl<SearchPrefs>();
    final SearchLayout? picked;
    if (_isTv) {
      picked = await showDialog<SearchLayout>(
        context: context,
        barrierColor: Colors.black54,
        builder: (ctx) => _TvOptionPicker<SearchLayout>(
          title: ctx.l10n.searchLayout,
          options: SearchLayout.values
              .map((l) => (l, l.localizedLabel(ctx)))
              .toList(),
          current: prefs.layout,
        ),
      );
    } else {
      picked = await showModalBottomSheet<SearchLayout>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) {
          final sheetL10n = ctx.l10n;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textTertiary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      sheetL10n.searchLayout,
                      style: AppText.headline,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      sheetL10n.searchLayoutBlurb,
                      style: AppText.caption,
                    ),
                  ),
                ),
                const Divider(color: AppColors.hairline, height: 1),
                for (final l in SearchLayout.values)
                  ListTile(
                    title: Text(l.localizedLabel(ctx), style: AppText.body),
                    trailing: l == prefs.layout
                        ? Icon(Icons.check_rounded, color: AppColors.accent)
                        : null,
                    onTap: () => Navigator.pop(ctx, l),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
    }
    if (picked == null) return;
    final value = picked;
    final ok = await _runMainWrite(() => prefs.setLayout(value));
    if (ok && mounted) setState(() {});
  }

  Future<void> _pickBatchDownloadStyle() async {
    if (_mainWriteBusy) return;
    final prefs = sl<PlaybackPrefs>();
    final l10n = context.l10n;
    final options = <(String, String)>[
      ('classic', l10n.batchDownloadClassic),
      ('minimal', l10n.batchDownloadMinimal),
    ];
    final String? picked;
    if (_isTv) {
      picked = await showDialog<String>(
        context: context,
        barrierColor: Colors.black54,
        builder: (ctx) => _TvOptionPicker<String>(
          title: ctx.l10n.batchDownloadStyle,
          options: options,
          current: prefs.batchDownloadStyle,
        ),
      );
    } else {
      picked = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) {
          final sheetL10n = ctx.l10n;
          final sheetOptions = <(String, String, String)>[
            (
              'classic',
              sheetL10n.batchDownloadClassic,
              sheetL10n.batchDownloadClassicBlurb,
            ),
            (
              'minimal',
              sheetL10n.batchDownloadMinimal,
              sheetL10n.batchDownloadMinimalBlurb,
            ),
          ];
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textTertiary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      sheetL10n.batchDownloadStyle,
                      style: AppText.headline,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      sheetL10n.batchDownloadStyleBlurb,
                      style: AppText.caption,
                    ),
                  ),
                ),
                const Divider(color: AppColors.hairline, height: 1),
                for (final o in sheetOptions)
                  ListTile(
                    title: Text(o.$2, style: AppText.body),
                    subtitle: Text(o.$3, style: AppText.caption),
                    trailing: o.$1 == prefs.batchDownloadStyle
                        ? Icon(Icons.check_rounded, color: AppColors.accent)
                        : null,
                    onTap: () => Navigator.pop(ctx, o.$1),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
    }
    if (picked == null) return;
    final value = picked;
    final ok = await _runMainWrite(
      () => prefs.setBatchDownloadStyle(value),
    );
    if (ok && mounted) setState(() {});
  }

  /// Which country's streaming catalogue to browse.
  ///
  /// A service's shelf differs per country, so the wrong region silently shows
  /// titles the user cannot get — which is why this is a visible setting and
  /// not only a locale guess.
  Future<void> _pickStreamingRegion() async {
    if (_mainWriteBusy) return;
    final current = StreamingPrefs.region;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final code in kStreamingRegions)
              ListTile(
                title: Text(code, style: AppText.body),
                trailing: code == current
                    ? Icon(Icons.check_rounded, color: AppColors.accent)
                    : null,
                onTap: () => Navigator.pop(ctx, code),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == current) return;
    final ok = await _runMainWrite(() => StreamingPrefs.setRegion(picked));
    if (!ok) return;
    // The cached provider list is per region; leaving it would show the old
    // country's services under the new country's name.
    try {
      if (sl.isRegistered<StreamingProvidersService>()) {
        sl<StreamingProvidersService>().clearCache();
      }
    } catch (_) {
      _showMainWriteError();
    }
    if (mounted) setState(() {});
  }

  /// Viewer, account, and external services each have their own destination.
  Widget _accountCard(BuildContext context, List<SettingsEntry> entries) {
    final services = entries
        .where((entry) => entry.section == SettingsSection.account)
        .toList();
    final profiles = sl<ViewerProfileStore>();
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, auth) => ValueListenableBuilder<ViewerProfile?>(
        valueListenable: profiles.active,
        builder: (context, active, _) {
          final profile = active ?? profiles.activeProfile;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SettingsCard(
              radius: 26,
              children: [
                Builder(
                  builder: (rowContext) => SettingsTile(
                    onTap: () => _push(
                      ViewerProfilesScreen(onSwitchProfile: _openProfilePicker),
                      originRect: _originFor(rowContext),
                    ),
                    autofocus: _isTv,
                    icon: Icons.people_outline_rounded,
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor: viewerProfileAvatarColor(profile.avatar),
                      child: ProfileAvatarFace(
                        profile: profile,
                        photoUrl: ImageUrl.fromNullable(profilePhotoForFace(
                          profile: profile,
                          accountPhotoUrl: auth.avatarUrl,
                        )),
                        iconSize: 19,
                        photoDiameter: 34,
                      ),
                    ),
                    title: context.l10n.settingsProfiles,
                    subtitle: context.l10n.settingsWatchingAs(profile.name),
                  ),
                ),
                _accountTile(auth),
                // Build every account entry; .single would throw if the
                // section ever holds more than one.
                for (final entry in services) entry.toTile(),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openProfilePicker() {
    const picker = ViewerProfilesScreen(selectionOnly: true);
    if (_isTv) {
      _push(picker);
      return;
    }
    // NOT pushSettingsRoute: its guard drops the push when this Settings
    // route is no longer current — and by the time the profile-manager
    // callback fires, Settings is already covered by the manager route, so
    // the picker never opened (CI run #7: 0 widgets with text
    // "Who's watching?"). A direct push is safe here: ProfilePickerRoute
    // has a zero transition duration, so a double-tap cannot stack two
    // pickers the way the guard was written to prevent. Do not weaken the
    // guard itself — every other pushSettingsRoute caller still needs it.
    Navigator.of(context).push<void>(
      AppRoutes.profilePickerRoute(reduceMotion: MediaQuery.disableAnimationsOf(context),
        builder: (_) => picker,
      ),
    );
  }

  Widget _accountTile(AuthState auth) => Builder(
    builder: (rowContext) => SettingsTile(
      icon: Icons.manage_accounts_outlined,
      title: context.l10n.hutatsuAccount,
      subtitle: auth.isLoggedIn
          ? AccountScreen.statusLabel(context, auth)
          : context.l10n.settingsSignInToSync,
      onTap: () =>
          _push(const AccountScreen(), originRect: _originFor(rowContext)),
    ),
  );


  /// Live "Search settings" field — filters every setting as you type
  /// (title, description and keyword synonyms), Samsung-style. A clear (×)
  /// button appears once there's a query.
  Widget _searchField(String query) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
      child: Row(
        children: [
          const Icon(
            Icons.search_rounded,
            color: AppColors.textTertiary,
            size: 20,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => _settingsCubit.setQuery(v.trim()),
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              cursorColor: AppColors.accent,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isCollapsed: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
                border: InputBorder.none,
                hintText: context.l10n.settingsSearchHint,
                hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
              ),
            ),
          ),
          if (query.isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                _searchCtrl.clear();
                _settingsCubit.setQuery('');
                FocusScope.of(context).unfocus();
              },
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(
                  Icons.close_rounded,
                  color: AppColors.textSecondary,
                  size: 18,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  /// Shared entry list for phone and TV. Visibility gates use [_isTv],
  /// [Platform.isAndroid], and [isAppleTv] so one catalog drives both hubs.
  /// Wires the extracted [SettingsEntriesBuilder] to this state's fields
  /// and callbacks (god-file split round 1).
  SettingsEntriesBuilder _entriesBuilder(AppLocalizations l10n) =>
      SettingsEntriesBuilder(
        isTv: _isTv,
        dnsChoice: _dnsChoice,
        showTvRemoteEntry: SettingsScreen.debugShowTvRemoteEntry,
        animeProviderLabel: _animeProviderLabel(),
        videoProviderLabel: _videoProviderLabel(),
        titleLanguageLabel: _titleLanguageLabel(l10n),
        malNeedsLogin: _malNeedsLogin,
        push: _push,
        originFor: _originFor,
        pickTitleLanguage: _pickTitleLanguage,
        pickDns: _pickDns,
        pickTvSearchStyle: _pickTvSearchStyle,
        pickSearchLayout: _pickSearchLayout,
        pickBatchDownloadStyle: _pickBatchDownloadStyle,
        pickStreamingRegion: _pickStreamingRegion,
        sendLogReport: _sendLogReport,
        onRefresh: () {
          if (mounted) setState(() {});
        },
        isMounted: () => mounted,
        playbackScreen: const PlaybackSettingsScreen(),
        storageScreen: const StorageSettingsScreen(),
        aboutScreen: const AboutSettingsScreen(),
        privacyScreen: const PrivacySettingsScreen(),
        pluginsScreen: const PluginSettingsScreen(),
      );

  @override
  Widget build(BuildContext context) {
    final enabledCount = _registry.getAll().where((e) => e.enabled).length;
    final l10n = context.l10n;
    final connectedCount = ConnectedServicesScreen.connectedTrackerCount;

    // Single source of truth for both the grouped list and the search filter.
    final entries = _entriesBuilder(l10n).build(
      context: this.context,
      l10n: l10n,
      enabledCount: enabledCount,
      connectedCount: connectedCount,
    );

    if (!_isTv) {
      // Screens paint AppColors directly at build time, so rebuild the hub
      // whenever the theme's mutable colours change; otherwise the section
      // you just edited keeps its old background until the app restarts.
      return ValueListenableBuilder<int>(
        valueListenable: ThemeController.revision,
        builder: (_, _, _) => _buildHub(entries),
      );
    }
    final hub = _buildHub(entries);

    // Nested navigator keeps leaf settings beside the left rail. An outer
    // PopScope owns system/TV Back (NavigatorPopHandler alone was unreliable
    // once the shell stood down on [shellBackIntercepted]).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // A screen a leaf pushed itself has no page of its own; removing the
        // leaf would take it and the leaf away together (two screens back).
        if (_popTvPagelessRoute()) return;
        if (_tvLeaves.isNotEmpty) {
          setState(() {
            final leaf = _tvLeaves.removeLast();
            if (!leaf.done.isCompleted) leaf.done.complete();
          });
          _syncShellBackIntercept();
          return;
        }
        // Phone-style in-hub section/search (TV sections are nested pages).
        final s = _settingsCubit.state;
        if (s.openSection != null) {
          _settingsCubit.back();
          return;
        }
        if (s.query.isNotEmpty) {
          _searchCtrl.clear();
          _settingsCubit.setQuery('');
        }
      },
      child: Navigator(
        key: _tvNavKey,
        pages: [
          MaterialPage<void>(key: const ValueKey('settings-hub'), child: hub),
          for (final leaf in _tvLeaves)
            SettingsContainerExpandPage<void>(
              key: leaf.key,
              name: leaf.key.toString(),
              originRect: leaf.originRect,
              child: Builder(builder: leaf.builder),
            ),
        ],
        onDidRemovePage: (page) {
          setState(() => _removeTvLeaf(page));
          _syncShellBackIntercept();
        },
      ),
    );
  }

  Widget _buildHub(List<SettingsEntry> entries) {
    return BlocConsumer<SettingsCubit, SettingsState>(
      bloc: _settingsCubit,
      // Hide the shell's floating dock while a section sub-page is open, so
      // it reads as a full page. The shell also gates on the active tab.
      listener: (context, s) {
        _syncShellBackIntercept(state: s);
      },
      builder: (context, s) {
        final section = s.openSection;
        final query = s.query;
        final children = <Widget>[];
        if (section != null) {
          // Drill-down: a back header, then just this section's rows
          // (lead row accent-tinted). Pushed Settings puts the header in
          // its persistent AppBar above the scroll view so height stays fixed.
          final items = entries.where((e) => e.section == section).toList();
          if (!widget.showBackButton) children.add(_sectionHeader(section));
          children.addAll(_groupedRows(items));
        } else {
          if (!widget.showBackButton) {
            children.add(
              Padding(
                padding: EdgeInsets.fromLTRB(
                  _isTv ? 56 : 20,
                  _isTv ? 24 : 12,
                  _isTv ? 48 : 20,
                  _isTv ? 16 : 14,
                ),
                child: _settingsWordmark(size: _isTv ? 34 : 30),
              ),
            );
          }
          if (!_isTv) children.add(_searchField(query));
          if (query.isEmpty) children.add(const ModePresetHeader());
          if (query.isEmpty) {
            children.add(
              CoachMarkBanner(
                def: CoachMarkRegistry.settingsSearch,
                title: context.l10n.coachMarkSettingsSearchTitle,
                body: context.l10n.coachMarkSettingsSearchBody,
                padding: EdgeInsets.fromLTRB(
                  _isTv ? 56 : 20,
                  0,
                  _isTv ? 48 : 20,
                  12,
                ),
              ),
            );
            // Browse view: identity rows followed by the settings categories.
            children
              ..add(_accountCard(context, entries))
              ..addAll(_categoryRows(entries));
          } else {
            // Search includes the account and matches across all categories.
            children.addAll(_buildSettingsList(entries, query));
          }
        }
        final scrollView = CustomScrollView(
          key: widget.showBackButton ? null : ValueKey(section ?? '_root'),
          slivers: [
            SliverPadding(
              // Bottom: clear the floating dock (its height arrives as
              // MediaQuery bottom padding thanks to extendBody).
              padding: EdgeInsets.only(
                bottom: 24 + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverList.list(children: children),
            ),
          ],
        );
        final Widget switcherChild = widget.showBackButton
            ? _buildPushedPage(
                context,
                key: ValueKey(section ?? '_root'),
                title: section != null
                    ? settingsSectionTitle(context.l10n, section)
                    : context.l10n.settingsTitle,
                onBack: section != null ? _settingsCubit.back : null,
                scrollView: scrollView,
              )
            : scrollView;
        return Scaffold(
          backgroundColor: AppColors.bg,
          body: SafeArea(
            top: !widget.showBackButton,
            bottom: false,
            child: PopScope(
              // Phone: top level with no search → back leaves Settings.
              // TV: the outer PopScope around the nested Navigator owns Back
              // (leaves + sections); this one must not also fire cubit.back().
              canPop: !_isTv && section == null && query.isEmpty,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop || _isTv) return;
                if (section != null) {
                  _settingsCubit.back();
                } else if (query.isNotEmpty) {
                  _searchCtrl.clear();
                  _settingsCubit.setQuery('');
                  FocusScope.of(context).unfocus();
                }
              },
            // Origin-anchored container expand/collapse matching pushed
            // Settings sub-pages. Keyed by which "page" is showing so the
            // switcher animates category↔section but NOT search-as-you-type.
            child: SettingsContainerExpandSwitcher(
              key: _switcherKey,
              isRoot: section == null,
              pageKey: ValueKey(section ?? '_root'),
              originRect: _sectionOriginRect,
              child: switcherChild,
            ),
            ),
          ),
        );
      },
    );
  }

  /// Wraps a pushed Settings page (`showBackButton: true`) with its own fixed
  /// [settingsAppBar] inside the animated switcher child so drilling between
  /// root and section never removes an outer AppBar or jumps the list by 56px.
  Widget _buildPushedPage(
    BuildContext context, {
    required Key key,
    required String title,
    required VoidCallback? onBack,
    required Widget scrollView,
  }) {
    final bar = settingsAppBar(title, onBack: onBack);
    final barHeight =
        bar.preferredSize.height + MediaQuery.paddingOf(context).top;
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: barHeight,
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: bar,
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: scrollView,
          ),
        ),
      ],
    );
  }

  static const _sectionOrder = SettingsSection.order;

  /// Renders [entries] grouped by section. When there's a query, only matching
  /// entries survive; sections that end up empty are dropped, and an empty
  /// result shows a "no matches" line.
  List<Widget> _buildSettingsList(List<SettingsEntry> entries, String query) {
    final q = query.trim().toLowerCase();
    final out = <Widget>[];
    var first = true;
    // Settings that live inside a sub-page aren't in [entries], so a search
    // could only ever return the category row. Each leaf names its category by
    // id; that row supplies the icon and the tap, so a hit opens the page
    // holding the setting. Leaf titles come from l10n, so they match and read
    // in the same language as the rest of the results.
    final l10n = context.l10n;
    final byId = {
      for (final e in entries)
        if (e.id != null) e.id!: e,
    };
    final leaves = q.isEmpty
        ? const <SettingsLeaf>[]
        : settingsLeaves
              .where(
                (l) =>
                    l.matches(q, l10n) &&
                    byId.containsKey(l.parentId) &&
                    (!l.iosOnly || localLiveActivityPlatformSupported),
              )
              .toList();
    for (final section in _sectionOrder) {
      final items = entries
          .where((e) => e.section == section && (q.isEmpty || e.matches(q)))
          .toList();
      final hits = leaves
          .where((l) => byId[l.parentId]!.section == section)
          .toList();
      if (items.isEmpty && hits.isEmpty) continue;
      if (section != SettingsSection.account) {
        out.add(
          SettingsSectionLabel(
            settingsSectionTitle(context.l10n, section),
            first: first,
            color: AppColors.textSecondary,
          ),
        );
        first = false;
      }
      out.add(
        SettingsCard(
          children: [
            for (var i = 0; i < items.length; i++) items[i].toTile(),
            for (var i = 0; i < hits.length; i++)
              _leafTile(hits[i], byId[hits[i].parentId]!, l10n),
          ],
        ),
      );
    }
    if ([
      l10n.hutatsuAccount,
      l10n.syncLibraryToCloud,
      l10n.backupAndRestore,
      l10n.pairATV,
      l10n.signIn,
      l10n.logOut,
      'cloud sync library upload backup restore account',
    ].any((label) => settingsSearchMatches(q, label))) {
      out.insert(
        0,
        BlocBuilder<AuthCubit, AuthState>(
          builder: (context, auth) =>
              SettingsCard(children: [_accountTile(auth)]),
        ),
      );
    }
    if (out.isEmpty) {
      out.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 40, 22, 40),
          child: Center(
            child: Text(
              context.l10n.settingsNoMatch(_searchCtrl.text),
              style: AppText.body.copyWith(color: AppColors.textTertiary),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _leafTile(
    SettingsLeaf leaf,
    SettingsEntry parent,
    AppLocalizations l10n,
  ) => Builder(
    builder: (rowContext) => SettingsTile(
      icon: parent.icon,
      title: leaf.title(l10n),
      subtitle: parent.title,
      onTap: () => _openLeaf(leaf, parent, l10n, rowContext: rowContext),
    ),
  );

  Future<void> _openLeaf(
    SettingsLeaf leaf,
    SettingsEntry parent,
    AppLocalizations l10n, {
    required BuildContext rowContext,
  }) async {
    final title = leaf.title(l10n);
    final Widget? page = switch (leaf.parentId) {
      LeafParent.playback => const PlaybackSettingsScreen(),
      LeafParent.reader => const ReaderSettingsScreen(),
      LeafParent.appearance => const AppearanceScreen(),
      LeafParent.accessibility => const AccessibilityScreen(),
      LeafParent.privacy => const PrivacySettingsScreen(),
      LeafParent.plugins => const PluginSettingsScreen(),
      LeafParent.storage => const StorageSettingsScreen(),
      LeafParent.downloads when !_isTv => const DownloadLocationScreen(),
      _ => null,
    };
    if (page == null) {
      if (parent.onTapContext != null) {
        parent.onTapContext!(rowContext);
      } else {
        parent.onTap?.call();
      }
      return;
    }
    final origin = _originFor(rowContext);
    FocusScope.of(context).unfocus();
    await _push(
      SettingsSearchTarget(title: title, child: page),
      originRect: origin,
    );
    if (mounted) setState(() {});
  }

  /// One tappable row per section (browse view). Each drills into the section's
  /// sub-page. Built from the same [entries], so counts/conditionals stay in
  /// sync — an empty section (e.g. all-Android entries on iOS) is skipped.
  List<Widget> _categoryRows(List<SettingsEntry> entries) {
    final tiles = <Widget>[];
    for (final section in _sectionOrder) {
      if (section == SettingsSection.account) continue;
      final items = entries.where((e) => e.section == section).toList();
      if (items.isEmpty) continue;
      tiles.add(_categoryTile(section, items));
    }
    return [SettingsCard(radius: 26, children: tiles)];
  }

  Widget _categoryTile(String section, List<SettingsEntry> items) {
    final l10n = context.l10n;
    final summary = settingsSectionSummary(l10n, section);
    return Builder(
      builder: (rowContext) => SettingsTile(
        icon: settingsSectionIcon(section),
        title: settingsSectionTitle(l10n, section),
        subtitle: summary,
        // Single-destination sections open directly. Multi-item sections use
        // the in-hub drill-down on phone and the nested navigator on TV.
        onTap: items.length == 1
            ? () {
                final first = items.first;
                if (first.onTapContext != null) {
                  first.onTapContext!(rowContext);
                } else {
                  first.onTap?.call();
                }
              }
            : () {
                if (_isTv) {
                  _pushBuilder(
                    (ctx) => _tvSectionPage(ctx, section),
                    originRect: _originFor(rowContext),
                  );
                } else {
                  _sectionOriginRect = _originFor(rowContext, inSwitcher: true);
                  _settingsCubit.open(section);
                }
              },
      ),
    );
  }

  /// A section's rows, split into cards under their [SettingsEntry.group]
  /// headings. A section whose rows carry no group renders as one card, which
  /// is what every section did before groups existed.
  List<Widget> _groupedRows(List<SettingsEntry> items) {
    if (items.every((e) => e.group == null)) {
      return [
        SettingsCard(
          children: [
            for (var i = 0; i < items.length; i++)
              items[i].toTile(autofocus: _isTv && i == 0),
          ],
        ),
      ];
    }
    final out = <Widget>[];
    String? current;
    var block = <SettingsEntry>[];
    var first = true;

    void flush() {
      if (block.isEmpty) return;
      if (current != null) {
        out.add(
          SettingsSectionLabel(
            current,
            first: first,
            color: AppColors.textSecondary,
          ),
        );
      }
      out.add(
        SettingsCard(
          children: [
            for (var i = 0; i < block.length; i++)
              block[i].toTile(autofocus: _isTv && first && i == 0),
          ],
        ),
      );
      first = false;
      block = <SettingsEntry>[];
    }

    for (final e in items) {
      if (e.group != current) {
        flush();
        current = e.group;
      }
      block.add(e);
    }
    flush();
    return out;
  }

  /// Compact app-bar-style header for a section sub-page: a small back chevron
  /// + an 18px title with a hairline underneath (replaces the oversized title).
  /// On TV, a D-pad Back control pops the section via [SettingsCubit.back].
  Widget _sectionHeader(String section) => Padding(
    padding: EdgeInsets.fromLTRB(_isTv ? 16 : 6, _isTv ? 8 : 4, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (_isTv)
              // Pop the section via cubit — don't Navigator.pop (that used to
              // bubble to the TV shell and leave the Settings tab entirely).
              TvFocusable(
                semanticLabel: context.l10n.back,
                onTap: _settingsCubit.back,
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.textPrimary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          context.l10n.back,
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: AppColors.textPrimary,
                  size: 18,
                ),
                onPressed: _settingsCubit.back,
              ),
            SizedBox(width: _isTv ? 12 : 2),
            Expanded(
              child: Text(
                settingsSectionTitle(context.l10n, section),
                style: AppText.headline.copyWith(
                  fontSize: _isTv ? 22 : 18,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Divider(height: 1, thickness: 1, color: AppColors.hairline),
        const SizedBox(height: 14),
      ],
    ),
  );

  Widget _settingsWordmark({required double size}) {
    return Text.rich(
      TextSpan(
        style: TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: size,
          letterSpacing: -0.5,
        ),
        children: [
          TextSpan(text: context.l10n.settingsTitle),
          TextSpan(
            text: '.',
            style: TextStyle(color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}

/// A TV leaf route stacked on the nested Settings navigator, with a [done]
/// future completed when the page is popped (so `await _push(...)` still works).
class _TvSettingsLeaf {
  _TvSettingsLeaf({
    required this.key,
    required this.builder,
    required this.done,
    this.originRect,
  });

  final LocalKey key;
  final Widget Function(BuildContext context) builder;
  final Completer<void> done;
  final Rect? originRect;
}

