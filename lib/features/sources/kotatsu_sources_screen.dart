import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../../core/di/injector.dart';
import '../../core/dexgate/dex_trust.dart';
import '../../core/kotatsu/kotatsu_extension_service.dart';
import '../../core/kotatsu/kotatsu_manager.dart';
import '../../core/kotatsu/kotatsu_provider.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/global_messenger.dart';
import '../../core/ui/states.dart';
import '../../l10n/l10n.dart';
import 'dex_trust_dialog.dart';
import 'kotatsu_repo_tab.dart'
    show kKotatsuReposBoxName, KotatsuAddRepoDialog, KotatsuRepoTab;
import 'locked_sources_banner.dart';
import 'sources_search_field.dart';
import 'sources_ui.dart';
import 'suggested_repos.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Kotatsu plugin ecosystem screen (ronde 57): Installed /
/// Repositories / Updates. One plugin JAR carries hundreds
/// of sources, so enable is per source and opt-in: installing
/// a plugin enables nothing, and only enabled sources reach
/// catalogue/search. NSFW sources stay hidden behind the
/// general 18+ toggle, default off.
class KotatsuSourcesScreen extends StatefulWidget {
  const KotatsuSourcesScreen({super.key});

  @override
  State<KotatsuSourcesScreen> createState() => _KotatsuSourcesScreenState();
}

class _KotatsuSourcesScreenState extends State<KotatsuSourcesScreen> {
  List<RepoUrl> _repoUrls = [];
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadRepos();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<String> _visibleRepos(Box<String> box) =>
      sl.isRegistered<ProfileSources>()
      ? sl<ProfileSources>().ownedOf(ProfileSources.nsKotatsuRepo, box.values)
      : box.values.toList();

  Future<void> _loadRepos() async {
    if (!Hive.isBoxOpen(kKotatsuReposBoxName)) {
      await openBoxSafely<String>(kKotatsuReposBoxName);
    }
    final box = Hive.box<String>(kKotatsuReposBoxName);
    if (mounted) {
      setState(() => _repoUrls = _visibleRepos(box).map(RepoUrl.new).toList());
    }
  }

  Future<void> _addRepo(WebUrl url) async {
    if (!Hive.isBoxOpen(kKotatsuReposBoxName)) {
      await openBoxSafely<String>(kKotatsuReposBoxName);
    }
    final box = Hive.box<String>(kKotatsuReposBoxName);
    final owners = sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null;
    if (owners != null && owners.isLocked) {
      showGlobalSnack("This profile uses the main profile's sources.");
      return;
    }
    await claimOrAddEquivalentRepoUrl(
      format: SuggestedRepoFormat.kotatsu,
      url: url,
      box: box,
      owners: owners,
      namespace: ProfileSources.nsKotatsuRepo,
    );
    if (mounted) {
      setState(() => _repoUrls = _visibleRepos(box).map(RepoUrl.new).toList());
    }
  }

  Future<void> _removeRepo(WebUrl url) async {
    if (!Hive.isBoxOpen(kKotatsuReposBoxName)) return;
    final box = Hive.box<String>(kKotatsuReposBoxName);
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
    final last =
        owners == null ||
        await owners.removeOwner(ProfileSources.nsKotatsuRepo, url);
    if (key != null && last) await box.delete(key);
    if (mounted) {
      setState(() => _repoUrls = _visibleRepos(box).map(RepoUrl.new).toList());
    }
  }

  Future<void> _showAddRepoDialog() async {
    final alreadyAdded = <String>{};
    if (Hive.isBoxOpen(kKotatsuReposBoxName)) {
      alreadyAdded.addAll(_visibleRepos(Hive.box<String>(kKotatsuReposBoxName)));
    }
    final url = await showDialog<String>(
      context: context,
      builder: (_) => KotatsuAddRepoDialog(
        alreadyAddedUrls: alreadyAdded.map(WebUrl.new).toSet(),
      ),
    );
    if (url == null || url.isEmpty) return;
    await _addRepo(WebUrl(url));
  }

  @override
  Widget build(BuildContext context) {
    final manager = sl.isRegistered<KotatsuManager>()
        ? sl<KotatsuManager>()
        : null;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          title: Text(context.l10n.kotatsu, style: AppText.barTitle),
          bottom: sourcesTabBar([
            context.l10n.installed,
            context.l10n.repositories,
            'Updates',
          ]),
        ),
        floatingActionButton: sourcesFab(
          onPressed: _showAddRepoDialog,
          label: context.l10n.addKotatsuRepo,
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
              ecosystem: DexEcosystem.kotatsu,
              onAccept: (entry) async {
                await KotatsuExtensionService().acceptQuarantined(entry);
              },
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _InstalledTab(manager: manager, query: _query),
                  KotatsuRepoTab(
                    repoUrls: _repoUrls,
                    onRemoveRepo: _removeRepo,
                    query: _query,
                  ),
                  _UpdatesTab(manager: manager),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstalledTab extends StatelessWidget {
  const _InstalledTab({required this.manager, required this.query});

  final KotatsuManager? manager;
  final String query;

  @override
  Widget build(BuildContext context) {
    final mgr = manager;
    if (mgr == null) {
      return EmptyState(
        icon: Icons.extension_outlined,
        message: context.l10n.kotatsuNoInstalled,
      );
    }
    return ListenableBuilder(
      listenable: mgr,
      builder: (context, _) {
        final showNsfw = sl.isRegistered<PlaybackPrefs>()
            ? sl<PlaybackPrefs>().nsfwSources
            : false;
        final q = query.trim().toLowerCase();
        final visible = mgr.allInstalled
            .where((p) => mgr.owns(p.artifactKey))
            .where((p) => showNsfw || !p.info.nsfw)
            .where(
              (p) =>
                  q.isEmpty ||
                  p.displayName.toLowerCase().contains(q) ||
                  p.info.lang.toLowerCase() == q,
            )
            .toList();
        if (visible.isEmpty) {
          return EmptyState(
            icon: Icons.extension_outlined,
            message: context.l10n.kotatsuNoInstalled,
          );
        }
        final byArtifact = <String, List<KotatsuProvider>>{};
        for (final p in visible) {
          byArtifact.putIfAbsent(p.artifactKey, () => []).add(p);
        }
        final artifacts = byArtifact.keys.toList()..sort();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            for (final artifact in artifacts)
              _ArtifactGroup(
                manager: mgr,
                artifactKey: artifact,
                providers: byArtifact[artifact]!,
              ),
          ],
        );
      },
    );
  }
}

class _ArtifactGroup extends StatelessWidget {
  const _ArtifactGroup({
    required this.manager,
    required this.artifactKey,
    required this.providers,
  });

  final KotatsuManager manager;
  final String artifactKey;
  final List<KotatsuProvider> providers;

  Future<void> _uninstall(BuildContext context) async {
    final released = await manager.releaseExtension(artifactKey);
    if (!released) return;
    await KotatsuExtensionService.uninstall(artifactKey);
    manager.removeWhere((p) => p.artifactKey == artifactKey);
  }

  @override
  Widget build(BuildContext context) {
    // Primary stays case-sensitive as before (changing that is a
    // separate visible change); ties break by package, then language.
    final sorted = stableSorted(
      providers,
      ((KotatsuProvider a, KotatsuProvider b) =>
              a.displayName.compareTo(b.displayName))
          .thenBy((p) => p.info.pkg)
          .thenBy((p) => p.info.lang),
    );
    final pkg = sorted.first.info.pkg;
    return Card(
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    pkg,
                    style: AppText.body.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.remove,
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => _uninstall(context),
                ),
              ],
            ),
            for (final p in sorted)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.displayName, style: AppText.body),
                subtitle: Text(
                  [
                    if (p.info.lang.isNotEmpty) p.info.lang,
                    if (p.info.nsfw) '18+',
                  ].join(' · '),
                  style: AppText.caption,
                ),
                value: manager.isEnabled(p),
                // A locked profile reads the main profile's list:
                // it must not flip the main profile's enabled set
                // or make a source active (manager also guards).
                onChanged: (manager.profiles?.isLocked ?? false)
                    ? null
                    : (v) async {
                        final lockedMessage =
                            context.l10n.profileUsePrimarySourcesOnSubtitle;
                        try {
                          await manager.setEnabled(p, v);
                        } on SourcesLockedException {
                          showGlobalSnack(lockedMessage);
                          return;
                        }
                        if (v && context.mounted) {
                          context.read<ActiveSourceCubit>().setSource(
                            EntityId(p.sourceId),
                          );
                        }
                      },
              ),
          ],
        ),
      ),
    );
  }
}

class _UpdatesTab extends StatelessWidget {
  const _UpdatesTab({required this.manager});

  final KotatsuManager? manager;

  @override
  Widget build(BuildContext context) {
    final mgr = manager;
    if (mgr == null) return const SourceUpdatesTab(items: []);
    return ListenableBuilder(
      listenable: mgr,
      builder: (context, _) {
        final items = <SourceUpdateItem>[];
        for (final artifact in mgr.installedCodes.keys) {
          final update = mgr.updateFor(artifact);
          if (update == null) continue;
          items.add(
            SourceUpdateItem(
              id: EntityId(artifact),
              name: update.name,
              detail: 'v${update.installedCode} → v${update.availableVersion}',
              apply: () async {
                final providers = await KotatsuExtensionService()
                    .installFromRepo(
                      update.entry,
                      manager: mgr,
                      claim: false,
                      confirm: (challenge) => context.mounted
                          ? showDexTrustConfirm(context, challenge)
                          : Future.value(false),
                    );
                if (providers.isEmpty) {
                  throw StateError('update failed');
                }
                mgr.clearUpdatesForArtifact(artifact);
              },
            ),
          );
        }
        return SourceUpdatesTab(items: items);
      },
    );
  }
}
