import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/error/human_error.dart';
import '../../core/kotatsu/kotatsu_extension_service.dart';
import '../../core/kotatsu/kotatsu_manager.dart';
import '../../core/kotatsu/kotatsu_repo.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/global_messenger.dart';
import '../../core/ui/states.dart';
import '../../l10n/l10n.dart';
import 'dex_trust_dialog.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Hive box name for persisted Kotatsu repo URLs (ronde 57).
const String kKotatsuReposBoxName = 'kotatsu_repos';

/// Dialog for adding a Kotatsu plugin repository: the one
/// proven suggestion plus a manual base URL. Adding a repo
/// installs and enables nothing.
class KotatsuAddRepoDialog extends StatefulWidget {
  const KotatsuAddRepoDialog({super.key, this.alreadyAddedUrls = const {}});

  final Set<WebUrl> alreadyAddedUrls;

  @override
  State<KotatsuAddRepoDialog> createState() => _KotatsuAddRepoDialogState();
}

class _KotatsuAddRepoDialogState extends State<KotatsuAddRepoDialog> {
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
      title: Text(context.l10n.addKotatsuRepo, style: AppText.headline),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SuggestedRepoSection(
              repos: suggestedReposFor(SuggestedRepoFormat.kotatsu),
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
            Text(context.l10n.pasteRepoBaseUrlKotatsu, style: AppText.caption),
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

/// Repositories tab: one section per tracked repo, each
/// listing its plugin artifacts with Install / Update. A
/// plugin carries hundreds of sources; installing enables
/// none of them (per-source opt-in lives in Installed).
class KotatsuRepoTab extends StatelessWidget {
  const KotatsuRepoTab({
    super.key,
    required this.repoUrls,
    required this.onRemoveRepo,
    this.query = '',
  });

  final List<RepoUrl> repoUrls;
  final void Function(WebUrl url) onRemoveRepo;
  final String query;

  @override
  Widget build(BuildContext context) {
    if (repoUrls.isEmpty) {
      return EmptyState(
        icon: Icons.extension_outlined,
        message: context.l10n.kotatsuNoRepos,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      itemCount: repoUrls.length,
      itemBuilder: (_, i) => _KotatsuRepoSection(
        key: ValueKey(repoUrls[i]),
        repoUrl: repoUrls[i],
        onRemove: () => onRemoveRepo(WebUrl(repoUrls[i])),
        query: query,
      ),
    );
  }
}

class _KotatsuRepoSection extends StatefulWidget {
  const _KotatsuRepoSection({
    super.key,
    required this.repoUrl,
    required this.onRemove,
    required this.query,
  });

  final RepoUrl repoUrl;
  final VoidCallback onRemove;
  final String query;

  @override
  State<_KotatsuRepoSection> createState() => _KotatsuRepoSectionState();
}

class _KotatsuRepoSectionState extends State<_KotatsuRepoSection> {
  List<KotatsuRepoEntry>? _entries;
  Object? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = await KotatsuRepo.fetchIndex(widget.repoUrl);
      if (mounted) {
        setState(() {
          _entries = entries;
          _error = null;
        });
      }
      if (sl.isRegistered<KotatsuManager>()) {
        await sl<KotatsuManager>().checkRepoUpdates(WebUrl(widget.repoUrl));
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _install(KotatsuRepoEntry entry) async {
    if (_busy.contains(entry.artifactKey)) return;
    setState(() => _busy.add(entry.artifactKey));
    try {
      final providers = await KotatsuExtensionService().installFromRepo(
        entry,
        manager: sl.isRegistered<KotatsuManager>()
            ? sl<KotatsuManager>()
            : null,
        confirm: (challenge) => mounted
            ? showDexTrustConfirm(context, challenge)
            : Future.value(false),
      );
      if (!mounted) return;
      if (providers.isEmpty) {
        showGlobalSnack(context.l10n.kotatsuInstallFailed);
      } else {
        showGlobalSnack(
          context.l10n.kotatsuInstalledSources(providers.length),
        );
      }
    } catch (e) {
      if (mounted) {
        showGlobalSnack(
          dexTrustFailureMessage(
            context.l10n,
            e,
            context.l10n.kotatsuInstallFailed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(entry.artifactKey));
    }
  }

  @override
  Widget build(BuildContext context) {
    final showNsfw = sl.isRegistered<PlaybackPrefs>()
        ? sl<PlaybackPrefs>().nsfwSources
        : false;
    final q = widget.query.trim().toLowerCase();
    final entries = (_entries ?? const <KotatsuRepoEntry>[])
        .where((e) => showNsfw || e.sources.any((s) => !s.novel && !s.nsfw))
        .where(
          (e) =>
              q.isEmpty ||
              e.name.toLowerCase().contains(q) ||
              e.pkg.toLowerCase().contains(q),
        )
        .toList();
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
                    widget.repoUrl,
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
                  onPressed: widget.onRemove,
                ),
              ],
            ),
            if (_error is KotatsuUnsupportedIndex)
              Text(
                context.l10n.kotatsuUnsupportedRepo,
                style: AppText.caption,
              )
            else if (_error != null)
              Text(
                '${context.l10n.kotatsuRepoLoadFailed} '
                '${humanErrorMessage(context.l10n, _error)}',
                style: AppText.caption,
              )
            else if (_entries == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final entry in entries) _entryRow(context, entry),
          ],
        ),
      ),
    );
  }

  Widget _entryRow(BuildContext context, KotatsuRepoEntry entry) {
    final installed = KotatsuExtensionService.installedArtifactKeys()
        .contains(entry.artifactKey);
    final manager = sl.isRegistered<KotatsuManager>()
        ? sl<KotatsuManager>()
        : null;
    final update = manager?.updateFor(entry.artifactKey);
    final busy = _busy.contains(entry.artifactKey);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(entry.name, style: AppText.body),
      subtitle: Text(
        context.l10n.kotatsuEntrySummary(
          entry.version,
          entry.mangaSourceCount,
          entry.novelSourceCount,
        ),
        style: AppText.caption,
      ),
      trailing: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : FilledButton.tonal(
              onPressed: installed && update == null
                  ? null
                  : () => _install(entry),
              child: Text(
                update != null
                    ? context.l10n.update
                    : installed
                    ? context.l10n.installed
                    : context.l10n.install,
              ),
            ),
    );
  }
}
