import 'locked_sources_banner.dart' show kOnDeviceTag;
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../../core/aniyomi/aniyomi_repo.dart';
import '../../core/ui/source_icon_tile.dart';
import '../../core/di/injector.dart';
import '../../core/repository/repo_update.dart';
import '../../core/error/human_error.dart';
import '../../core/i18n/source_languages.dart';
import '../../core/tsundoku/tsundoku_extension_service.dart';
import '../../core/tsundoku/tsundoku_manager.dart';
import '../../core/tsundoku/tsundoku_repo.dart';
import '../../core/tsundoku/tsundoku_update.dart';
import '../../core/prefs/source_lang_prefs.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/states.dart';
import 'sources_search_field.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../core/dexgate/dex_trust.dart';
import 'community_install_warning_dialog.dart';
import 'dex_trust_dialog.dart';

/// Hive box name for persisted Tsundoku repo URLs.
///
/// Deliberately separate from `kAniyomiReposBoxName` ('aniyomi_repos') so the
/// two repo lists (and the extensions installed from them) never collide.
const String kTsundokuReposBoxName = 'tsundoku_repos';

// ---------------------------------------------------------------------------
// Public add-repo dialog (structural twin of AniyomiAddRepoDialog)
// ---------------------------------------------------------------------------

/// Dialog for adding a Tsundoku manga extension repository.
///
/// Returns the chosen repo URL (base URL without `/index.json`) via
/// [Navigator.pop(context, url)] when the user picks a recommendation or
/// submits the URL field.  Returns null on cancel.
///
/// [alreadyAddedUrls] marks suggested repos the active profile has
/// already added (any equivalent spelling) so they show an "Added" label
/// instead of an Add button.
///
/// Structural twin of `AniyomiAddRepoDialog`
/// (`lib/features/sources/aniyomi_repo_tab.dart`) — deliberately duplicated
/// rather than shared (spec Decision 3).
class TsundokuAddRepoDialog extends StatefulWidget {
  const TsundokuAddRepoDialog({super.key, this.alreadyAddedUrls = const {}});

  final Set<WebUrl> alreadyAddedUrls;

  @override
  State<TsundokuAddRepoDialog> createState() => _TsundokuAddRepoDialogState();
}

class _TsundokuAddRepoDialogState extends State<TsundokuAddRepoDialog> {
  final _urlCtrl = TextEditingController();

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final url = _urlCtrl.text.trim();
    if (url.isNotEmpty) Navigator.pop(context, url);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(context.l10n.addTsundokuRepo, style: AppText.headline),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SuggestedRepoSection(
              repos: suggestedReposFor(SuggestedRepoFormat.tsundoku),
              addedUrls: widget.alreadyAddedUrls,
              onAdd: (repo) => Navigator.pop(context, repo.url),
            ),
            TextField(
              controller: _urlCtrl,
              autofocus: false,
              keyboardType: TextInputType.url,
              cursorColor: AppColors.accent,
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.l10n.repoBaseUrl,
                hintText: context.l10n.repoBaseUrlHint,
              ),
            ),
            const SizedBox(height: 10),
            Text(context.l10n.pasteRepoBaseUrlTsundoku, style: AppText.caption),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            context.l10n.cancel,
            style: AppText.body.copyWith(color: AppColors.textSecondary),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: Text(context.l10n.navTabsAdd),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Public repo tab — injectable seams for tests
// ---------------------------------------------------------------------------

/// The content of the Tsundoku tab: one collapsible card per tracked repo, each
/// listing its manga extensions with Install / Installed actions.
///
/// [repoUrls] is the list of tracked repo base URLs (owned by the caller —
/// the Tsundoku sources screen, not yet built as of this widget).
/// [onRemoveRepo] removes a URL from that list.
///
/// All four optional callbacks are injectable seams for widget tests so the
/// network, native channel, and Hive are never touched:
/// - [fetchIndexFn]: replaces [TsundokuRepo.fetchIndex] (the manga index reader —
///   the anime `AniyomiRepo.fetchIndex` reads a different file in a different
///   shape and returns two deprecation stubs for keiyoushi).
/// - [installFn]: replaces [TsundokuExtensionService.installFromRepo].
/// - [uninstallFn]: replaces the default uninstall logic.
/// - [installedPkgsFn]: replaces the Hive-box installed check.
///
/// Structural twin of `AniyomiRepoTab`
/// (`lib/features/sources/aniyomi_repo_tab.dart`) — deliberately duplicated
/// rather than shared (spec Decision 3).
class TsundokuRepoTab extends StatefulWidget {
  const TsundokuRepoTab({
    super.key,
    required this.repoUrls,
    required this.onRemoveRepo,
    this.query = '',
    this.fetchIndexFn,
    this.installFn,
    this.uninstallFn,
    this.installedPkgsFn,
  });

  final List<RepoUrl> repoUrls;
  final void Function(WebUrl url) onRemoveRepo;

  /// Live search query — each repo section filters its entries by it.
  final String query;

  final Future<List<AniyomiRepoEntry>> Function(RepoUrl url)? fetchIndexFn;
  final Future<void> Function(AniyomiRepoEntry entry)? installFn;
  final Future<void> Function(String pkg)? uninstallFn;

  final bool Function(String pkg)? installedPkgsFn;

  @override
  State<TsundokuRepoTab> createState() => _TsundokuRepoTabState();
}

class _TsundokuRepoTabState extends State<TsundokuRepoTab> {
  /// One key per repo section so pull-to-refresh can refetch every
  /// built section (R30). Sections not built yet fetch in initState
  /// when they first appear, so they need no refresh.
  final _sectionKeys = <RepoUrl, GlobalKey<_TsundokuRepoSectionState>>{};

  @override
  void didUpdateWidget(TsundokuRepoTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sectionKeys.removeWhere((url, _) => !widget.repoUrls.contains(url));
  }

  Future<void> _refreshAll() async {
    final states = <_TsundokuRepoSectionState>[
      for (final key in _sectionKeys.values)
        if (key.currentState != null) key.currentState!,
    ];
    await Future.wait([for (final s in states) s.refreshCatalog()]);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.repoUrls.isEmpty) {
      return EmptyState(
        icon: Icons.extension_outlined,
        message: context.l10n.noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne,
      );
    }
    return RefreshIndicator(
      color: AppColors.accent,
      backgroundColor: AppColors.surface,
      onRefresh: _refreshAll,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: widget.repoUrls.length,
        itemBuilder: (_, i) => _TsundokuRepoSection(
          // First occurrence only: a duplicated URL must not mount
          // two sections under one GlobalKey.
          key: widget.repoUrls.indexOf(widget.repoUrls[i]) == i
              ? _sectionKeys.putIfAbsent(
                  widget.repoUrls[i],
                  () => GlobalKey<_TsundokuRepoSectionState>(),
                )
              : null,
          url: WebUrl(widget.repoUrls[i]),
          onRemove: () => widget.onRemoveRepo(WebUrl(widget.repoUrls[i])),
          query: widget.query,
          fetchIndexFn: widget.fetchIndexFn,
          installFn: widget.installFn,
          uninstallFn: widget.uninstallFn,
          installedPkgsFn: widget.installedPkgsFn,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Collapsible repo card
// ---------------------------------------------------------------------------

class _TsundokuRepoSection extends StatefulWidget {
  const _TsundokuRepoSection({
    super.key,
    required this.url,
    this.onRemove,
    this.query = '',
    this.fetchIndexFn,
    this.installFn,
    this.uninstallFn,
    this.installedPkgsFn,
    this.managerOverride,
  });

  final WebUrl url;

  /// Null = no remove row (debug seam / read-only embedding, R30).
  final VoidCallback? onRemove;

  /// Live search query — filters the fetched entries; a non-empty query also
  /// forces the section open so matches are visible.
  final String query;
  final Future<List<AniyomiRepoEntry>> Function(RepoUrl url)? fetchIndexFn;
  final Future<void> Function(AniyomiRepoEntry entry)? installFn;
  final Future<void> Function(String pkg)? uninstallFn;
  final bool Function(String pkg)? installedPkgsFn;

  /// Test seam: overrides the live `sl<TsundokuManager>()` lookup used for the
  /// repo's update-check / update-all / badge behavior.
  final TsundokuManager? managerOverride;

  @override
  State<_TsundokuRepoSection> createState() => _TsundokuRepoSectionState();
}

class _TsundokuRepoSectionState extends State<_TsundokuRepoSection> {
  List<AniyomiRepoEntry>? _entries;
  final ValueNotifier<bool> _fetching = ValueNotifier<bool>(true);
  HumanErrorKind? _fetchErrorKind;
  bool _expanded = true;
  bool _checking = false;
  bool _updating = false;
  final Set<String> _busyRows = {};

  bool get _headerBusy => _checking || _updating || _busyRows.isNotEmpty;

  // Local installed-state cache for instant UI feedback after install/uninstall.
  final Set<String> _installedPkgs = {};

  /// Null in widget tests that don't register it — the language filter is then
  /// simply off (every entry shows), so those tests keep asserting on the full
  /// list. In the app it's always registered.
  final MangaLangPrefs? _langPrefs = sl.isRegistered<MangaLangPrefs>()
      ? sl<MangaLangPrefs>()
      : null;

  /// Null when [TsundokuManager] isn't DI-registered (e.g. a widget test that
  /// builds this section directly without going through the app's injector).
  TsundokuManager? get _manager =>
      widget.managerOverride ??
      (sl.isRegistered<TsundokuManager>() ? sl<TsundokuManager>() : null);

  @override
  void initState() {
    super.initState();
    _langPrefs?.addListener(_onLangsChanged);
    _loadInstalledState();
    _fetchCatalog();
  }

  @override
  void dispose() {
    _langPrefs?.removeListener(_onLangsChanged);
    _fetching.dispose();
    super.dispose();
  }

  void _onLangsChanged() {
    if (mounted) setState(() {});
  }

  void _loadInstalledState() {
    if (widget.installedPkgsFn != null) return;
    try {
      if (Hive.isBoxOpen(TsundokuExtensionService.installedBoxName)) {
        final box = Hive.box<dynamic>(TsundokuExtensionService.installedBoxName);
        _installedPkgs.addAll(box.keys.cast<String>().where(_ownsPkg));
      }
    } catch (_) {}
  }

  bool _isInstalled(String pkg) {
    if (widget.installedPkgsFn != null) return widget.installedPkgsFn!(pkg);
    if (_installedPkgs.contains(pkg)) return true;
    try {
      if (Hive.isBoxOpen(TsundokuExtensionService.installedBoxName)) {
        return Hive.box<dynamic>(
              TsundokuExtensionService.installedBoxName,
            ).containsKey(pkg) &&
            _ownsPkg(pkg);
      }
    } catch (_) {}
    return false;
  }

  /// Installed for the ACTIVE profile (the APK itself is shared).
  bool _ownsPkg(String pkg) =>
      !sl.isRegistered<TsundokuManager>() ||
      sl.get<TsundokuManager>().owns(pkg);

  /// Pull-to-refresh entry (R30): refetch this repo index.
  Future<void> refreshCatalog() {
    if (mounted) _fetching.value = true;
    return _fetchCatalog();
  }

  Future<void> _fetchCatalog() async {
    try {
      final fn = widget.fetchIndexFn ?? TsundokuRepo.fetchIndex;
      final entries = await fn(RepoUrl(widget.url));
      if (mounted) {
        setState(() => _entries = entries);
        _fetching.value = false;
      }
    } catch (e) {
      if (mounted) {
        setState(() => _fetchErrorKind = classifyHumanError(e));
        _fetching.value = false;
      }
    }
  }

  String get _repoDisplayName {
    final uri = Uri.tryParse(widget.url);
    if (uri == null) return widget.url;
    final segs = uri.pathSegments;
    if (segs.length >= 2) return '${segs[0]}/${segs[1]}';
    return uri.host;
  }

  Future<void> _confirmRemove(BuildContext context) async {
    final ok = await AppDialog.confirm(
      context,
      title: context.l10n.removeRepo,
      message:
          context.l10n.alreadyInstalledExtensionsStay +
          context.l10n.youCanAddRepoBackLater,
      confirmLabel: context.l10n.removeDownloadTooltip,
      destructive: true,
    );
    if (ok == true) widget.onRemove?.call();
  }

  /// READ-ONLY check of this repo for extension updates via
  /// [TsundokuManager.checkRepoUpdates] (no download). Reports how many are
  /// available; the accent badge + "Update all" menu item then appear.
  Future<void> _checkForUpdates() async {
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    final mgr = _manager;
    if (mgr == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _checking = true);
    try {
      await mgr.checkRepoUpdates(widget.url);
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = context.l10n;
      }
      final pending = mgr.pendingUpdatesFor(widget.url).length;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(switch (mgr.checkStateFor(widget.url)) {
              UpdateCheckState.failed => l10n.updateCheckFailed,
              UpdateCheckState.unknown => l10n.updateCheckUnknown,
              UpdateCheckState.upToDate => l10n.alreadyUpToDate,
              UpdateCheckState.updatesAvailable =>
                pending == 1 ? l10n.oneUpdate : l10n.nUpdates(pending),
            }),
          ),
        );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// Installs a single entry, reporting whether it actually succeeded.
  ///
  /// [widget.installFn] is a test seam that returns `Future<void>` and throws
  /// on failure, so a non-throwing call always counts as success. The default
  /// path calls [TsundokuExtensionService.installFromRepo], which returns an empty list on download/load
  /// failure and throws DexTrustRefused on a trust-gate refusal — that emptiness is what we
  /// key success off of.
  Future<bool> _applyOne(AniyomiRepoEntry entry, TsundokuManager mgr) async {
    if (widget.installFn != null) {
      await widget.installFn!(entry);
      return true;
    }
    final providers = await TsundokuExtensionService().installFromRepo(
      entry,
      manager: mgr,
      confirm: (c) => showDexTrustConfirm(context, c),
    );
    return providers.isNotEmpty;
  }

  /// Applies every pending update for this repo (re-installs each newer entry)
  /// via [widget.installFn] or the default [TsundokuExtensionService.installFromRepo].
  ///
  /// Only clears a package's pending update when its install actually
  /// succeeded — a failed download must keep reporting the source as
  /// outdated rather than silently clearing the badge.
  Future<void> _updateAll() async {
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    final mgr = _manager;
    if (mgr == null || _updating) return;
    final messenger = ScaffoldMessenger.of(context);
    final updates = List<TsundokuUpdate>.from(mgr.updatesFor(widget.url));
    if (updates.isEmpty) return;
    // AY25: daftar stale/gagal tak terinstal diam-diam.
    if (!updateAllAllowed(mgr.checkStateFor(widget.url))) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              mgr.checkStateFor(widget.url) == UpdateCheckState.failed
                  ? context.l10n.updateCheckFailed
                  : context.l10n.updateCheckUnknown,
            ),
          ),
        );
      return;
    }
    setState(() => _updating = true);
    final receiptItems = <UpdateReceiptItem>[];
    DexTrustRefused? refusal;
    try {
      for (final u in updates) {
        if (mgr.isUpdateOptedOut(u.pkg)) {
          receiptItems.add(
            UpdateReceiptItem(
              pkg: u.pkg,
              name: u.name,
              outcome: UpdateItemOutcome.skippedOptOut,
            ),
          );
          continue;
        }
        try {
          if (await _applyOne(u.entry, mgr)) {
            mgr.clearUpdatesForPkg(u.pkg);
            receiptItems.add(
              UpdateReceiptItem(
                pkg: u.pkg,
                name: u.name,
                outcome: UpdateItemOutcome.updated,
              ),
            );
          } else {
            receiptItems.add(
              UpdateReceiptItem(
                pkg: u.pkg,
                name: u.name,
                outcome: UpdateItemOutcome.failed,
              ),
            );
          }
        } on DexTrustRefused catch (e) {
          // A gate refusal is not a silent skip: surface its reason
          // after the loop (R52 review MEDIUM-4).
          refusal ??= e;
          receiptItems.add(
            UpdateReceiptItem(
              pkg: u.pkg,
              name: u.name,
              outcome: UpdateItemOutcome.refused,
            ),
          );
        } catch (_) {
          receiptItems.add(
            UpdateReceiptItem(
              pkg: u.pkg,
              name: u.name,
              outcome: UpdateItemOutcome.failed,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
    final receipt = UpdateAllReceipt(receiptItems);
    final done = receipt.updatedCount;
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            [
              if (refusal != null)
                dexTrustRefusalMessage(l10n, refusal)
              else
                l10n.updatedSourcesCount(done, done == 1 ? '' : 's'),
              if (receipt.namesOf(UpdateItemOutcome.failed).isNotEmpty)
                l10n.updateReceiptFailed(
                  receipt.namesOf(UpdateItemOutcome.failed).join(', '),
                ),
              if (receipt
                  .namesOf(UpdateItemOutcome.skippedOptOut)
                  .isNotEmpty)
                l10n.updateReceiptSkipped(
                  receipt
                      .namesOf(UpdateItemOutcome.skippedOptOut)
                      .join(', '),
                ),
            ].join(' \u00b7 '),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _fetching,
    builder: (context, fetching, _) => _buildSection(context, fetching),
  );

  Widget _buildSection(BuildContext context, bool fetching) {
    final searching = widget.query.trim().isNotEmpty;
    // While searching, a fully-loaded section with zero matches disappears
    // entirely (matching the CloudStream screen's behavior).
    if (searching &&
        !fetching &&
        _fetchErrorKind == null &&
        _filteredEntries.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Row(
                      children: [
                        AnimatedRotation(
                          turns: _expanded ? 0 : -0.25,
                          duration: const Duration(milliseconds: 200),
                          child: const Icon(
                            Icons.expand_more,
                            color: AppColors.textSecondary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _repoDisplayName,
                                style: AppText.headline,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                fetching
                                    ? context.l10n.loading
                                    : _fetchErrorKind != null
                                    ? context.l10n.failedToLoad
                                    : '${headerRowCount(totalRows: _entries?.length ?? 0, filteredRows: _filteredEntries.length)} extension'
                                          '${headerRowCount(totalRows: _entries?.length ?? 0, filteredRows: _filteredEntries.length) == 1 ? '' : 's'}',
                                style: AppText.caption.copyWith(
                                  color: _fetchErrorKind != null
                                      ? AppColors.accent
                                      : AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // "N updates" pill when this repo has installed extensions
                // with a newer version available (tap → update all). Hidden
                // entirely when the manager isn't DI-registered (tests).
                Builder(
                  builder: (context) {
                    final mgr = _manager;
                    if (mgr == null) return const SizedBox.shrink();
                    return AnimatedBuilder(
                      animation: mgr,
                      builder: (context, _) {
                        final n = mgr.pendingUpdatesFor(widget.url).length;
                        if (n == 0) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsetsDirectional.only(end: 2),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _headerBusy ||
                                    !updateAllAllowed(
                                      mgr.checkStateFor(widget.url),
                                    )
                                ? null
                                : _updateAll,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                n == 1 ? context.l10n.oneUpdate : '$n updates',
                                style: AppText.caption.copyWith(
                                  color: AppColors.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert,
                    color: AppColors.textSecondary,
                  ),
                  color: AppColors.surface2,
                  onSelected: (v) {
                    if (_headerBusy) return;
                    if (v == 'refresh') _fetchCatalog();
                    if (v == 'check') _checkForUpdates();
                    if (v == 'update_all') _updateAll();
                    if (v == 'remove') _confirmRemove(context);
                  },
                  itemBuilder: (_) {
                    // Null manager (not DI-registered) reads as "no updates":
                    // "check" stays available, "update_all" stays hidden.
                    final mgr = _manager;
                    final pendingUpdates =
                        mgr?.pendingUpdatesFor(widget.url) ?? const [];
                    bool enabled(RepoHeaderAction a) =>
                        repoHeaderActionEnabled(
                          action: a,
                          checking: _checking,
                          updating: _updating,
                        ) &&
                        _busyRows.isEmpty;
                    return [
                      PopupMenuItem(
                        value: 'refresh',
                        enabled: enabled(RepoHeaderAction.refresh),
                        child: Text(
                          context.l10n.refresh,
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'check',
                        enabled: enabled(RepoHeaderAction.check),
                        child: Text(
                          _checking
                              ? context.l10n.checkingForUpdates
                              : context.l10n.checkForUpdates,
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (pendingUpdates.isNotEmpty)
                        PopupMenuItem(
                          value: 'update_all',
                          enabled:
                              enabled(RepoHeaderAction.updateAll) &&
                              mgr != null &&
                              updateAllAllowed(
                                mgr.checkStateFor(widget.url),
                              ),
                          child: Text(
                            context.l10n.updateAllCount(pendingUpdates.length),
                            style: AppText.body.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                      if (widget.onRemove != null)
                        PopupMenuItem(
                          value: 'remove',
                          enabled: enabled(RepoHeaderAction.remove),
                          child: Text(
                            context.l10n.removeRepo2,
                            style: AppText.body.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                    ];
                  },
                ),
              ],
            ),
          ),
          // ── Collapsible extension list (search forces it open) ───────────
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: !(_expanded || searching)
                ? const SizedBox(width: double.infinity)
                : _buildBody(fetching),
          ),
        ],
      ),
    );
  }

  /// The fetched entries filtered by the live search query, the language
  /// picker (when registered — off in tests, so every entry shows there)
  /// and the 18+ toggle: NSFW-flagged entries (mixed content warnings
  /// included) stay hidden — search included — until
  /// [PlaybackPrefs.nsfwSources] is explicitly on (off by default;
  /// unregistered prefs read as off too).
  List<AniyomiRepoEntry> get _filteredEntries {
    final enabled = _langPrefs == null
        ? null
        : (_langPrefs.enabled ?? defaultSourceLangs());
    final showNsfw =
        sl.isRegistered<PlaybackPrefs>() && sl<PlaybackPrefs>().nsfwSources;
    return [
      for (final e in _entries ?? const <AniyomiRepoEntry>[])
        if ((!e.nsfw || showNsfw) &&
            sourceSearchMatches(widget.query, e.name, e.lang) &&
            (enabled == null || sourceLangVisible(e.lang, enabled)))
          e,
    ];
  }

  Widget _buildBody(bool fetching) {
    if (fetching) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.accent,
            ),
          ),
        ),
      );
    }
    if (_fetchErrorKind != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          context.l10n.failedToLoadError(
            humanErrorMessageForKind(context.l10n, _fetchErrorKind!),
          ),
          textAlign: TextAlign.center,
          style: AppText.caption.copyWith(color: AppColors.textSecondary),
        ),
      );
    }
    final entries = _filteredEntries;
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          context.l10n.noExtensionsFoundInThisRepo,
          textAlign: TextAlign.center,
          style: AppText.caption,
        ),
      );
    }
    // keiyoushi ships 1,300+ extensions in one repo, so an eager Column here
    // meant ~2,700 widgets built in a single frame. Capping the height gives
    // the ListView a real viewport, so only the visible rows get built; a repo
    // whose list is shorter than the cap still sizes to its content and looks
    // exactly like it did before.
    //
    // ponytail: a capped inner scroller rather than slivers — hoisting the rows
    // into the tab's scroll view would mean rewriting it as a CustomScrollView
    // and giving up the collapse animation. Worth doing if nested scrolling
    // with several large repos open turns out to annoy people.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: ListView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        itemCount: entries.length,
        itemBuilder: (context, i) {
          final entry = entries[i];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(
                height: 0.5,
                thickness: 0.5,
                color: AppColors.hairline,
              ),
              _TsundokuExtensionRow(
                entry: entry,
                installed: _isInstalled(entry.pkg),
                headerBusy: _headerBusy,
                hasPendingUpdate:
                    _manager?.updatesFor(widget.url).any(
                          (u) => u.pkg == entry.pkg,
                        ) ??
                    false,
                updateOptedOut:
                    _manager?.isUpdateOptedOut(entry.pkg) ?? false,
                onToggleOptOut: (v) async {
                  await _manager?.ensureUpdateOptOutBox();
                  await _manager?.setUpdateOptedOut(entry.pkg, v);
                  if (mounted) setState(() {});
                },
                onBusyChanged: (busy) {
                  if (!mounted) return;
                  setState(() {
                    if (busy) {
                      _busyRows.add(entry.pkg);
                    } else {
                      _busyRows.remove(entry.pkg);
                    }
                  });
                },
                installFn: widget.installFn,
                uninstallFn: widget.uninstallFn,
                onInstalled: () =>
                    setState(() => _installedPkgs.add(entry.pkg)),
                onUninstalled: () =>
                    setState(() => _installedPkgs.remove(entry.pkg)),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One extension row
// ---------------------------------------------------------------------------

class _TsundokuExtensionRow extends StatefulWidget {
  const _TsundokuExtensionRow({
    required this.entry,
    required this.installed,
    required this.onInstalled,
    required this.onUninstalled,
    this.installFn,
    this.uninstallFn,
    this.headerBusy = false,
    this.hasPendingUpdate = false,
    this.updateOptedOut = false,
    this.onToggleOptOut,
    this.onBusyChanged,
  });

  final AniyomiRepoEntry entry;
  final bool installed;
  final VoidCallback onInstalled;
  final VoidCallback onUninstalled;
  final Future<void> Function(AniyomiRepoEntry entry)? installFn;
  final Future<void> Function(String pkg)? uninstallFn;
  /// AY25: kepala sibuk menonaktifkan aksi baris; baris sibuk
  /// dilaporkan ke kepala; opt-out per item di baris berupdate.
  final bool headerBusy;
  final bool hasPendingUpdate;
  final bool updateOptedOut;
  final Future<void> Function(bool optedOut)? onToggleOptOut;
  final void Function(bool busy)? onBusyChanged;

  @override
  State<_TsundokuExtensionRow> createState() => _TsundokuExtensionRowState();
}

class _TsundokuExtensionRowState extends State<_TsundokuExtensionRow> {
  bool _busy = false;

  AniyomiRepoEntry get _entry => widget.entry;

  String get _meta {
    final parts = <String>[
      if (_entry.lang.isNotEmpty) _entry.lang,
      if (_entry.version.isNotEmpty) 'v${_entry.version}',
      if (!widget.installed &&
          sl.isRegistered<TsundokuManager>() &&
          sl.get<TsundokuManager>().allInstalled.any(
            (p) => p.pkg == _entry.pkg,
          ))
        kOnDeviceTag,
    ];
    return parts.isEmpty ? 'tsundoku' : parts.join(' • ');
  }

  Future<void> _install() async {
    // Peringatan komunitas wajib sebelum unduh/pasang: bukan resmi
    // Hutatsu, risiko keamanan/konten, nama+penandatangan+repo,
    // Lanjut/Batal pilihan pengguna. Batal = nol unduhan/pasang.
    // Gerbang signer DEX R52 tetap berjalan sesudah Lanjut.
    final proceed = await showCommunityInstallWarning(
      context,
      name: _entry.name,
      signer: _entry.signingKey.value ?? '',
      repo: communityRepoLabel(_entry.apkUrl),
    );
    if (!proceed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Captured BEFORE the download, alongside the messenger and for the same
    // reason: the row can be gone by the time it finishes — the user leaves,
    // or the list rebuilds — and [State.context] is `_element!`, which throws
    // once it is. Reading `context.l10n` afterwards took out the catch block
    // too, so a failed install said nothing at all instead of saying why.
    // The messenger is the app-level one, so it still shows the snackbar.
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    setState(() => _busy = true);
    widget.onBusyChanged?.call(true);
    try {
      if (widget.installFn != null) {
        await widget.installFn!(_entry);
      } else {
        final mgr = sl.isRegistered<TsundokuManager>()
            ? sl.get<TsundokuManager>()
            : null;
        final providers = await TsundokuExtensionService().installFromRepo(
          _entry,
          manager: mgr,
          confirm: (c) => showDexTrustConfirm(context, c),
        );
        // Re-read after the await: the locale may have changed meanwhile.
        if (mounted) {
          l10n = context.l10n;
        }
        // installFromRepo returns an empty list on download/load failure
        // (and throws DexTrustRefused on a gate refusal, mapped below).
        // Treat "no source loaded" as a failure so we don't mislabel context.l10n.installed.
        if (providers.isEmpty) {
          throw Exception(l10n.noSourceLoaded);
        }
      }
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = context.l10n;
      }
      widget.onInstalled();
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(l10n.installedName(_entry.name))),
        );
    } catch (e) {
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(dexTrustFailureMessage(l10n, e, l10n.installFailed(humanErrorMessage(l10n, e))))));
    } finally {
      widget.onBusyChanged?.call(false);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uninstall() async {
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    final ok = await AppDialog.confirm(
      context,
      title: context.l10n.uninstallNameQuestion(_entry.name),
      message: context.l10n.thisRemovesTheExtensionFromYourInstalledSources,
      confirmLabel: context.l10n.uninstall,
      destructive: true,
    );
    if (ok != true) return;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    widget.onBusyChanged?.call(true);
    try {
      if (widget.uninstallFn != null) {
        await widget.uninstallFn!(_entry.pkg);
      } else {
        await _defaultUninstall();
      }
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = context.l10n;
      }
      widget.onUninstalled();
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(l10n.uninstalledName(_entry.name))),
        );
    } catch (e) {
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(l10n.uninstallFailed(humanErrorMessage(l10n, e)))),
        );
    } finally {
      widget.onBusyChanged?.call(false);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _defaultUninstall() async {
    // Same helper as the source tile: box entry AND the APK. The APK is what
    // actually resurrects the source — `loadInstalled` re-reads the directory
    // on every cold start — so deleting only the box entry left the extension
    // to come back on the next launch.
    // Another profile may still have it: then only this profile's copy goes.
    if (sl.isRegistered<TsundokuManager>() &&
        !await sl.get<TsundokuManager>().releaseExtension(
          _entry.pkg,
        )) {
      return;
    }
    final failure = await TsundokuExtensionService.uninstall(_entry.pkg);
    // Remove from the manager so the source disappears from the picker.
    // Unlike AniyomiManager (whose store is Map<String, BaseProvider> and so
    // needs an `is AniyomiProvider` narrowing check), TsundokuManager._sources is
    // already typed Map<String, TsundokuProvider> — removeWhere's predicate
    // takes a TsundokuProvider directly, so no type check is needed here.
    if (sl.isRegistered<TsundokuManager>()) {
      sl.get<TsundokuManager>().removeWhere(
        (p) => p.pkg == _entry.pkg,
      );
    }
    if (failure != null) {
      ErrorReporting.debug('repo-tab uninstall ${_entry.pkg}: $failure', context: 'tsundoku');
    }
  }

  @override
  Widget build(BuildContext context) {
    final installed = widget.installed;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Row(
        children: [
          // The index names the icon, so a browse row can show the real logo
          // before anything is installed.
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: SourceIconTile(name: _entry.name, icon: _entry.iconUrl),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _entry.name,
                        style: AppText.headline.copyWith(fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_entry.nsfw) ...[
                      const SizedBox(width: 8),
                      _NsfwBadge(),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(_meta, style: AppText.caption),
                if (widget.hasPendingUpdate)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: widget.updateOptedOut,
                        visualDensity: VisualDensity.compact,
                        onChanged: _busy || widget.headerBusy
                            ? null
                            : (v) =>
                                  widget.onToggleOptOut?.call(v ?? false),
                      ),
                      Flexible(
                        child: Text(
                          context.l10n.skipThisUpdate,
                          style: AppText.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (_busy)
            SizedBox(
              width: 96,
              height: 36,
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.accent,
                  ),
                ),
              ),
            )
          else if (installed)
            OutlinedButton(
              onPressed: widget.headerBusy ? null : _uninstall,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                side: BorderSide(
                  color: AppColors.textSecondary.withValues(alpha: 0.4),
                ),
                minimumSize: const Size(96, 36),
                shape: const StadiumBorder(),
              ),
              child: Text(context.l10n.installed),
            )
          else
            FilledButton(
              onPressed: widget.headerBusy ? null : _install,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(96, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(context.l10n.install),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// NSFW badge (local copy; mirrors the one in aniyomi_repo_tab.dart /
// sources_screen.dart)
// ---------------------------------------------------------------------------

class _NsfwBadge extends StatelessWidget {
  const _NsfwBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
      ),
      child: Text(
        context.l10n.nsfw,
        style: AppText.overline.copyWith(
          color: AppColors.accent,
          fontWeight: FontWeight.w700,
          fontSize: 9,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Test seam: builds a bare _TsundokuRepoSection with an injected TsundokuManager
// so widget tests can drive checkRepoUpdates()/updatesFor() without touching
// sl<TsundokuManager>() or the network.
// ---------------------------------------------------------------------------

@visibleForTesting
Widget debugTsundokuRepoSection({
  required WebUrl url,
  required TsundokuManager manager,
  required Future<List<AniyomiRepoEntry>> Function(RepoUrl url) fetchIndexFn,
  Future<void> Function(AniyomiRepoEntry entry)? installFn,
  bool Function(String pkg)? installedPkgsFn,
  VoidCallback? onRemove,
}) => _TsundokuRepoSection(
  url: url,
  onRemove: onRemove,
  fetchIndexFn: fetchIndexFn,
  installFn: installFn,
  installedPkgsFn: installedPkgsFn,
  managerOverride: manager,
);
