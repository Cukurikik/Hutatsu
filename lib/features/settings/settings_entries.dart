import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/app_config.dart';
import '../../core/ui/data_saver_prefs.dart';
import '../../core/ui/streaming_prefs.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../home/home_catalogue_prefs.dart';
import '../../core/playback/search_prefs.dart';
import '../../core/provider/cloudstream_provider.dart';
import '../../core/provider/cs_dns.dart';
import '../companion/companion_settings_screen.dart';
import '../transfer/transfer_screen.dart';
import '../downloads/downloads_screen.dart';
import '../history/history_screen.dart';
import '../statistics/statistics_screen.dart';
import 'app_face_screen.dart';
import 'appearance_screen.dart';
import 'accessibility_screen.dart';
import 'poster_card_settings_screen.dart';
import 'home_rows_screen.dart';
import 'nav_tabs_screen.dart';
import 'reader_settings_screen.dart';
import 'data_saver_settings_screen.dart';
import '../reader/local_library_screen.dart';
import 'torrent_settings_screen.dart';
import '../../core/theme/app_colors.dart';
import '../../core/locale/app_language_picker.dart';
import '../../l10n/l10n.dart';
import '../../core/mode/content_mode.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../home/metadata_switch_sheet.dart';
import '../../l10n/ui_strings.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';
import '../auth/auth_cubit.dart';
import '../watch_together/ui/watch_party_lobby_screen.dart';
import '../watch_together/watch_together_controller.dart';
import '../notify/subscriptions_screen.dart';
import '../sources/source_health_dashboard_screen.dart';
import '../sources/source_setup_wizard_screen.dart';
import '../sources/source_health_screen.dart';
import '../sources/sources_screen.dart';
import '../sources/source_priority_screen.dart';
import '../plugins/plugins_screen.dart';
import 'connected_services_screen.dart';
import 'settings_search_index.dart';
import '../../core/settings/settings_section_groups.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A plain grey value shown at the row's trailing edge (before the chevron).
/// Used for e.g. "Rows", "Off", "2 linked". Extracted from the settings
/// screen state with [SettingsEntriesBuilder] (god-file split round 1).
class SettingsTrailingValue extends StatelessWidget {
  const SettingsTrailingValue(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        text,
        style: AppText.caption.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(width: 6),
      const Icon(
        Icons.chevron_right_rounded,
        color: AppColors.textTertiary,
        size: 20,
      ),
    ],
  );
}

/// One searchable settings row — the single source of truth for both the
/// grouped list and the "Search settings" filter.
class SettingsEntry {
  const SettingsEntry({
    required this.section,
    required this.icon,
    required this.title,
    this.id,
    this.subtitle,
    this.keywords = '',
    this.trailing,
    this.onTap,
    this.onTapContext,
    this.group,
  });

  final String section;

  /// Optional heading this row sits under inside its section's page. Purely
  /// presentational: rows with no group render exactly as they always have,
  /// in one card, and nothing about what a row DOES depends on this.
  final String? group;

  /// Stable [LeafParent] id, set only on rows whose sub-page holds settings
  /// listed in [settingsLeaves]. Titles are translated, so search results can't
  /// find their category row by name.
  final EntityId? id;
  final IconData icon;
  final String title;
  final String? subtitle;

  /// Extra search terms (synonyms) that never render but widen matches.
  final String keywords;
  final Widget? trailing;
  final VoidCallback? onTap;
  final void Function(BuildContext rowContext)? onTapContext;

  /// [q] is already lower-cased by the caller. Token/typo/diacritic
  /// matching is shared with the leaf index (settings_search_index).
  bool matches(String q) => settingsSearchMatches(
    q,
    '$title ${subtitle ?? ''} $keywords $section',
  );

  Widget toTile({bool iconAccent = false, bool autofocus = false}) {
    if (onTapContext == null) {
      return SettingsTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        trailing: trailing,
        onTap: onTap,
        iconAccent: iconAccent,
        autofocus: autofocus,
      );
    }
    return Builder(
      builder: (rowContext) => SettingsTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        trailing: trailing,
        onTap: () => onTapContext!(rowContext),
        iconAccent: iconAccent,
        autofocus: autofocus,
      ),
    );
  }
}


/// A settings-entry switch whose write cannot hang or throw silently:
/// deadline + busy (switch disabled while the write is in flight) +
/// honest snackbar, then a refresh so the shown value always comes
/// back from the store (P0 RB4 isi ulang 25). Each switch guards
/// itself; different toggles write different keys, so they do not
/// need one shared busy.
class GuardedSettingsSwitch extends StatefulWidget {
  const GuardedSettingsSwitch({
    super.key,
    required this.value,
    required this.onWrite,
    required this.onRefresh,
    this.actionTimeout = const Duration(seconds: 30),
    this.toggleWrite,
  });

  final bool value;
  final Future<void> Function(bool value) onWrite;
  final VoidCallback onRefresh;

  /// Deadline for the write; seam so tests prove the timeout path.
  final Duration actionTimeout;

  /// Test seam wrapping the write; null runs it directly.
  final Future<void> Function(Future<void> Function() write)? toggleWrite;

  @override
  State<GuardedSettingsSwitch> createState() => _GuardedSettingsSwitchState();
}

class _GuardedSettingsSwitchState extends State<GuardedSettingsSwitch> {
  bool _busy = false;

  Future<void> _changed(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await (widget.toggleWrite?.call(() => widget.onWrite(value)) ??
              widget.onWrite(value))
          .timeout(widget.actionTimeout);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.somethingWentWrong)),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onRefresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Switch.adaptive(
    value: widget.value,
    activeTrackColor: AppColors.accent,
    activeThumbColor: AppColors.textPrimary,
    inactiveTrackColor: AppColors.surface2,
    inactiveThumbColor: AppColors.textSecondary,
    onChanged: _busy ? null : _changed,
  );
}

/// Builds the searchable settings rows, extracted from the settings screen
/// state as its own class (god-file split round 1). Rows, order, text and
/// tap behaviour are unchanged; everything the state owned arrives as a
/// field/callback, including the four section screens that live in
/// `part` files of the settings library (passed in to avoid an import
/// cycle back into that library).
class SettingsEntriesBuilder {
  const SettingsEntriesBuilder({
    required this.isTv,
    required this.dnsChoice,
    required this.showTvRemoteEntry,
    required this.animeProviderLabel,
    required this.videoProviderLabel,
    required this.titleLanguageLabel,
    required this.malNeedsLogin,
    required this.push,
    required this.originFor,
    required this.pickTitleLanguage,
    required this.pickDns,
    required this.pickTvSearchStyle,
    required this.pickSearchLayout,
    required this.pickBatchDownloadStyle,
    required this.pickStreamingRegion,
    required this.sendLogReport,
    required this.onRefresh,
    required this.isMounted,
    required this.playbackScreen,
    required this.storageScreen,
    required this.aboutScreen,
    required this.privacyScreen,
    required this.pluginsScreen,
    this.actionTimeout = const Duration(seconds: 30),
    this.toggleWrite,
  });

  final bool isTv;
  final int dnsChoice;
  final bool? showTvRemoteEntry;
  final String animeProviderLabel;
  final String videoProviderLabel;
  final String titleLanguageLabel;
  final bool malNeedsLogin;
  final Future<void> Function(Widget screen, {Rect? originRect}) push;
  final Rect? Function(BuildContext rowContext, {bool inSwitcher}) originFor;
  final Future<void> Function() pickTitleLanguage;
  final Future<void> Function() pickDns;
  final Future<void> Function() pickTvSearchStyle;
  final Future<void> Function() pickSearchLayout;
  final Future<void> Function() pickBatchDownloadStyle;
  final Future<void> Function() pickStreamingRegion;
  final Future<void> Function() sendLogReport;
  final VoidCallback onRefresh;
  final bool Function() isMounted;
  final Widget playbackScreen;
  final Widget storageScreen;
  final Widget aboutScreen;
  final Widget privacyScreen;
  final Widget pluginsScreen;

  /// Deadline for entry toggle/catalogue/reset writes (isi ulang 25).
  final Duration actionTimeout;

  /// Test seam wrapping those writes; null runs them directly.
  final Future<void> Function(Future<void> Function() write)? toggleWrite;

  /// Catalogue/reset writes: deadline + honest error. No busy flag —
  /// both open from a modal sheet/dialog that already blocks a second
  /// tap until the choice is made.
  Future<void> _guardedEntryWrite(
    BuildContext context,
    Future<void> Function() write,
  ) async {
    try {
      await (toggleWrite?.call(write) ?? write()).timeout(actionTimeout);
      onRefresh();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.somethingWentWrong)),
          );
      }
    }
  }

  List<SettingsEntry> build({
    required BuildContext context,
    required AppLocalizations l10n,
    required int enabledCount,
    required int connectedCount,
  }) => [
    // Phone remote pairing: on TVs it lets a phone control this TV, on
    // phones it connects to a TV. Only Android and iOS have the native side.
    if (showTvRemoteEntry ??
        (Platform.isAndroid || Platform.isIOS))
      SettingsEntry(
        section: SettingsSection.account,
        icon: Icons.connected_tv_rounded,
        title: l10n.liveActivityTvRemote,
        subtitle: isTv
            ? l10n.settingsTvRemoteControlSubtitle
            : l10n.settingsTvRemoteConnectSubtitle,
        keywords: 'remote companion pairing bluetooth wifi tv',
        onTapContext: (rowContext) => push(
          const CompanionSettingsScreen(),
          originRect: originFor(rowContext),
        ),
      ),
    SettingsEntry(
      section: SettingsSection.account,
      icon: Icons.swap_horiz_rounded,
      title: l10n.transferTitle,
      subtitle: l10n.transferSubtitle,
      keywords: 'transfer move device phone tv lan qr library history profile',
      onTapContext: (rowContext) => push(
        const TransferScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.account,
      icon: Icons.link_rounded,
      title: settingsSectionTitle(l10n, SettingsSection.account),
      subtitle: connectedCount == 0
          ? l10n.settingsLinkService
          : l10n.settingsTrackersConnected(connectedCount),
      keywords:
          'anilist myanimelist mal simkl mangabaka discord tracker rich presence',
      onTapContext: (rowContext) async {
        await push(
          ConnectedServicesScreen(isTv: isTv),
          originRect: originFor(rowContext),
        );
        onRefresh();
      },
    ),
    if (WatchTogetherController.isEnabled)
      SettingsEntry(
        section: SettingsSection.watchParty,
        icon: Icons.groups_2_outlined,
        title: l10n.watchParty,
        subtitle: l10n.watchPartySubtitle,
        keywords: 'watch party together',
        onTapContext: (rowContext) {
          if (sl<AuthCubit>().state.user == null) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(l10n.signInToWatchTogether)));
            return;
          }
          push(
            const WatchPartyLobbyScreen(),
            originRect: originFor(rowContext),
          );
        },
      ),
    // Sources
    SettingsEntry(
      section: SettingsSection.sources,
      icon: Icons.dns_rounded,
      title: l10n.providers,
      subtitle: l10n.providersEnabledCount(enabledCount),
      keywords:
          'providers sources extensions plugins cloudstream aniyomi repository',
      onTapContext: (rowContext) async {
        await push(const SourcesScreen(), originRect: originFor(rowContext));
        onRefresh();
      },
    ),
    SettingsEntry(
      section: SettingsSection.sources,
      icon: Icons.extension_outlined,
      title: l10n.plugins,
      subtitle: l10n.settingsPluginsSubtitle,
      keywords:
          'plugins plugin extension declarative player reader metadata sync tracker lyrics cast theme accessibility backup notifications search',
      onTapContext: (rowContext) => push(
        const PluginsScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.sources,
      icon: Icons.low_priority_rounded,
      title: l10n.settingsSourcePriority,
      subtitle: l10n.settingsSourcePrioritySubtitle,
      keywords: 'source priority order auto resolve sweep anime movies tv',
      onTapContext: (rowContext) => push(
        const SourcePriorityScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.sources,
      icon: Icons.public_rounded,
      title: l10n.streamingRegion,
      subtitle: '${l10n.streamingRegionSubtitle} · ${StreamingPrefs.region}',
      keywords: 'streaming region country provider watch service catalogue',
      onTap: pickStreamingRegion,
    ),
    SettingsEntry(
      section: SettingsSection.sources,
      icon: Icons.checklist_rounded,
      title: l10n.settingsSourceSetupWizard,
      subtitle: l10n.settingsSourceSetupWizardSubtitle,
      keywords:
          'source setup wizard first install extensions health '
          'fallback order auto resolve',
      onTapContext: (rowContext) => push(
        const SourceSetupWizardScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.sources,
      icon: Icons.monitor_heart_outlined,
      title: l10n.settingsSourceHealthDashboard,
      subtitle: l10n.settingsSourceHealthDashboardSubtitle,
      keywords:
          'source health dashboard status latency last worked switch extensions',
      onTapContext: (rowContext) => push(
        const SourceHealthDashboardScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.sources,
      icon: Icons.health_and_safety_outlined,
      title: l10n.sourceHealth,
      subtitle: l10n.sourceHealthSubtitle,
      keywords: 'source health test working dead status check',
      onTapContext: (rowContext) => push(
        const SourceHealthScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    if (Platform.isAndroid) ...[
      SettingsEntry(
        section: SettingsSection.sources,
        icon: Icons.update_rounded,
        title: l10n.sourceUpdates,
        subtitle: l10n.sourceUpdatesSubtitle,
        keywords: 'source updates notify extensions upgrade',
        trailing: GuardedSettingsSwitch(
          value: sl<CloudStreamManager>().notifyUpdates,
          actionTimeout: actionTimeout,
          toggleWrite: toggleWrite,
          onWrite: (v) => sl<CloudStreamManager>().setNotifyUpdates(v),
          onRefresh: onRefresh,
        ),
      ),
      SettingsEntry(
        section: SettingsSection.sources,
        icon: Icons.autorenew_rounded,
        title: l10n.autoUpdateExtensions,
        subtitle: l10n.autoUpdateExtensionsSubtitle,
        keywords:
            'auto update extensions sources plugins automatic upgrade cloudstream aniyomi',
        trailing: GuardedSettingsSwitch(
          value: sl<PlaybackPrefs>().autoUpdateExtensions,
          actionTimeout: actionTimeout,
          toggleWrite: toggleWrite,
          onWrite: (v) => sl<PlaybackPrefs>().setAutoUpdateExtensions(v),
          onRefresh: onRefresh,
        ),
      ),
    ],
    // Playback & downloads
    SettingsEntry(
      section: SettingsSection.playback,
      id: EntityId(LeafParent.playback),
      icon: Icons.play_circle_outline,
      title: l10n.playback,
      subtitle: l10n.playbackSubtitle,
      keywords:
          'playback quality autoplay speed player decoder audio subtitle resume gesture',
      onTapContext: (rowContext) => push(
        playbackScreen,
        originRect: originFor(rowContext),
      ),
    ),
    // Manga/novel reader — phone only. TV has no reading surface.
    if (!isTv)
      SettingsEntry(
        section: SettingsSection.reading,
        id: EntityId(LeafParent.reader),
        icon: Icons.menu_book_outlined,
        title: l10n.reader,
        subtitle: l10n.readerSubtitle,
        keywords:
            'reader manga novel reading defaults fit direction fontsize theme orientation preload',
        onTapContext: (rowContext) => push(
          const ReaderSettingsScreen(),
          originRect: originFor(rowContext),
        ),
      ),
    if (!isTv)
      SettingsEntry(
        section: SettingsSection.reading,
        icon: Icons.library_books_outlined,
        title: l10n.localLibraryTitle,
        subtitle: l10n.localLibrarySubtitle,
        keywords: 'local library epub cbz pdf import book offline perpustakaan',
        onTapContext: (rowContext) => push(
          const LocalLibraryScreen(),
          originRect: originFor(rowContext),
        ),
      ),
    SettingsEntry(
      section: SettingsSection.history,
      icon: Icons.history_rounded,
      title: l10n.history,
      subtitle: l10n.historySubtitle,
      keywords: 'history watch watched continue recent resume',
      onTapContext: (rowContext) async {
        await push(const HistoryScreen(), originRect: originFor(rowContext));
        onRefresh();
      },
    ),
    SettingsEntry(
      section: SettingsSection.history,
      icon: Icons.bar_chart_rounded,
      title: l10n.statistics,
      subtitle: l10n.statisticsSubtitle,
      keywords: 'statistics stats wrapped streak genre activity',
      onTapContext: (rowContext) async {
        await push(
          const StatisticsScreen(),
          originRect: originFor(rowContext),
        );
        onRefresh();
      },
    ),
    SettingsEntry(
      section: SettingsSection.downloads,
      id: EntityId(LeafParent.downloads),
      icon: Icons.download_outlined,
      title: l10n.downloads,
      subtitle: isTv ? l10n.downloadsSubtitleTv : l10n.downloadsSubtitle,
      keywords: 'downloads offline episodes save manage',
      onTapContext: (rowContext) => push(
        const DownloadsScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.downloads,
      id: EntityId(LeafParent.storage),
      icon: Icons.sd_storage_outlined,
      title: l10n.storage,
      subtitle: l10n.storageSubtitle,
      keywords: 'storage space cache clear disk usage',
      onTapContext: (rowContext) => push(
        storageScreen,
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.downloads,
      icon: Icons.downloading_outlined,
      title: l10n.torrents,
      subtitle: l10n.torrentsSubtitle,
      keywords: 'torrent magnet streaming seed data wifi',
      onTapContext: (rowContext) => push(
        const TorrentSettingsScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.downloads,
      id: EntityId(LeafParent.dataSaver),
      icon: Icons.data_saver_on_outlined,
      title: l10n.dataSaver,
      subtitle: l10n.dataSaverSubtitle,
      keywords: 'data saver hemat kuota mobile wifi quality 480p bandwidth',
      trailing: SettingsTrailingValue(
        DataSaverPrefs.enabled ? l10n.on : l10n.off,
      ),
      onTapContext: (rowContext) => push(
        const DataSaverSettingsScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    // Interface & notifications
    SettingsEntry(
      section: SettingsSection.interface,
      id: EntityId(LeafParent.appearance),
      group: 'Look',
      icon: Icons.palette_outlined,
      title: l10n.settingsThemeColour,
      subtitle: l10n.settingsThemeColourSubtitle,
      keywords:
          'appearance accent colour color theme highlight personalise '
          'dark amoled black font type animation motion',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SettingsTrailingValue(themeAccentLabel(l10n)),
          const SizedBox(width: 10),
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.accent,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.hairline),
            ),
          ),
        ],
      ),
      onTapContext: (rowContext) => push(
        const AppearanceScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.interface,
      id: EntityId(LeafParent.accessibility),
      group: 'Look',
      icon: Icons.accessibility_new_outlined,
      title: l10n.accessibilityTitle,
      subtitle: l10n.accessibilitySubtitle,
      keywords:
          'accessibility a11y font size text bigger contrast motion '
          'reduce animation subtitle size captions vision',
      onTapContext: (rowContext) => push(
        const AccessibilityScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    if (!isTv)
      SettingsEntry(
        section: SettingsSection.interface,
        group: 'Look',
        icon: Icons.auto_awesome_outlined,
        title: l10n.settingsAppFace,
        subtitle: l10n.settingsAppFaceSubtitle,
        keywords:
            'app icon launcher splash startup animation hutatsu wordmark '
            'home banner card panels face',
        onTapContext: (rowContext) => push(
          const AppFaceScreen(),
          originRect: originFor(rowContext),
        ),
      ),
    SettingsEntry(
      section: SettingsSection.interface,
      group: 'Look',
      icon: Icons.view_carousel_outlined,
      title: l10n.settingsPosterCards,
      subtitle: l10n.settingsPosterCardsSubtitle,
      keywords:
          'poster landscape portrait wide badges quality sub dub '
          'score genre age 18 progress customize cards',
      onTapContext: (rowContext) => push(
        const PosterCardSettingsScreen(),
        originRect: originFor(rowContext),
      ),
    ),
    if (!isTv)
      SettingsEntry(
        section: SettingsSection.interface,
        group: 'Layout',
        icon: Icons.view_agenda_outlined,
        title: l10n.homeRows,
        subtitle: l10n.settingsHomeRowsSubtitle,
        keywords: 'home rows order hide show continue watching trending',
        onTapContext: (rowContext) => push(
          const HomeRowsScreen(),
          originRect: originFor(rowContext),
        ),
      ),
    if (!isTv)
      SettingsEntry(
        section: SettingsSection.interface,
        group: 'Layout',
        icon: Icons.dashboard_customize_outlined,
        title: l10n.navigationBar,
        subtitle: l10n.navigationBarSubtitle,
        keywords:
            'navigation bar tabs dock bottom reorder hide downloads '
            'history customise customize interface',
        onTapContext: (rowContext) => push(
          const NavTabsScreen(),
          originRect: originFor(rowContext),
        ),
      ),
    if (isTv)
      SettingsEntry(
        section: SettingsSection.interface,
        group: 'Layout',
        icon: Icons.keyboard_alt_outlined,
        title: l10n.settingsSearchStyle,
        subtitle: l10n.settingsSearchStyleSubtitle,
        keywords: 'tv search style keyboard classic new alphabet letters input',
        trailing: SettingsTrailingValue(
          sl<SearchPrefs>().tvSearchStyle == 'new' ? 'New' : 'Classic',
        ),
        onTap: pickTvSearchStyle,
      ),
    SettingsEntry(
      section: SettingsSection.interface,
      group: 'Layout',
      icon: Icons.grid_view_rounded,
      title: l10n.searchLayout,
      subtitle: l10n.settingsSearchLayoutSubtitle,
      keywords: 'search layout grid list results view interface',
      trailing: SettingsTrailingValue(sl<SearchPrefs>().layout.localizedLabel(context)),
      onTap: pickSearchLayout,
    ),
    SettingsEntry(
      section: SettingsSection.interface,
      group: 'Layout',
      icon: Icons.download_rounded,
      title: l10n.batchDownloadStyle,
      subtitle: l10n.settingsBatchDownloadStyleSubtitle,
      keywords:
          'batch download style sheet minimal classic wheel episodes multi',
      trailing: SettingsTrailingValue(
        sl<PlaybackPrefs>().batchDownloadStyle == 'minimal'
            ? l10n.batchDownloadMinimal
            : l10n.batchDownloadClassic,
      ),
      onTap: pickBatchDownloadStyle,
    ),
    SettingsEntry(
      section: SettingsSection.interface,
      group: 'Language',
      icon: Icons.translate_rounded,
      title: l10n.titleLanguage,
      subtitle: l10n.titleLanguageSubtitle,
      keywords: 'title language romaji english native japanese anilist name',
      trailing: SettingsTrailingValue(titleLanguageLabel),
      onTap: () async {
        await pickTitleLanguage();
        onRefresh();
      },
    ),
    // One row, both settings. Two rows opening the same sheet would lie about
    // what each opens, and the sheet is the Home wordmark's too — sharing it
    // is what keeps the two entry points from drifting apart.
    SettingsEntry(
      section: SettingsSection.interface,
      group: 'Language',
      icon: Icons.hub_outlined,
      title: l10n.metadata,
      subtitle: malNeedsLogin ? l10n.malLoginForLists : l10n.metadataSubtitle,
      // Every keyword both rows carried, so searching any one provider still
      // finds this.
      keywords:
          'anime manga novel metadata provider anilist mal myanimelist '
          'movie tv series tmdb simkl fallback catalogue',
      trailing: SettingsTrailingValue(
        HomeCataloguePrefs.stremioSelected
            ? 'Stremio'
            : HomeCataloguePrefs.sourceSelected
            ? l10n.settingsSourceCatalogue
            : '$animeProviderLabel · $videoProviderLabel',
      ),
      onTap: () async {
        final selection = await showMetadataSwitchSheet(
          context,
          sourceCatalogueSelected: HomeCataloguePrefs.sourceSelected,
          stremioCatalogueSelected: HomeCataloguePrefs.stremioSelected,
        );
        if (!isMounted() || selection == null) return;
        if (!context.mounted) return;
        final kind = switch (selection) {
          HomeCatalogueSelection.metadata => HomeCatalogueKind.metadata,
          HomeCatalogueSelection.source => HomeCatalogueKind.source,
          HomeCatalogueSelection.stremio => HomeCatalogueKind.stremio,
        };
        await _guardedEntryWrite(
          context,
          () => HomeCataloguePrefs.setCatalogue(
            sl<ContentModeCubit>().state,
            kind,
          ),
        );
      },
    ),
    SettingsEntry(
      section: SettingsSection.interface,
      group: 'Language',
      icon: Icons.language_rounded,
      title: l10n.appLanguage,
      subtitle: l10n.appLanguageSubtitle,
      keywords: l10n.appLanguageKeywords,
      trailing: SettingsTrailingValue(appLanguageValueLabel(context)),
      onTap: () async {
        if (isTv) {
          await pickAppLanguageTv(context);
        } else {
          await pickAppLanguagePhone(context);
        }
        onRefresh();
      },
    ),
    if (Platform.isAndroid)
      SettingsEntry(
        section: SettingsSection.notifications,
        icon: Icons.notifications_none_rounded,
        title: l10n.notifications,
        subtitle: l10n.notificationsSubtitle,
        keywords: 'notifications alerts new episode subscribe airing',
        onTapContext: (rowContext) => push(
          const SubscriptionsScreen(),
          originRect: originFor(rowContext),
        ),
      ),
    // Advanced
    if (Platform.isAndroid)
      SettingsEntry(
        section: SettingsSection.advanced,
        icon: Icons.vpn_lock_outlined,
        title: l10n.dns,
        subtitle: isTv
            ? (dnsChoice == CsDns.off
                  ? l10n.dnsOffTvSubtitle
                  : CsDns.labelFor(dnsChoice))
            : l10n.dnsSubtitle,
        keywords:
            'dns cloudflare google adguard quad9 isp block bypass private',
        trailing: SettingsTrailingValue(
          dnsChoice == CsDns.off ? l10n.off : CsDns.labelFor(dnsChoice),
        ),
        onTap: pickDns,
      ),
    // Links are for playing video; manga and novels open in the reader.
    if (sl<ContentModeCubit>().state == ContentMode.anime)
    SettingsEntry(
      section: SettingsSection.advanced,
      icon: Icons.list_alt_rounded,
      title: l10n.chooseLinkFirst,
      subtitle: l10n.chooseLinkFirstSubtitle,
      keywords: 'link mirror server choose pick sheet before play source list',
      trailing: GuardedSettingsSwitch(
        value: sl<PlaybackPrefs>().chooseLinkFirst,
        actionTimeout: actionTimeout,
        toggleWrite: toggleWrite,
        onWrite: (v) => sl<PlaybackPrefs>().setChooseLinkFirst(v),
        onRefresh: onRefresh,
      ),
    ),
    SettingsEntry(
      section: SettingsSection.advanced,
      id: EntityId(LeafParent.privacy),
      icon: Icons.shield_outlined,
      title: l10n.privacy,
      subtitle: l10n.privacySubtitle,
      keywords: 'privacy nsfw adult content hide 18',
      onTapContext: (rowContext) async {
        await push(
          privacyScreen,
          originRect: originFor(rowContext),
        );
        onRefresh();
      },
    ),
    SettingsEntry(
      section: SettingsSection.advanced,
      id: EntityId(LeafParent.plugins),
      icon: Icons.extension_outlined,
      title: l10n.plugins,
      subtitle: l10n.pluginsSubtitle,
      keywords:
          'plugin plugins extension player reader metadata sync '
          'install sideload index permissions',
      onTapContext: (rowContext) => push(
        pluginsScreen,
        originRect: originFor(rowContext),
      ),
    ),
    SettingsEntry(
      section: SettingsSection.advanced,
      icon: Icons.bug_report_outlined,
      title: l10n.shareLogs,
      subtitle: l10n.shareLogsSubtitle,
      keywords: 'logs share diagnostic debug bug report crash',
      onTap: sendLogReport,
    ),
    // About — a single destination holding the app info, contributors,
    // social links, updates, beta toggle and support (so the section opens
    // straight to it — no nested "About" sub-page).
    SettingsEntry(
      section: SettingsSection.about,
      icon: Icons.info_outline_rounded,
      title: l10n.about,
      subtitle: 'v$kAppVersion',
      keywords:
          'about version app info license developers credits team '
          'contributors social website github how it works guide '
          'check updates upgrade latest beta prerelease',
      onTapContext: (rowContext) => push(
        aboutScreen,
        originRect: originFor(rowContext),
      ),
    ),
    // UR8: per-section reset rows (whitelist-only, fail-closed).
    for (final group in settingsSectionGroups)
      if (group.resettable) _resetEntry(l10n, group),
  ];

  SettingsEntry _resetEntry(
          AppLocalizations l10n, SettingsSectionGroup group) =>
      SettingsEntry(
        section: group.section,
        icon: group.icon,
        title: l10n.settingsResetSection,
        subtitle: settingsSectionSummary(l10n, group.section),
        keywords: 'reset default restore section group',
        onTapContext: (rowContext) async {
          final profiles = sl<ViewerProfileStore>();
          final confirmed = await showDialog<bool>(
            context: rowContext,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppColors.surface,
              title: Text(l10n.settingsResetSectionTitle),
              content: Text(settingsSectionSummary(l10n, group.section)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(l10n.reset),
                ),
              ],
            ),
          );
          if (confirmed != true || !rowContext.mounted) return;
          SettingsResetBlock? block;
          var failed = false;
          try {
            Future<void> run() async {
              block = await resetSettingsSection(
                group.section,
                identityLoaded: profiles.isLoadedForCurrentUser,
                incognito: IncognitoMode.on,
              );
            }

            await (toggleWrite?.call(run) ?? run()).timeout(actionTimeout);
          } catch (_) {
            failed = true;
          }
          if (!rowContext.mounted) return;
          ScaffoldMessenger.of(rowContext).showSnackBar(
            SnackBar(
              content: Text(
                failed
                    ? l10n.somethingWentWrong
                    : block == null
                    ? l10n.settingsResetSectionDone
                    : l10n.settingsResetSectionLocked,
              ),
            ),
          );
          if (!failed && block == null) onRefresh();
        },
      );

}
