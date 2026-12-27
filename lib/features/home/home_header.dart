import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../l10n/l10n.dart';
import '../../core/announce/announcement.dart';
import '../../core/di/injector.dart';
import '../../core/notify/inbox_context.dart';
import '../../core/notify/inbox_gate.dart';
import '../../core/profiles/viewer_profile.dart';
import '../sources/source_picker_row_actions.dart';
import 'home_catalogue_prefs.dart';
import 'source_catalogue_home_content.dart';
import '../../core/ui/source_switcher.dart';
import '../../core/ui/dock_icons.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'home_header_actions.dart';

/// Home top bar (tabs, brand header, notification bell), extracted from
/// the home screen state as its own widget class (god-file split round 1).
/// Layout, focus order and text are unchanged; state dependencies arrive
/// as fields/callbacks.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    this.edgeBanner = false,
    required this.sourceCatalogueSelected,
    required this.sourceCatalogueSourceId,
    required this.sourceCatalogueController,
    required this.onOpenCataloguePicker,
    required this.onSelectCatalogueSource,
    required this.onBrowse,
    required this.isMounted,
  });

  final bool edgeBanner;
  final bool sourceCatalogueSelected;
  final SourceId? sourceCatalogueSourceId;
  final SourceCatalogueHomeController sourceCatalogueController;
  final Future<void> Function() onOpenCataloguePicker;
  final void Function(SourceId sourceId) onSelectCatalogueSource;
  final VoidCallback onBrowse;
  final bool Function() isMounted;

  @override
  Widget build(BuildContext context) =>
      _buildHeader(context, edgeBanner: edgeBanner);

  /// FOR YOU / BROWSE tabs in the middle of the Home top bar (reference).
  /// FOR YOU is this screen; BROWSE opens the existing browse destination
  /// (see [onBrowse]). Tapping FOR YOU while already here scrolls Home
  /// back to the top, like tapping the active dock tab. The active tab is
  /// white with a white underline; the inactive one is textSecondary —
  /// colour plus the underline, never colour alone.
  Widget _homeTabs(BuildContext context) {
    Widget tab({
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  letterSpacing: 0.8,
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  decoration: selected
                      ? TextDecoration.underline
                      : TextDecoration.none,
                  decorationColor: AppColors.textPrimary,
                  decorationThickness: 2.5,
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Dark pill behind the tabs: they float over hero artwork, and
    // bare text washed out / read as overlapped by the hero badge
    // (owner vc23956). The pill keeps UNTUKMU/JELAJAH legible on any
    // backdrop without moving the header layout.
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tab(
            label: context.l10n.forYou,
            selected: true,
            onTap: () => PrimaryScrollController.maybeOf(context)?.animateTo(
              0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            ),
          ),
          tab(label: context.l10n.browseTab, selected: false, onTap: onBrowse),
        ],
      ),
    );
  }

  /// BROWSE opens the existing SearchScreen — via the shell's Explore dock
  /// tab when Home runs inside it (one shared instance, scroll preserved),
  /// or pushed on top when Home is used standalone (tests, deep links).


  /// Floating brand header — always positioned on top of the hero or bg.
  Widget _buildHeader(BuildContext context, {bool edgeBanner = false}) {
    Widget sourceSwitcher() {
      if (HomeCataloguePrefs.stremioSelected) return const SizedBox.shrink();
      if (!sourceCatalogueSelected) return const HomeSourceSwitcherSlot();
      final sourceId = sourceCatalogueSourceId;
      if (sourceId == null) return const SizedBox.shrink();
      return SourceSwitcher(
        currentId: EntityId(sourceId),
        onChanged: ((EntityId v) => (onSelectCatalogueSource)(SourceId(v))),
        trailingBuilder: (id) => SourcePickerRowActions(
          sourceId: SourceId(id),
          onCloudflareSolved: (solvedId) async {
            if (!isMounted() || solvedId != sourceCatalogueSourceId) return;
            await sourceCatalogueController.refresh();
          },
        ),
      );
    }

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Below ~520dp the wordmark, three 48dp actions and a 150dp source
          // capsule cannot share one row. Edge already stacked; the other
          // banner styles now stack too instead of overflowing.
          final splitHeader = constraints.maxWidth < 520;
          final brand = edgeBanner
              ? IconButton(
                  tooltip: 'Hutatsu',
                  onPressed: () => onOpenCataloguePicker(),
                  icon: Image.asset(
                    'assets/icon/logo_mark.png',
                    width: 36,
                    height: 36,
                    fit: BoxFit.contain,
                  ),
                )
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onOpenCataloguePicker(),
                  child: Padding(
                    // Only the padding is new: 22px of artwork is under the
                    // 48px minimum tap target, and vertical padding alone
                    // cannot shift a left-aligned image.
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Image.asset(
                      'assets/icon/wordmark.png',
                      height: 22,
                      fit: BoxFit.contain,
                    ),
                  ),
                );
          final actions = [
            HomeDownloadsAction(edgeBanner: edgeBanner),
            _notificationBell(context, edgeBanner: edgeBanner),
            HomeSearchAction(
              edgeBanner: edgeBanner,
              fixedSourceId: sourceCatalogueSelected
                  ? sourceCatalogueSourceId
                  : null,
            ),
          ];

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: splitHeader
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [brand, const Spacer(), ...actions]),
                      // Tabs get their own centred row below the brand row
                      // rather than squeezing into it.
                      Center(child: _homeTabs(context)),
                      ValueListenableBuilder<int>(
                        valueListenable: ZModePrefs.revision,
                        builder: (context, _, _) {
                          final showSource =
                              !HomeCataloguePrefs.stremioSelected &&
                              (sourceCatalogueSelected || !ZModePrefs.enabled);
                          return ValueListenableBuilder<bool>(
                            valueListenable: IncognitoMode.notifier,
                            builder: (context, incognito, _) {
                              if (!showSource && !incognito) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 4,
                                  runSpacing: 4,
                                  children: [
                                    if (incognito) const HomeIncognitoChip(),
                                    if (showSource) sourceSwitcher(),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: brand,
                        ),
                      ),
                      _homeTabs(context),
                      const HomeIncognitoChip(),
                      ...actions,
                      sourceSwitcher(),
                    ],
                  ),
          );
        },
      ),
    );
  }

  /// Clears the adaptive tint after the current frame — [bannerBuilder] runs
  /// during build, so the notifier must not be written synchronously there.

  /// UX4 notification inbox bell: unread count badge, gated by
  /// the live inbox context so hidden rows (Kids / incognito /
  /// another profile / identity not loaded) never inflate it.
  Widget _notificationBell(BuildContext context, {bool edgeBanner = false}) {
    void openNotifications() => Navigator.of(context).pushSubscriptions<void>();

    int unread() {
      if (!Hive.isBoxOpen(AnnouncementStore.boxName)) return 0;
      final profiles = sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null;
      return inboxUnreadCount(
        AnnouncementStore().all(),
        inboxContextOf(profiles),
      );
    }

    Widget bell() {
      final count = unread();
      final label = count == 0
          ? context.l10n.notifications
          : context.l10n.notificationsUnread(count);
      return IconButton(
          tooltip: label,
          style: edgeBanner ? homeEdgeHeaderButtonStyle() : null,
          onPressed: openNotifications,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              DockIcon(
                DockGlyph.bell,
                color: edgeBanner ? Colors.white : AppColors.textSecondary,
                size: 22,
              ),
              if (count > 0)
                Positioned(
                  top: -6,
                  right: -8,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16),
                    height: 16,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: AppColors.accent,
                      border: Border.all(color: AppColors.bg, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      count > 99 ? '99+' : '$count',
                      style: const TextStyle(
                        fontSize: 9.5,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
      );
    }

    // Rebuild when the inbox rows change, incognito flips, or the
    // active profile/identity changes: the badge must never show
    // a count from the previous context. Each builder constructs
    // the next one fresh so a change at any level re-runs bell().
    Widget withIncognito() => ValueListenableBuilder<bool>(
      valueListenable: IncognitoMode.notifier,
      builder: (context, _, _) => bell(),
    );
    // Siklus221: box announcement bisa terbuka dynamic/Object?/Object
    // jalur lain atau tipe asing; Hive.box polos throw saat build.
    // Listenable lewat whitelist tiga tipe sah; asing/tertutup inert
    // fallback withIncognito, zero-write, box asing utuh tanpa reopen,
    // gate incognito/profil/identity tidak berubah.
    ValueListenable<dynamic>? announcementListenable() {
      if (!Hive.isBoxOpen(AnnouncementStore.boxName)) return null;
      for (final open in <ValueListenable<dynamic> Function()>[
        () => Hive.box<dynamic>(AnnouncementStore.boxName).listenable(),
        () => Hive.box<Object?>(AnnouncementStore.boxName).listenable(),
        () => Hive.box<Object>(AnnouncementStore.boxName).listenable(),
      ]) {
        try {
          return open();
        } on HiveError {
          continue;
        }
      }
      return null;
    }

    Widget withBox() {
      final listenable = announcementListenable();
      return listenable == null
          ? withIncognito()
          : ValueListenableBuilder(
              valueListenable: listenable,
              builder: (context, _, _) => withIncognito(),
            );
    }
    if (!sl.isRegistered<ViewerProfileStore>()) return withBox();
    final profiles = sl<ViewerProfileStore>();
    return ValueListenableBuilder<int>(
      valueListenable: profiles.contextRevision,
      builder: (context, _, _) => ValueListenableBuilder<int>(
        valueListenable: profiles.identityRevision,
        builder: (context, _, _) => withBox(),
      ),
    );
  }

  /// Builds one provider-defined browse row (poster cards). The section is
  /// already guaranteed non-empty by [SourceRepository.home].
}
