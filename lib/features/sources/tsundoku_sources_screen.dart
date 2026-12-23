import 'locked_sources_banner.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/ui/global_messenger.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive/hive.dart';

import '../../core/di/injector.dart';
import '../../core/aniyomi/source_icon_store.dart';
import '../../core/ui/source_icon_tile.dart';
import '../../core/i18n/source_languages.dart';
import '../../core/prefs/source_lang_prefs.dart';
import '../../core/repository/source_actions.dart' as source_actions;
import '../../core/tsundoku/tsundoku_extension_service.dart';
import '../../core/tsundoku/tsundoku_manager.dart';
import '../../core/tsundoku/tsundoku_provider.dart';
import '../../core/tsundoku/tsundoku_update.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'source_language_sheet.dart';
import '../../core/ui/states.dart';
import 'tsundoku_repo_tab.dart'
    show kTsundokuReposBoxName, TsundokuAddRepoDialog, TsundokuRepoTab;
import 'suggested_repos.dart';
import 'sources_search_field.dart';
import 'sources_ui.dart';
import '../../core/ui/app_dialog.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../core/dexgate/dex_trust.dart';
import 'dex_trust_dialog.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Dedicated Tsundoku (manga) ecosystem screen — Installed + Repositories in one
/// scroll. Structural twin of `AniyomiSourcesScreen`
/// (`lib/features/sources/aniyomi_sources_screen.dart`) — deliberately
/// duplicated rather than shared (spec Decision 3).
///
/// Unlike `AniyomiSourcesScreen`, this is phone-only. That screen carries a
/// full TV branch because it's reachable from both the phone and TV hub
/// views; the Tsundoku hub row (`ProvidersHubScreen`) is phone-only by spec, so
/// nothing ever routes here on TV and a TV branch would be dead code.
///
/// Tsundoku sources have NO enable/disable switch — a tap sets the source
/// active, matching the Aniyomi screen exactly.
class TsundokuSourcesScreen extends StatefulWidget {
  const TsundokuSourcesScreen({super.key});

  @override
  State<TsundokuSourcesScreen> createState() => _TsundokuSourcesScreenState();
}

class _TsundokuSourcesScreenState extends State<TsundokuSourcesScreen> {
  // ── Tsundoku repo state (moved-pattern twin of _AniyomiSourcesScreenState) ──
  List<RepoUrl> _tsundokuRepoUrls = [];

  @override
  void initState() {
    super.initState();
    _loadTsundokuRepos();
  }

  Future<void> _loadTsundokuRepos() async {
    if (!Hive.isBoxOpen(kTsundokuReposBoxName)) {
      await openBoxSafely<String>(kTsundokuReposBoxName);
    }
    final box = Hive.box<String>(kTsundokuReposBoxName);
    if (mounted) setState(() => _tsundokuRepoUrls = (_visibleRepos(box)).map(RepoUrl.new).toList());
  }

  /// The repos the ACTIVE profile has added (the list in the box is shared).
  List<String> _visibleRepos(Box<String> box) =>
      sl.isRegistered<ProfileSources>()
      ? sl<ProfileSources>().ownedOf(ProfileSources.nsTsundokuRepo, box.values)
      : box.values.toList();

  Future<void> _addTsundokuRepo(WebUrl url) async {
    if (!Hive.isBoxOpen(kTsundokuReposBoxName)) {
      await openBoxSafely<String>(kTsundokuReposBoxName);
    }
    final box = Hive.box<String>(kTsundokuReposBoxName);
    final owners = sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null;
    if (owners != null && owners.isLocked) {
      showGlobalSnack("This profile uses the main profile's sources.");
      return;
    }
    await claimOrAddEquivalentRepoUrl(
      format: SuggestedRepoFormat.tsundoku,
      url: url,
      box: box,
      owners: owners,
      namespace: ProfileSources.nsTsundokuRepo,
    );
    if (mounted) setState(() => _tsundokuRepoUrls = (_visibleRepos(box)).map(RepoUrl.new).toList());
  }

  Future<void> _removeTsundokuRepo(WebUrl url) async {
    if (!Hive.isBoxOpen(kTsundokuReposBoxName)) return;
    final box = Hive.box<String>(kTsundokuReposBoxName);
    final key = box
        .toMap()
        .entries
        .where((e) => e.value == url)
        .map((e) => e.key)
        .firstOrNull;
    final owners = sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null;
    if (owners != null && owners.isLocked) {
      showGlobalSnack("This profile uses the main profile's sources.");
      return;
    }
    // Only this profile's copy goes; the repo is dropped when nobody has it.
    final last =
        owners == null ||
        await owners.removeOwner(ProfileSources.nsTsundokuRepo, url);
    if (key != null && last) await box.delete(key);
    if (mounted) setState(() => _tsundokuRepoUrls = (_visibleRepos(box)).map(RepoUrl.new).toList());
  }

  /// Shows the add-repo dialog and, on a chosen URL, persists it directly.
  Future<void> _showAddTsundokuRepoDialog(BuildContext context) async {
    final Set<String> alreadyAdded = {};
    if (Hive.isBoxOpen(kTsundokuReposBoxName)) {
      alreadyAdded.addAll(_visibleRepos(Hive.box<String>(kTsundokuReposBoxName)));
    }
    final url = await showDialog<String>(
      context: context,
      builder: (_) => TsundokuAddRepoDialog(alreadyAddedUrls: (alreadyAdded).map(WebUrl.new).toSet()),
    );
    if (url == null || url.isEmpty) return;
    await _addTsundokuRepo(WebUrl(url));
  }

  @override
  Widget build(BuildContext context) {
    return _TsundokuScreenPhoneView(
      repoUrls: _tsundokuRepoUrls,
      onAddRepo: () => _showAddTsundokuRepoDialog(context),
      onRemoveRepo: _removeTsundokuRepo,
    );
  }
}

// ---------------------------------------------------------------------------
// Phone view
// ---------------------------------------------------------------------------

class _TsundokuScreenPhoneView extends StatefulWidget {
  const _TsundokuScreenPhoneView({
    required this.repoUrls,
    required this.onAddRepo,
    required this.onRemoveRepo,
  });

  final List<RepoUrl> repoUrls;
  final VoidCallback onAddRepo;
  final void Function(WebUrl url) onRemoveRepo;

  @override
  State<_TsundokuScreenPhoneView> createState() => _TsundokuScreenPhoneViewState();
}

class _TsundokuScreenPhoneViewState extends State<_TsundokuScreenPhoneView> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          title: Text(context.l10n.tsundoku, style: AppText.barTitle),
          actions: [
            IconButton(
              tooltip: context.l10n.languages,
              icon: const Icon(Icons.language_rounded),
              onPressed: () => showSourceLanguageSheet(
                context,
                sl<MangaLangPrefs>(),
                // Offer what's installed, not just the built-in list —
                // otherwise a language this screen hides has no row to
                // turn it back on.
                present: presentLangCodes(
                  sl<TsundokuManager>().all,
                  (p) => p.info.lang,
                ),
              ),
            ),
          ],
          bottom: sourcesTabBar([
            context.l10n.installed,
            context.l10n.repositories,
            'Updates',
          ]),
        ),
        floatingActionButton: sourcesFab(
          onPressed: widget.onAddRepo,
          label: context.l10n.addTsundokuRepo,
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SourcesSearchField(
                controller: _searchCtrl,
                onChanged: (q) => setState(() => _query = q),
              ),
            ),
            const LockedSourcesBanner(),
            DexQuarantineSection(
              ecosystem: DexEcosystem.tsundoku,
              onAccept: (entry) async {
                await TsundokuExtensionService().acceptQuarantined(entry);
              },
            ),
            Expanded(
              child: TabBarView(
                children: [
                  ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [_TsundokuInstalledGroup(query: _query)],
                  ),
                  // TsundokuRepoTab brings its own scrollable ListView.builder +
                  // padding; wrapping it in another ListView gives the inner
                  // list unbounded height and it renders blank, so mount it
                  // directly (same reasoning as AniyomiRepoTab's host).
                  TsundokuRepoTab(
                    repoUrls: widget.repoUrls,
                    onRemoveRepo: widget.onRemoveRepo,
                    query: _query,
                  ),
                  _TsundokuUpdatesTab(repoUrls: widget.repoUrls),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Updates tab: installed extensions with a newer version in their repo.
class _TsundokuUpdatesTab extends StatelessWidget {
  const _TsundokuUpdatesTab({required this.repoUrls});
  final List<RepoUrl> repoUrls;

  @override
  Widget build(BuildContext context) {
    final mgr = sl<TsundokuManager>();
    return ListenableBuilder(
      listenable: mgr,
      builder: (context, _) => SourceUpdatesTab(
        items: [
          for (final url in repoUrls)
            for (final u in mgr.updatesFor(WebUrl(url)))
              SourceUpdateItem(
                id: EntityId('$url|${u.pkg}'),
                name: u.name,
                detail: 'Update to v${u.availableVersion}',
                apply: () async {
                  final done = await TsundokuExtensionService().installFromRepo(
                    u.entry,
                    manager: mgr,
                    confirm: (c) => showDexTrustConfirm(context, c),
                  );
                  if (done.isEmpty) throw Exception('install failed');
                  mgr.clearUpdatesForPkg(u.pkg);
                },
              ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Installed tab — Tsundoku group + source row. Structural twin of
// aniyomi_sources_screen.dart's _AniyomiInstalledGroup / _AniSourceRow.
// ---------------------------------------------------------------------------

class _TsundokuInstalledGroup extends StatefulWidget {
  const _TsundokuInstalledGroup({this.query = ''});

  final String query;

  @override
  State<_TsundokuInstalledGroup> createState() => _TsundokuInstalledGroupState();
}

class _TsundokuInstalledGroupState extends State<_TsundokuInstalledGroup> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final langPrefs = sl.isRegistered<MangaLangPrefs>()
        ? sl<MangaLangPrefs>()
        : null;
    return ListenableBuilder(
      // The language prefs too, not just the manager: the globe in this
      // screen's app bar edits them, and without listening the list it edits
      // sat unchanged until something else happened to rebuild it.
      listenable: Listenable.merge([sl<TsundokuManager>(), langPrefs]),
      builder: (context, _) {
        final query = widget.query;
        var sources = sl<TsundokuManager>().all
            .where(
              (p) => sourceSearchMatches(query, p.displayName, p.info.lang),
            )
            .toList();
        // Respect the language filter here as well. It used to apply only in
        // the picker and the browse list, so choosing English still left this
        // screen showing MangaDex's 61 languages — with the button that sets
        // the filter right at the top of it.
        final langs = langPrefs?.enabled ?? defaultSourceLangs();
        sources = visibleInstalledSources(
          sources,
          langs,
          pkgOf: (p) => p.pkg,
          langOf: (p) => p.info.lang,
        );
        // Group by extension package so a multi-language extension (MangaDex is a
        // SourceFactory that yields one source PER LANGUAGE) collapses to ONE row
        // instead of ~40 — matching Tsundoku's Extensions list. Which languages you
        // actually browse is chosen in the source picker, not in this management
        // list. Insertion order preserved (TsundokuManager.all is a LinkedHashMap).
        final byPkg = <String, List<TsundokuProvider>>{};
        for (final s in sources) {
          (byPkg[s.pkg] ??= <TsundokuProvider>[]).add(s);
        }
        final groups = byPkg.values.toList();
        if (sources.isEmpty) {
          return EmptyState(
            icon: Icons.menu_book_outlined,
            message: query.trim().isEmpty
                ? context.l10n.noTsundokuSourcesInstalled
                : 'No installed sources match "${query.trim()}".',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
                child: Row(
                  children: [
                    AnimatedRotation(
                      turns: _expanded ? 0 : -0.25,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.expand_more,
                        color: AppColors.textTertiary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'TSUNDOKU',
                        style: AppText.overline.copyWith(
                          color: AppColors.textTertiary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${groups.length}',
                      style: AppText.overline.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              // A live search forces the group open so matches are visible.
              child: !(_expanded || query.trim().isNotEmpty)
                  ? const SizedBox(width: double.infinity)
                  : BlocBuilder<ActiveSourceCubit, String>(
                      builder: (context, activeId) => Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < groups.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 0.5,
                                  thickness: 0.5,
                                  color: AppColors.hairline,
                                ),
                              // One source → the normal row (unchanged). A
                              // multi-language extension → one collapsible group.
                              if (groups[i].length == 1)
                                _TsundokuSourceRow(
                                  source: groups[i].first,
                                  activeId: EntityId(activeId),
                                )
                              else
                                _TsundokuExtensionGroup(
                                  sources: groups[i],
                                  activeId: EntityId(activeId),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 18),
          ],
        );
      },
    );
  }
}

/// A multi-language Tsundoku extension (e.g. MangaDex) shown as ONE collapsible
/// row — its per-language sources are revealed on tap. Mirrors Tsundoku's
/// Extensions list; which language you actually browse is chosen in the source
/// picker. Each revealed row is the same [_TsundokuSourceRow] as a single-language
/// source, so activate / settings / uninstall behave identically (uninstall
/// removes the whole extension — all its languages).
class _TsundokuExtensionGroup extends StatefulWidget {
  const _TsundokuExtensionGroup({required this.sources, required this.activeId});

  final List<TsundokuProvider> sources;
  final EntityId activeId;

  @override
  State<_TsundokuExtensionGroup> createState() => _TsundokuExtensionGroupState();
}

class _TsundokuExtensionGroupState extends State<_TsundokuExtensionGroup> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    // Sources of one extension share a display name; sort the revealed rows by
    // language so the expanded list reads predictably.
    final rows = stableSorted(
      widget.sources,
      ((TsundokuProvider a, TsundokuProvider b) => a.info.lang.compareTo(b.info.lang))
          .thenBy((s) => s.displayName.toLowerCase())
          .thenBy((s) => s.sourceId),
    );
    final name = rows.first.displayName;
    // Highlight the extension while any of its languages is the active source.
    final active = rows.any((s) => s.sourceId == SourceId(widget.activeId));
    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                // Every language of a multi-language extension is one
                // package, so the whole group shares one icon.
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: SourceIconTile(
                    name: name,
                    icon: SourceIconStore.urlFor(rows.first.pkg),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        style: AppText.headline.copyWith(
                          color: active
                              ? AppColors.accent
                              : AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.languageCount(rows.length),
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(
                    Icons.expand_more,
                    color: AppColors.textTertiary,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : ColoredBox(
                  // Slightly recessed so the revealed per-language rows read as
                  // nested under the extension.
                  color: AppColors.bg,
                  child: Column(
                    children: [
                      for (final s in rows) ...[
                        const Divider(
                          height: 0.5,
                          thickness: 0.5,
                          color: AppColors.hairline,
                        ),
                        _TsundokuSourceRow(source: s, activeId: widget.activeId),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Single Tsundoku source row in the Installed tab. Tapping makes it the active
/// source. No enable/disable switch — Tsundoku sources are always active.
///
/// [source] is typed [TsundokuProvider] directly rather than the generic
/// `BaseProvider` the Aniyomi twin uses: [TsundokuManager] already stores
/// `Map<String, TsundokuProvider>` (not the mixed-provider map `AniyomiManager`
/// stores), so there's no `is AniyomiProvider` narrowing to replicate here.
class _TsundokuSourceRow extends StatefulWidget {
  const _TsundokuSourceRow({
    required this.source,
    required this.activeId,
    this.updateLookupFn,
    this.applyUpdateFn,
  });

  final TsundokuProvider source;
  final EntityId activeId;

  /// Test seam: overrides the live `TsundokuManager.updateFor` lookup. When
  /// non-null the button also skips the `AnimatedBuilder` so widget tests
  /// stay deterministic.
  final TsundokuUpdate? Function(String pkg)? updateLookupFn;

  /// Test seam: overrides the real install-from-repo apply flow.
  final Future<void> Function(TsundokuUpdate update)? applyUpdateFn;

  @override
  State<_TsundokuSourceRow> createState() => _TsundokuSourceRowState();
}

class _TsundokuSourceRowState extends State<_TsundokuSourceRow> {
  bool _hasSettings = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _checkSettings();
  }

  @override
  void didUpdateWidget(_TsundokuSourceRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The element may be recycled for a different source when the list is
    // filtered/reordered (e.g. search) — re-query so the gear reflects the
    // source now shown rather than a stale cached result.
    if (oldWidget.source.sourceId != widget.source.sourceId) {
      _hasSettings = false;
      _checkSettings();
    }
  }

  Future<void> _checkSettings() async {
    final has = await TsundokuExtensionService().hasSourceSettings(
      SourceNumericId(widget.source.info.id),
    );
    if (mounted) setState(() => _hasSettings = has);
  }

  Future<void> _openSettings() async {
    await source_actions.openSourceSettings(
      context,
      EntityId('tsun:${widget.source.info.id}'),
      widget.source.info.name,
    );
  }

  /// Shows a confirm dialog then uninstalls the source.
  Future<void> _confirmUninstall(BuildContext context) async {
    final name = widget.source.displayName;
    final ok = await AppDialog.confirm(
      context,
      title: context.l10n.uninstallNameQuestion(name),
      message: context.l10n.thisRemovesTheSourceFromYourInstalledList,
      confirmLabel: context.l10n.uninstall,
      destructive: true,
    );
    if (ok != true) return;

    final pkg = widget.source.pkg;
    // Another profile may still have it: then only this profile's copy goes.
    if (!await sl<TsundokuManager>().releaseExtension(pkg)) return;

    // Remove from the in-memory list FIRST: this is the uninstall the user
    // asked for, and it must not wait on the best-effort file cleanup below.
    // TsundokuExtensionService.uninstall awaits a platform channel
    // (getApplicationSupportDirectory) that never answers without a plugin
    // registrant, so awaiting it first left the source installed with no
    // error at all (CI run #7: Expected empty, Actual [TsundokuProvider]).
    // The cleanup result still reaches the user through the snackbar below;
    // a failed cleanup only risks the APK resurrecting the source on the
    // next cold start, exactly as before — removeWhere ran unconditionally
    // after uninstall returned, so this changes when the list updates, not
    // whether it does.
    sl<TsundokuManager>().removeWhere((p) => p.pkg == pkg);

    // Removes the box entry and the APK (see TsundokuExtensionService.uninstall
    // for why the order matters). Returns a reason instead of swallowing it —
    // the APK outliving the uninstall is what made sources reappear after a
    // restart, silently.
    final failure = await TsundokuExtensionService.uninstall(pkg);

    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failure == null
              ? context.l10n.uninstalledName(name)
              : context.l10n.uninstallFailed(failure),
        ),
      ),
    );
  }

  Future<void> _applyUpdate(TsundokuUpdate update) async {
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final apply = widget.applyUpdateFn ?? _defaultApplyUpdate;
      await apply(update);
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = context.l10n;
      }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(l10n.updatedName(update.name))),
        );
    } catch (e) {
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(dexTrustFailureMessage(l10n, e, l10n.updateFailed('$e')))),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _defaultApplyUpdate(TsundokuUpdate update) async {
    // installFromRepo returns an empty list on download/load failure
    // (DexTrustRefused on a gate refusal, mapped in the catch above) —
    // so a failed download must be surfaced here rather than silently
    // reported as a success that clears the update badge.
    final providers = await TsundokuExtensionService().installFromRepo(
      update.entry,
      manager: sl<TsundokuManager>(),
      claim: false,
      confirm: (c) => showDexTrustConfirm(context, c),
    );
    if (providers.isEmpty) throw Exception('Update failed to install');
    sl<TsundokuManager>().clearUpdatesForPkg(update.pkg);
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final active = source.sourceId == SourceId(widget.activeId);
    final lang = source.info.lang;
    final nameColor = active ? AppColors.accent : AppColors.textPrimary;
    final lookup =
        widget.updateLookupFn ??
        (String pkg) => sl<TsundokuManager>().updateFor(pkg);

    Widget updateButton() {
      final update = lookup(source.pkg);
      if (update == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 4),
        // Capped width + an ellipsis, because this row also carries a
        // settings, a sign-in and a delete button: the button's full label
        // used to win the width fight outright and the source NAME was what
        // got squeezed away. NOT a Flexible — that defaults to flex:1, so it
        // claimed half the row's free space and, with no update to show, left
        // it empty and dragged the trailing buttons into the middle.
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 148),
          child: FilledButton(
            onPressed: _busy ? null : () => _applyUpdate(update),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
            child: Text(
              context.l10n.updateArrowVersion(update.availableVersion),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }

    return InkWell(
      onTap: () {
        context.read<ActiveSourceCubit>().setSource(EntityId(source.sourceId));
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(context.l10n.activeSourceColon(source.displayName)),
            ),
          );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: SourceIconTile(
                name: source.displayName,
                icon: SourceIconStore.urlFor(source.pkg),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.displayName,
                    style: AppText.headline.copyWith(
                      fontSize: 15,
                      color: nameColor,
                      fontWeight: active ? FontWeight.w600 : null,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lang.isNotEmpty ? 'tsundoku • $lang' : 'tsundoku',
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
            if (widget.updateLookupFn != null)
              updateButton()
            else
              AnimatedBuilder(
                animation: sl<TsundokuManager>(),
                builder: (_, _) => updateButton(),
              ),
            if (_hasSettings)
              IconButton(
                tooltip: context.l10n.sourceSettings,
                icon: const Icon(Icons.tune_rounded, size: 20),
                color: AppColors.textSecondary,
                onPressed: _openSettings,
                // Default IconButtons are 48x48 for a 20px glyph. Three of
                // them ate the width the source NAME needed once the row
                // grew an icon tile; 36 still clears the 36dp touch floor.
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
              ),
            if (source_actions.webViewUrlFor(source.sourceId) != null)
              IconButton(
                tooltip: context.l10n.signInToSource,
                icon: const Icon(Icons.login_rounded, size: 20),
                color: AppColors.textSecondary,
                onPressed: () =>
                    source_actions.openSourceWebView(source.sourceId),
                // Default IconButtons are 48x48 for a 20px glyph. Three of
                // them ate the width the source NAME needed once the row
                // grew an icon tile; 36 still clears the 36dp touch floor.
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
              ),
            IconButton(
              tooltip: context.l10n.uninstall,
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              color: AppColors.textSecondary,
              onPressed: () => _confirmUninstall(context),
              // Default IconButtons are 48x48 for a 20px glyph. Three of
              // them ate the width the source NAME needed once the row
              // grew an icon tile; 36 still clears the 36dp touch floor.
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            ),
          ],
        ),
      ),
    );
  }
}

/// Test-only handle to the private installed Tsundoku row (mirrors
/// `aniyomi_sources_screen.dart`'s `debugAniSourceRow`).
@visibleForTesting
Widget debugTsundokuSourceRow({
  required TsundokuProvider source,
  required EntityId activeId,
  TsundokuUpdate? Function(String pkg)? updateLookupFn,
  Future<void> Function(TsundokuUpdate update)? applyUpdateFn,
}) => _TsundokuSourceRow(
  source: source,
  activeId: activeId,
  updateLookupFn: updateLookupFn,
  applyUpdateFn: applyUpdateFn,
);
