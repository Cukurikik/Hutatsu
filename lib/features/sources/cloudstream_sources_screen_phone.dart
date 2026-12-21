// CloudStream sources — phone UI.
part of 'cloudstream_sources_screen.dart';

/// Failure text for a phone snack: a profile on the main profile's list
/// gets the localized locked sentence bare (the same key the other
/// sources screens use), anything else keeps its wrapped prefix with
/// the human localized error inside. Mirrors the TV twin's
/// `_csTvFailureMessage`; before this the phone showed only the generic
/// human error for a locked profile, and deleteRepo had no catch at all.
String _csPhoneFailureMessage(AppLocalizations l10n, Object e, String wrapped) =>
    e is SourcesLockedException ? l10n.restoreSourcesLockedFailed : wrapped;

// ---------------------------------------------------------------------------
// Phone view
// ---------------------------------------------------------------------------

class _CsPhoneView extends StatefulWidget {
  const _CsPhoneView();

  @override
  State<_CsPhoneView> createState() => _CsPhoneViewState();
}

class _CsPhoneViewState extends State<_CsPhoneView> {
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
          title: Text(context.l10n.cloudStream, style: AppText.barTitle),
          bottom: sourcesTabBar([
            context.l10n.installed,
            context.l10n.repositories,
            'Updates',
          ]),
        ),
        floatingActionButton: sourcesFab(
          onPressed: () => _showAddCsRepoDialog(context),
          label: context.l10n.addCloudStreamRepo,
        ),
        // NOT const: a const TabBarView is canonicalized, so the outer
        // ListenableBuilder's rebuild would hand Flutter the identical subtree
        // and skip it — the install/enable state would never refresh. A fresh
        // instance lets the manager's notifyListeners() reach the tabs.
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
              ecosystem: DexEcosystem.cloudstream,
              onAccept: (entry) =>
                  sl<CloudStreamManager>().acceptQuarantined(entry),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _CsInstalledTab(query: _query),
                  _CsReposTab(query: _query),
                  const _CsUpdatesTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Updates tab: every installed plugin with a newer version in its repo.
class _CsUpdatesTab extends StatelessWidget {
  const _CsUpdatesTab();

  @override
  Widget build(BuildContext context) {
    final manager = sl<CloudStreamManager>();
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) => SourceUpdatesTab(
        items: [
          for (final g in manager.repoGroups)
            if (g.url.isNotEmpty)
              for (final u in manager.updatesFor(RepoUrl(g.url)))
                if (_csShowNsfw() ||
                    !g.catalog.any(
                      (m) => m.internalName == u.internalName && m.isNsfw,
                    ))
                SourceUpdateItem(
                  id: EntityId('${g.url}|${u.internalName}'),
                  name: u.name,
                  detail: 'v${u.installedVersion} → v${u.onlineVersion}',
                  group: g.name.isNotEmpty ? g.name : null,
                  apply: () => manager.updatePlugin(u, repoUrl: RepoUrl(g.url), confirm: (c) => showDexTrustConfirm(context, c),),
                ),
        ],
      ),
    );
  }
}

/// Installed tab body — CS sources grouped by origin repo.
class _CsInstalledTab extends StatelessWidget {
  const _CsInstalledTab({this.query = ''});

  final String query;

  @override
  Widget build(BuildContext context) {
    final groups = _csVisibleGroups(sl<CloudStreamManager>().repoGroups);
    // Search: keep only matching sources; drop groups left with none.
    final installedGroups = [
      for (final g in groups)
        if (g.sources.any((s) => sourceSearchMatches(query, s.displayName)))
          CsRepoGroup(
            url: g.url,
            name: g.name,
            owner: g.owner,
            catalog: g.catalog,
            sources: [
              for (final s in g.sources)
                if (sourceSearchMatches(query, s.displayName)) s,
            ],
          ),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (installedGroups.isEmpty)
          EmptyState(
            icon: Icons.dns_rounded,
            message: query.trim().isEmpty
                ? context.l10n.noCloudStreamSourcesInstalled
                : 'No installed sources match "${query.trim()}".',
          )
        else
          BlocBuilder<ActiveSourceCubit, String>(
            builder: (context, activeId) => Column(
              children: [
                for (final group in installedGroups)
                  _CsScreenInstalledGroup(group: group, activeId: EntityId(activeId)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Repositories tab body — add repo action + repo browse/install sections.
class _CsReposTab extends StatelessWidget {
  const _CsReposTab({this.query = ''});

  final String query;

  @override
  Widget build(BuildContext context) {
    final searching = query.trim().isNotEmpty;
    final all = _csVisibleGroups(sl<CloudStreamManager>().repoGroups);
    // Search: keep only matching catalog plugins; drop repos left with none.
    final groups = !searching
        ? all
        : [
            for (final g in all)
              if (g.catalog.any(
                (m) => sourceSearchMatches(query, m.name, m.language),
              ))
                CsRepoGroup(
                  url: g.url,
                  name: g.name,
                  owner: g.owner,
                  catalog: [
                    for (final m in g.catalog)
                      if (sourceSearchMatches(query, m.name, m.language)) m,
                  ],
                  sources: g.sources,
                ),
          ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (groups.isEmpty)
          EmptyState(
            icon: Icons.cloud_outlined,
            message: searching
                ? context.l10n.noExtensionsMatchQuery(query.trim())
                : context.l10n.noCloudStreamReposAddedYetTap(
                    context.l10n.addCSRepo,
                  ),
          )
        else
          BlocBuilder<ActiveSourceCubit, String>(
            builder: (context, activeId) => Column(
              children: [
                for (final group in groups)
                  _CsScreenRepoSection(
                    group: group,
                    activeId: EntityId(activeId),
                    searching: searching,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Prompts for a CloudStream repo URL, then adds it via [CloudStreamManager].
/// The dialog owns its own controller (see [_CsScreenAddRepoDialog]) —
/// building one here and disposing it right after the await crashes the exit
/// animation.
Future<void> _showAddCsRepoDialog(BuildContext context) async {
  // Re-read after awaits below: the locale may have changed meanwhile.
  var l10n = context.l10n;
  final url = await showDialog<String>(
    context: context,
    builder: (_) => _CsScreenAddRepoDialog(
      addedUrls: [
        for (final g in sl<CloudStreamManager>().repoGroups)
          if (g.url.isNotEmpty) g.url,
      ],
    ),
  );
  if (url == null || url.isEmpty) return;
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final count = await sl<CloudStreamManager>().addRepo(WebUrl(url));
    // Re-read after the await: the locale may have changed meanwhile.
    if (context.mounted) {
      l10n = context.l10n;
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? l10n.repoAdded
                : l10n.repoAddedWithSourcesAvailable(count),
          ),
        ),
      );
  } on CsRepoShortcodeException catch (e) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(humanErrorMessage(l10n, e))));
  } catch (e) {
  // Re-read after the await: the locale may have changed meanwhile.
  if (context.mounted) {
    l10n = context.l10n;
  }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(_csPhoneFailureMessage(l10n, e, l10n.failedToAddRepo(humanErrorMessage(l10n, e))))),
      );
  }
}

// ---------------------------------------------------------------------------
// Lifted verbatim from sources_screen.dart — Installed-tab CloudStream group
// (renamed with a CsScreen prefix to avoid collisions with the originals).
// ---------------------------------------------------------------------------

/// Installed-tab CloudStream group — a chevron header with the UPPERCASE repo
/// [CsRepoGroup.name] and source count, over a surface card of shared
/// [_CsScreenSourceRow]s with 0.5 dividers.
class _CsScreenInstalledGroup extends StatefulWidget {
  const _CsScreenInstalledGroup({required this.group, required this.activeId});

  final CsRepoGroup group;
  final EntityId activeId;

  @override
  State<_CsScreenInstalledGroup> createState() =>
      _CsScreenInstalledGroupState();
}

class _CsScreenInstalledGroupState extends State<_CsScreenInstalledGroup> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final sources = widget.group.sources;
    final title = widget.group.name.isNotEmpty
        ? widget.group.name
        : context.l10n.cloudStream;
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
                    title.toUpperCase(),
                    style: AppText.overline.copyWith(
                      color: AppColors.textTertiary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${sources.length}',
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
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < sources.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 0.5,
                            thickness: 0.5,
                            color: AppColors.hairline,
                          ),
                        _CsScreenSourceRow(
                          source: sources[i],
                          activeId: widget.activeId,
                          group: widget.group,
                        ),
                      ],
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

/// The shared CloudStream source row — no leading icon, `Padding(16,8,6,8)`
/// over a name (accented + w600 when this is the active source, dimmed when
/// disabled) and a `context.l10n.cloudstream` meta line, then a [Switch.adaptive] for
/// enable/disable. The row body (not the switch) is tappable to make this the
/// active source. CloudStream has no per-source settings screen state beyond
/// the shared [SourceSettingsScreen], reached via the tune icon.
class _CsScreenSourceRow extends StatefulWidget {
  const _CsScreenSourceRow({
    required this.source,
    required this.activeId,
    required this.group,
  });

  final CloudStreamProvider source;
  final EntityId activeId;
  final CsRepoGroup group;

  @override
  State<_CsScreenSourceRow> createState() => _CsScreenSourceRowState();
}

class _CsScreenSourceRowState extends State<_CsScreenSourceRow> {
  bool _removing = false;

  Future<void> _uninstall() async {
    final source = widget.source;
    final internalName = (source.sourcePlugin ?? source.name).split('@').first;
    final plugin =
        widget.group.catalog
            .where((p) => p.internalName == internalName)
            .firstOrNull ??
        CsPluginMeta(
          internalName: internalName,
          name: source.displayName,
          url: WebUrl(''),
          version: 0,
        );
    setState(() => _removing = true);
    try {
      await _uninstallCsPlugin(context, plugin, RepoUrl(widget.group.url));
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final manager = sl<CloudStreamManager>();
    final enabled = manager.isEnabled(source.sourceId);
    final active = source.sourceId == SourceId(widget.activeId);
    final nameColor = !enabled
        ? AppColors.textSecondary
        : active
        ? AppColors.accent
        : AppColors.textPrimary;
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
              // A loaded plugin has no icon of its own; the catalog entry it
              // came from does.
              child: SourceIconTile(
                name: source.displayName,
                icon: cloudStreamIconUrls()[source.sourceId],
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
                  Text(context.l10n.cloudstream, style: AppText.caption),
                ],
              ),
            ),
            Switch.adaptive(
              value: enabled,
              activeTrackColor: AppColors.accent,
              activeThumbColor: AppColors.textPrimary,
              inactiveTrackColor: AppColors.surface2,
              inactiveThumbColor: AppColors.textSecondary,
              onChanged: (v) => manager.setEnabled(source.sourceId, v),
            ),
            IconButton(
              tooltip: context.l10n.sourceSettings,
              icon: const Icon(Icons.tune_rounded, size: 20),
              color: AppColors.textSecondary,
              onPressed: () => Navigator.of(context).pushSourceSettings<void>(SourceSettingsRouteArgs(sourceId: source.sourceId, repoUrl: '', displayName: source.displayName)),
            ),
            IconButton(
              tooltip: context.l10n.uninstall,
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              color: AppColors.textSecondary,
              visualDensity: VisualDensity.compact,
              onPressed: _removing ? null : _uninstall,
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _uninstallCsPlugin(
  BuildContext context,
  CsPluginMeta plugin,
  RepoUrl repoUrl,
) async {
  final messenger = ScaffoldMessenger.of(context);
  // Re-read after awaits below: the locale may have changed meanwhile.
  var l10n = context.l10n;
  final ok = await AppDialog.confirm(
    context,
    title: l10n.uninstallNameQuestion(plugin.name),
    message: l10n.thisRemovesTheSourceFromYourInstalledList,
    confirmLabel: l10n.uninstall,
    destructive: true,
  );
  if (ok != true || !context.mounted) return;
  // Re-read after the await: the locale may have changed meanwhile.
  l10n = context.l10n;
  final successMessage = l10n.uninstalledName(plugin.name);
  try {
    await sl<CloudStreamManager>().uninstallPlugin(plugin, repoUrl: repoUrl);
    if (!messenger.mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(successMessage)));
  } catch (e) {
    if (!context.mounted || !messenger.mounted) return;
  // Re-read after the await: the locale may have changed meanwhile.
  l10n = context.l10n;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(_csPhoneFailureMessage(l10n, e, l10n.uninstallFailed(humanErrorMessage(l10n, e))))));
  }
}

// ---------------------------------------------------------------------------
// Lifted verbatim from sources_screen.dart — CloudStream tab repo section +
// helpers (renamed with a CsScreen prefix to avoid collisions).
// ---------------------------------------------------------------------------

/// Confirms then removes an entire CloudStream repo (its sources too) via
/// [CloudStreamManager.deleteRepo]; shows a context.l10n.removed snackbar on success.
Future<void> _confirmDeleteCsRepo(
  BuildContext context,
  CsRepoGroup group,
) async {
  // Re-read after awaits below: the locale may have changed meanwhile.
  var l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final ok = await AppDialog.confirm(
    context,
    title: context.l10n.removeRepository2,
    message: context.l10n.removeThisRepositoryAndItsSources,
    confirmLabel: context.l10n.removeDownloadTooltip,
    destructive: true,
  );
  if (ok != true) return;
  try {
    await sl<CloudStreamManager>().deleteRepo(group.url);
  } catch (e) {
    // deleteRepo refuses a locked profile too: snack the localized
    // locked sentence instead of letting it escape unhandled.
    if (context.mounted) {
      l10n = context.l10n;
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _csPhoneFailureMessage(l10n, e, humanErrorMessage(l10n, e)),
          ),
        ),
      );
    return;
  }
  // Re-read after the await: the locale may have changed meanwhile.
  if (context.mounted) {
    l10n = context.l10n;
  }
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(l10n.removed)));
}

/// READ-ONLY check of a CloudStream repo for plugin updates via
/// [CloudStreamManager.checkRepoUpdates] (no download). Reports how many
/// updates are available; the accent badge + per-plugin context.l10n.update buttons then
/// appear.
Future<void> _checkCsUpdates(BuildContext context, CsRepoGroup group) async {
  // Re-read after awaits below: the locale may have changed meanwhile.
  var l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(context.l10n.checkingForUpdates)));
  try {
    final mgr = sl<CloudStreamManager>();
    final updates = await mgr.checkRepoUpdates(group.url, force: true);
    // Re-read after the await: the locale may have changed meanwhile.
    if (context.mounted) {
      l10n = context.l10n;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            updates.isEmpty && mgr.checkFailedFor(group.url)
                ? l10n.updateCheckUnknown
                : updates.isEmpty
                ? l10n.upToDate
                : l10n.nUpdatesAvailable(updates.length),
          ),
        ),
      );
  } catch (e) {
  // Re-read after the await: the locale may have changed meanwhile.
  if (context.mounted) {
    l10n = context.l10n;
  }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(_csPhoneFailureMessage(l10n, e, l10n.checkFailed(humanErrorMessage(l10n, e))))));
  }
}

/// Applies all available updates for a repo (re-download newer `.cs3`s) via
/// [CloudStreamManager.updateRepo], with progress + an honest result count.
Future<void> _applyCsRepoUpdates(
  BuildContext context,
  CsRepoGroup group,
) async {
  // Re-read after awaits below: the locale may have changed meanwhile.
  var l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(context.l10n.updating)));
  try {
    final count = await sl<CloudStreamManager>().updateRepo(group.url, confirm: (c) => showDexTrustConfirm(context, c),);
    // Re-read after the await: the locale may have changed meanwhile.
    if (context.mounted) {
      l10n = context.l10n;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? l10n.alreadyUpToDate
                : l10n.updatedNSources(count),
          ),
        ),
      );
  } catch (e) {
  // Re-read after the await: the locale may have changed meanwhile.
  if (context.mounted) {
    l10n = context.l10n;
  }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(dexTrustFailureMessage(l10n, e, _csPhoneFailureMessage(l10n, e, l10n.updateFailed(humanErrorMessage(l10n, e)))))));
  }
}

/// A CloudStream repo card. Lists the repo's CATALOG — every plugin it
/// advertises — each with an Install / Installed (uninstall) button,
/// CloudStream-Extensions style. Adding a repo no longer installs anything;
/// the user installs the ones they want from here. The ⋮ menu checks for
/// updates / removes the repo. Activation + enable/disable of installed
/// sources lives in the Installed zone above.
///
/// For repos added before per-plugin install existed the catalog is fetched
/// lazily ([CloudStreamManager.ensureCatalog]); already-installed sources are
/// shown as Installed. The synthetic "Other" group (empty url) lists orphan
/// installed sources with an uninstall action and no ⋮ menu.
class _CsScreenRepoSection extends StatefulWidget {
  const _CsScreenRepoSection({
    required this.group,
    required this.activeId,
    this.searching = false,
  });

  final CsRepoGroup group;
  final EntityId activeId;

  /// True while a search query is active: the section stays expanded so the
  /// matches are visible, and the lazy catalog fetch is skipped (the filtered
  /// catalog handed in may be a subset of the real one).
  final bool searching;

  @override
  State<_CsScreenRepoSection> createState() => _CsScreenRepoSectionState();
}

class _CsScreenRepoSectionState extends State<_CsScreenRepoSection> {
  bool _expanded = true;
  bool _fetching = false;

  CsRepoGroup get group => widget.group;

  @override
  void initState() {
    super.initState();
    _maybeFetchCatalog();
  }

  @override
  void didUpdateWidget(covariant _CsScreenRepoSection old) {
    super.didUpdateWidget(old);
    if (old.group.url != group.url) _maybeFetchCatalog();
  }

  /// Lazily pull a repo's catalog if we don't have it yet (legacy repos).
  void _maybeFetchCatalog() {
    if (widget.searching) return;
    if (group.url.isEmpty || group.catalog.isNotEmpty || _fetching) return;
    setState(() => _fetching = true);
    sl<CloudStreamManager>().ensureCatalog(group.url).whenComplete(() {
      if (mounted) setState(() => _fetching = false);
    });
  }

  /// Pseudo-catalog for the synthetic "Other" group, built from orphan
  /// sources so they can still be uninstalled.
  List<CsPluginMeta> get _otherCatalog => [
    for (final s in group.sources)
      CsPluginMeta(
        internalName: (s.sourcePlugin ?? s.name).split('@').first,
        name: s.displayName,
        url: WebUrl(''),
        version: 0,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final manager = sl<CloudStreamManager>();
    final isOther = group.url.isEmpty;
    final updates = isOther
        ? const <CsUpdate>[]
        : manager.updatesFor(RepoUrl(group.url));
    final catalog = isOther ? _otherCatalog : group.catalog;
    final installedCount = isOther
        ? group.sources.length
        : catalog
              .where(
                (p) => manager.isPluginInstalled(
                  p.internalName,
                  repoUrl: RepoUrl(group.url),
                ),
              )
              .length;
    final title = group.name.isNotEmpty ? group.name : context.l10n.cloudStream;
    final owner = group.owner.isNotEmpty
        ? group.owner
        : (group.url.isNotEmpty ? group.url : null);
    final subtitle = isOther
        ? '${group.sources.length} installed'
        : (catalog.isEmpty
              ? (owner ?? context.l10n.cloudstream)
              : '$installedCount of ${catalog.length} installed'
                    '${owner != null ? ' • $owner' : ''}');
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
                                title,
                                style: AppText.headline,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                style: AppText.caption.copyWith(
                                  color: AppColors.textTertiary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // "N updates" pill when this repo has installed plugins with a
                // newer version available (tap → apply all).
                if (updates.isNotEmpty)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _applyCsRepoUpdates(context, group),
                    child: Container(
                      margin: const EdgeInsetsDirectional.only(end: 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        updates.length == 1
                            ? context.l10n.oneUpdate
                            : '${updates.length} updates',
                        style: AppText.caption.copyWith(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                // The synthetic "Other" group has an empty url and isn't a
                // real repo, so it gets no actions menu.
                if (group.url.isNotEmpty)
                  PopupMenuButton<String>(
                    icon: const Icon(
                      Icons.more_vert,
                      color: AppColors.textSecondary,
                    ),
                    color: AppColors.surface2,
                    onSelected: (v) {
                      if (v == 'check') _checkCsUpdates(context, group);
                      if (v == 'update') _applyCsRepoUpdates(context, group);
                      if (v == 'remove') _confirmDeleteCsRepo(context, group);
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'check',
                        child: Text(
                          context.l10n.checkForUpdates,
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (updates.isNotEmpty)
                        PopupMenuItem(
                          value: 'update',
                          child: Text(
                            'Update all (${updates.length})',
                            style: AppText.body.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                      PopupMenuItem(
                        value: 'remove',
                        child: Text(
                          context.l10n.removeRepo2,
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          // Collapsible catalog list (install one by one). A live search
          // forces the section open so its matches are visible.
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: !(_expanded || widget.searching)
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (catalog.isEmpty && _fetching)
                        Padding(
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
                        )
                      else if (catalog.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            context.l10n.noInstallableSourcesFoundInThisRepo,
                            textAlign: TextAlign.center,
                            style: AppText.caption,
                          ),
                        )
                      else
                        // Lazy rows: a repo can hold hundreds of plugins and an
                        // eager list built them all in one frame (scroll lag).
                        // The capped height gives the list a real viewport so
                        // only visible rows are built.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
                          ),
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: catalog.length,
                            itemBuilder: (context, i) {
                              final plugin = catalog[i];
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Divider(
                                    height: 0.5,
                                    thickness: 0.5,
                                    color: AppColors.hairline,
                                  ),
                                  _CsScreenPluginRow(
                                    key: ValueKey(
                                      '${group.url}|${plugin.internalName}',
                                    ),
                                    plugin: plugin,
                                    repoUrl: RepoUrl(group.url),
                                    installed: manager.isPluginInstalled(
                                      plugin.internalName,
                                      repoUrl: RepoUrl(group.url),
                                    ),
                                    update: isOther
                                        ? null
                                        : manager.updateFor(
                                            plugin.internalName,
                                            RepoUrl(group.url),
                                          ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Lifted verbatim from sources_screen.dart — plugin catalog row.
// ---------------------------------------------------------------------------

class _CsScreenPluginRow extends StatefulWidget {
  const _CsScreenPluginRow({
    super.key,
    required this.plugin,
    required this.installed,
    this.repoUrl = const RepoUrl(''),
    this.update,
  });

  final CsPluginMeta plugin;
  final bool installed;

  /// The repository this catalog row belongs to — threaded into install /
  /// uninstall so the cache file is tagged per repo (same plugin, two repos →
  /// two independent installs).
  final RepoUrl repoUrl;

  /// A newer version available for this (installed) plugin, or null. When
  /// set, the row shows an context.l10n.update button instead of context.l10n.installed.
  final CsUpdate? update;

  @override
  State<_CsScreenPluginRow> createState() => _CsScreenPluginRowState();
}

class _CsScreenPluginRowState extends State<_CsScreenPluginRow> {
  bool _busy = false;

  String get _meta {
    final parts = <String>[
      if (widget.plugin.language != null) widget.plugin.language!,
      if (widget.plugin.tvTypes.isNotEmpty) widget.plugin.tvTypes.join(' / '),
    ];
    return parts.isEmpty ? context.l10n.cloudstream : parts.join(' • ');
  }

  Future<void> _install() async {
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await sl<CloudStreamManager>().installPlugin(
        widget.plugin,
        repoUrl: widget.repoUrl,
        confirm: (c) => showDexTrustConfirm(context, c),
      );
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = context.l10n;
      }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.installedName(widget.plugin.name)),
          ),
        );
    } catch (e) {
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(dexTrustFailureMessage(l10n, e, _csPhoneFailureMessage(l10n, e, l10n.installFailed(humanErrorMessage(l10n, e)))))),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _update() async {
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    final update = widget.update;
    if (update == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await sl<CloudStreamManager>().updatePlugin(
        update,
        repoUrl: widget.repoUrl,
        confirm: (c) => showDexTrustConfirm(context, c),
      );
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = context.l10n;
      }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(l10n.updatedName(widget.plugin.name))),
        );
    } catch (e) {
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(dexTrustFailureMessage(l10n, e, _csPhoneFailureMessage(l10n, e, l10n.updateFailed(humanErrorMessage(l10n, e)))))),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uninstall() async {
    setState(() => _busy = true);
    try {
      await _uninstallCsPlugin(context, widget.plugin, widget.repoUrl);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Read live from the manager (not the parent-computed widget.installed) so
    // this row's own setState after _install/_uninstall reflects the new state
    // immediately, even if the parent group hasn't rebuilt.
    final installed = sl<CloudStreamManager>().isPluginInstalled(
      widget.plugin.internalName,
      repoUrl: widget.repoUrl,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: SourceIconTile(
              name: widget.plugin.name,
              icon: widget.plugin.iconUrl,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.plugin.name,
                  style: AppText.headline.copyWith(fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  !installed &&
                          sl<CloudStreamManager>().isPluginInstalled(
                            widget.plugin.internalName,
                            repoUrl: widget.repoUrl,
                            anyProfile: true,
                          )
                      ? '$_meta • $kOnDeviceTag'
                      : _meta,
                  style: AppText.caption,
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
          else if (installed && widget.update != null)
            FilledButton(
              onPressed: _update,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(96, 36),
                shape: const StadiumBorder(),
              ),
              child: Text(
                context.l10n.updateArrowVersion(
                  '${widget.update!.onlineVersion}',
                ),
              ),
            )
          else if (installed)
            OutlinedButton(
              onPressed: _uninstall,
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
              onPressed: _install,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent.withValues(alpha: 0.16),
                foregroundColor: AppColors.accent,
                elevation: 0,
                minimumSize: const Size(96, 36),
                shape: const StadiumBorder(),
              ),
              child: Text(context.l10n.install),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Lifted verbatim from sources_screen.dart — Add-CloudStream-repo dialog.
// ---------------------------------------------------------------------------

/// URL-input dialog for adding a CloudStream repo. Owns its own controller
/// and disposes it in [dispose] — the controller must outlive the dialog's
/// exit animation, so it cannot be created/disposed around an `await
/// showDialog`. Returns the trimmed URL via `Navigator.pop`, or null on
/// cancel.
class _CsScreenAddRepoDialog extends StatefulWidget {
  const _CsScreenAddRepoDialog({this.addedUrls = const []});

  /// Repo URLs visible to the active profile, so a suggested tile
  /// already added (in any equivalent spelling) reads Added. A repo
  /// only another profile has still offers Add and is claimed on tap.
  final List<String> addedUrls;

  @override
  State<_CsScreenAddRepoDialog> createState() => _CsScreenAddRepoDialogState();
}

class _CsScreenAddRepoDialogState extends State<_CsScreenAddRepoDialog> {
  final _urlCtrl = TextEditingController();

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _urlCtrl.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(context.l10n.addCSRepo, style: AppText.headline),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _urlCtrl,
              autofocus: false,
              keyboardType: TextInputType.url,
              cursorColor: AppColors.accent,
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.l10n.repoUrl,
                hintText: context.l10n.repoUrlOrShortcodeHint,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              context.l10n.pasteCloudStreamRepoUrlFull,
              style: AppText.caption,
            ),
            const SizedBox(height: 16),
            // One-tap suggestions (ronde 46), below the manual field so
            // paste-a-URL is never buried under 47 tiles. Opening this
            // dialog fetches nothing; a tap pops the repo URL through
            // the exact same submit path as the manual field. The
            // ronde-48 availability check fetches index files only,
            // and only when its button is tapped.
            SuggestedRepoSection(
              repos: suggestedReposFor(SuggestedRepoFormat.cloudstream),
              addedUrls: widget.addedUrls,
              onAdd: (repo) => Navigator.pop(context, repo.url),
            ),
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
