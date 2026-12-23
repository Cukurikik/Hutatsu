import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/di/injector.dart';
import '../../core/ui/nav_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../l10n/l10n.dart';
import '../downloads/downloads_screen.dart';
import '../sources/source_picker_row_actions.dart';
import '../../core/ui/source_switcher.dart';
import '../../core/ui/dock_icons.dart';
import 'cubit/home_cubit.dart';
import 'search_screen.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Header download shortcut → [DownloadsScreen]. Hidden while Downloads is
/// a dock tab, so the bar and the header never offer it twice — same rule
/// as [HomeSearchAction].
class HomeDownloadsAction extends StatelessWidget {
  const HomeDownloadsAction({super.key, this.edgeBanner = false});

  final bool edgeBanner;

  @override
  Widget build(BuildContext context) {
    // Bare NavPrefs reads no Hive box and returns the default dock — which
    // already carries Downloads since the 5-tab redesign (10531a3c), so the
    // action only shows once the user removes that tab.
    final prefs = sl.isRegistered<NavPrefs>() ? sl<NavPrefs>() : NavPrefs();
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => prefs.tabs.contains(DockTab.downloads)
          ? const SizedBox.shrink()
          : IconButton(
              icon: DockIcon(
                DockGlyph.download,
                color: edgeBanner ? Colors.white : AppColors.textSecondary,
                size: 22,
              ),
              tooltip: context.l10n.downloads,
              style: edgeBanner ? homeEdgeHeaderButtonStyle() : null,
              onPressed: () => Navigator.of(context).pushDownloads<void>(),
            ),
    );
  }
}

/// Opens [SearchScreen] — the Home header way in. Hidden while Search is a
/// dock tab, so the bar and the header never offer it twice. Normally Search
/// follows Z Mode; Home passes [fixedSourceId] when its Source Catalogue is
/// selected so the query stays on that source.
class HomeSearchAction extends StatelessWidget {
  const HomeSearchAction({
    super.key,
    this.edgeBanner = false,
    this.fixedSourceId,
  });

  final bool edgeBanner;
  final SourceId? fixedSourceId;

  @override
  Widget build(BuildContext context) {
    // Bare NavPrefs reads no Hive box and returns the default dock — which
    // already carries Search (as Explore) since the 5-tab redesign
    // (10531a3c), so the action only shows once the user removes that tab.
    final prefs = sl.isRegistered<NavPrefs>() ? sl<NavPrefs>() : NavPrefs();
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => prefs.tabs.contains(DockTab.search)
          ? const SizedBox.shrink()
          : IconButton(
              icon: DockIcon(
                DockGlyph.search,
                color: edgeBanner ? Colors.white : AppColors.textSecondary,
                size: 22,
              ),
              tooltip: context.l10n.search,
              style: edgeBanner ? homeEdgeHeaderButtonStyle() : null,
              onPressed: () => Navigator.of(context).pushSearch<void>(SearchRouteArgs(fixedSourceId: fixedSourceId)),
            ),
    );
  }
}

ButtonStyle homeEdgeHeaderButtonStyle() => IconButton.styleFrom(
  backgroundColor: Colors.black.withValues(alpha: 0.5),
  // A hairline keeps the dark circle readable when the artwork behind it is
  // pale, without turning the header into a row of outlined buttons.
  side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
  shape: const CircleBorder(),
);

/// The header's source switcher. Hidden while Z Mode is on — the active
/// source doesn't affect anything on screen there (Home is metadata-driven)
/// and the control would be misleading. Shown with Z Mode off, where Home is
/// source-driven and this is how you change which one.
///
/// Reactive to [ZModePrefs.revision] (a [ValueListenableBuilder], not a
/// listener on [_HomeViewState]) so flipping the toggle updates this
/// immediately without needing the rest of Home to rebuild.
///
/// Extracted as its own widget — rather than inlined in [_HomeViewState]'s
/// build — so this is testable without pumping the real [HomeScreen], whose
/// `initState` fires a real network call.
class HomeSourceSwitcherSlot extends StatelessWidget {
  const HomeSourceSwitcherSlot({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ZModePrefs.revision,
      builder: (context, _, _) => !ZModePrefs.enabled
          ? BlocBuilder<ActiveSourceCubit, String>(
              builder: (context, id) => SourceSwitcher(
                currentId: EntityId(id),
                onChanged: (newId) =>
                    context.read<ActiveSourceCubit>().setSource(newId),
                trailingBuilder: (sourceId) => SourcePickerRowActions(
                  sourceId: SourceId(sourceId),
                  onCloudflareSolved: (solvedId) async {
                    if (!context.mounted ||
                        context.read<ActiveSourceCubit>().state != solvedId) {
                      return;
                    }
                    await context.read<HomeCubit>().load(reset: true);
                  },
                ),
                onInstallSources: () => Navigator.of(context).pushHutatsuSources<void>(HutatsuSourcesRouteArgs(openToRepos: true)),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// The "nothing is being recorded" badge, shown only while incognito is on.
///
/// Accent-tinted, not grey. It marks an ACTIVE mode, and in this app's colour
/// language grey-on-grey is what a disabled control looks like — the opposite
/// of what this means. It also has to hold its own beside the wordmark and
/// four actions, which a low-contrast pill wedged against the logo did not.
///
/// Tap anywhere on it to leave incognito.
class HomeIncognitoChip extends StatelessWidget {
  const HomeIncognitoChip({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: IncognitoMode.notifier,
    builder: (context, on, _) {
      if (!on) return const SizedBox.shrink();
      final l10n = context.l10n;
      return Padding(
        // Its own breathing room. The old chip carried a right margin only, so
        // it sat flush against the wordmark.
        padding: const EdgeInsetsDirectional.only(start: 10, end: 6),
        child: Tooltip(
          message: l10n.incognitoMode,
          child: GestureDetector(
            onTap: () => IncognitoMode.set(false),
            behavior: HitTestBehavior.opaque,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.35),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.visibility_off_rounded,
                      size: 14,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.incognito,
                      style: TextStyle(
                        fontFamily: AppText.fontFamily,
                        fontFamilyFallback: AppText.fontFamilyFallback,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
