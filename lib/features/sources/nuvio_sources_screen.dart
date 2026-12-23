import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/repository/repo_lifecycle.dart';
import '../../core/di/injector.dart';
import '../../core/nuvio/nuvio_manager.dart';
import '../../core/nuvio/nuvio_manifest.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_alert_dialog.dart';
import '../../core/tv/tv_text_field.dart';
import '../../l10n/l10n.dart';
import 'locked_sources_banner.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';

/// Nuvio plugin repositories: add by manifest URL (or one tap on a
/// suggested repository, which runs the exact same add path),
/// then switch individual scrapers on. Adding a repository
/// enables nothing — a scraper's code is downloaded only when
/// the user switches it on, and it runs only for TMDB titles.
class NuvioSourcesScreen extends StatefulWidget {
  const NuvioSourcesScreen({super.key});

  @override
  State<NuvioSourcesScreen> createState() => _NuvioSourcesScreenState();
}

class _NuvioSourcesScreenState extends State<NuvioSourcesScreen> {
  final _url = TextEditingController();
  var _busy = false;
  FocusNode? _tvUrlFocus;

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  NuvioManager get _manager => sl<NuvioManager>();

  @override
  void dispose() {
    _tvUrlFocus?.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    final focus = _isTv ? FocusManager.instance.primaryFocus : null;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_message(error))));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (focus != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !(focus.context?.mounted ?? false)) return;
            if (focus.canRequestFocus) {
              focus.requestFocus();
              Scrollable.ensureVisible(focus.context!, alignment: .5);
            }
          });
        }
      }
    }
  }

  String _message(Object error) {
    final l10n = context.l10n;
    if (error is NuvioInstallException) {
      return switch (error.kind) {
        NuvioInstallErrorKind.invalidManifestUrl => l10n.nuvioInstallInvalidUrl,
        NuvioInstallErrorKind.noUsableScrapers =>
          l10n.nuvioInstallNoUsableScrapers,
        NuvioInstallErrorKind.scraperDisabled =>
          l10n.nuvioInstallScraperDisabled,
        NuvioInstallErrorKind.notManifest => l10n.nuvioInstallNotManifest,
        NuvioInstallErrorKind.notRepositoryManifest =>
          l10n.nuvioInstallNotRepositoryManifest,
        NuvioInstallErrorKind.stremioManifest =>
          l10n.nuvioInstallStremioManifest,
        NuvioInstallErrorKind.onlyPublicHttps =>
          l10n.nuvioInstallOnlyPublicHttps,
        NuvioInstallErrorKind.rateLimited => l10n.nuvioInstallRateLimited,
        NuvioInstallErrorKind.timedOut => l10n.nuvioInstallTimedOut,
        NuvioInstallErrorKind.fileTooLarge => l10n.nuvioInstallFileTooLarge,
        NuvioInstallErrorKind.httpStatus => switch (error.status) {
          final status? => l10n.nuvioInstallHttpStatus(status),
          null => l10n.nuvioInstallRequestFailed,
        },
        NuvioInstallErrorKind.requestFailed => l10n.nuvioInstallRequestFailed,
        NuvioInstallErrorKind.tooManyRedirects =>
          l10n.nuvioInstallTooManyRedirects,
      };
    }
    if (error is SourcesLockedException) {
      return l10n.profileUsePrimarySourcesOnSubtitle;
    }
    return l10n.nuvioRequestFailed;
  }

  Future<void> _add() async {
    if (_url.text.trim().isEmpty) return;
    await _addUrl(_url.text, clearField: true);
    if (_isTv && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tvUrlFocus?.requestFocus();
      });
    }
  }

  /// One add path for the manual field and a suggested-repository
  /// tap alike: same busy guard, snackbar, TV focus restore, and
  /// the manager's de-duplication / other-profile claim. A
  /// suggestion tap never touches the manual field.
  Future<void> _addUrl(String url, {required bool clearField}) {
    // AY24: duplikat bukan tambahan baru — katakan apa adanya.
    final alreadyInProfile = _manager.isAdded(url);
    return _run(() async {
      await _manager.addRepo(url);
      if (clearField && mounted) _url.clear();
    }, alreadyInProfile
        ? context.l10n.repositoryAlreadyInProfile
        : context.l10n.nuvioRepositoryAdded);
  }

  void _addSuggested(SuggestedRepo repo) {
    _addUrl(repo.url, clearField: false);
  }

  Future<void> _remove(NuvioRepo repo) async {
    final l10n = context.l10n;
    // AY24: dialog menyebut dampak kepemilikan bersama.
    final impactText = switch (_manager.removeRepoImpact(repo.key)) {
      RepoRemoveImpact.otherProfilesKeepOnDevice =>
        l10n.removeRepositoryOtherProfilesKeep,
      _ => l10n.removeRepositoryLastOwner,
    };
    final removeBody = '${repo.name}\n\n$impactText';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => _isTv
          ? TvAlertDialog(
              title: l10n.removeRepository2,
              body: Text(removeBody),
              actions: [
                TvAlertAction(
                  label: l10n.cancel,
                  autofocus: true,
                  onTap: () => Navigator.of(dialog).pop(false),
                ),
                TvAlertAction(
                  label: l10n.remove,
                  primary: true,
                  onTap: () => Navigator.of(dialog).pop(true),
                ),
              ],
            )
          : AlertDialog(
              title: Text(l10n.removeRepository2),
              content: Text(removeBody),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: Text(l10n.remove),
                ),
              ],
            ),
    );
    if (ok != true || !mounted) return;
    await _run(
      () => _manager.removeRepo(repo.key),
      context.l10n.nuvioRepositoryRemoved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final screen = Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.nuvioPlugins, style: AppText.barTitle),
      ),
      body: ListenableBuilder(
        listenable: _manager,
        builder: (context, _) {
          final repos = _manager.repos;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              const LockedSourcesBanner(),
              _sectionLabel(l10n.nuvioAddRepository),
              _panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isTv)
                      TvTextField(
                        controller: _url,
                        focusNode: _tvUrlFocus ??= FocusNode(
                          debugLabel: 'nuvio-repo-url',
                        ),
                        autofocus: true,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _busy ? null : _add(),
                        decoration: InputDecoration(
                          hintText: l10n.nuvioRepositoryUrl,
                        ),
                      )
                    else
                      TextField(
                        controller: _url,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _busy ? null : _add(),
                        decoration: InputDecoration(
                          hintText: l10n.nuvioRepositoryUrl,
                          filled: true,
                          fillColor: AppColors.bg.withValues(alpha: .3),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.all(18),
                        ),
                      ),
                    const SizedBox(height: 16),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _url,
                      builder: (context, value, _) => FilledButton(
                        onPressed: _busy || value.text.trim().isEmpty
                            ? null
                            : _add,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: Text(_busy ? '…' : l10n.nuvioAddRepository),
                      ),
                    ),
                    // Suggestions below the manual field, so pasting
                    // a URL is never buried under tiles. Rendering
                    // fetches and adds nothing; a tap runs the
                    // manual add path above.
                    const SizedBox(height: 20),
                    SuggestedRepoSection(
                      repos: suggestedReposFor(SuggestedRepoFormat.nuvio),
                      isAdded: (repo) => _manager.isAdded(repo.url),
                      onAdd: _addSuggested,
                      isTv: _isTv,
                      enabled: !_busy,
                    ),
                    Text(l10n.nuvioPrivacyNote, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.nuvioScrapersEnabled,
                        style: AppText.headline,
                      ),
                    ),
                    Switch(
                      value: _manager.masterEnabled,
                      activeTrackColor: AppColors.accent,
                      activeThumbColor: AppColors.textPrimary,
                      inactiveTrackColor: AppColors.surface2,
                      inactiveThumbColor: AppColors.textSecondary,
                      onChanged: _busy
                          ? null
                          : (enabled) => _run(
                              () => _manager.setMasterEnabled(enabled),
                              enabled
                                  ? l10n.nuvioScrapersEnabled
                                  : l10n.disabled,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _sectionLabel(l10n.providers),
              if (repos.isEmpty)
                Text(l10n.nuvioNoRepositories, style: AppText.caption),
              for (final repo in repos) _repoCard(context, repo),
            ],
          );
        },
      ),
    );
    if (!_isTv) return screen;
    return Theme(data: _nuvioTvTheme(Theme.of(context)), child: screen);
  }

  Widget _repoCard(BuildContext context, NuvioRepo repo) {
    final l10n = context.l10n;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(repo.name, style: AppText.title),
                      const SizedBox(height: 6),
                      Text(
                        '${repo.version} · '
                        '${l10n.nuvioScrapersCount(repo.scrapers.length)}',
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => _manager.refreshRepo(repo.key),
                          l10n.nuvioRepositoryRefreshed,
                        ),
                ),
                IconButton(
                  tooltip: l10n.remove,
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: _busy ? null : () => _remove(repo),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final scraper in repo.scrapers)
              _scraperRow(context, repo, scraper),
          ],
        ),
      ),
    );
  }

  Widget _scraperRow(
    BuildContext context,
    NuvioRepo repo,
    NuvioScraperInfo scraper,
  ) {
    final l10n = context.l10n;
    final allowed = _manager.scraperAllowed(scraper);
    final notes = <String>[
      if (scraper.supportedTypes.isNotEmpty) scraper.supportedTypes.join(' · '),
      if (scraper.contentLanguages.isNotEmpty)
        scraper.contentLanguages.join(', '),
      if (!allowed) l10n.nuvioDisabledByRepository,
      if (scraper.limited) l10n.nuvioLimited,
      if (scraper.hasSettings) l10n.nuvioOwnSettingsUnsupported,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(scraper.name, style: AppText.body),
                if (notes.isNotEmpty)
                  Text(notes.join(' · '), style: AppText.caption),
              ],
            ),
          ),
          Switch(
            value: allowed && repo.isUserEnabled(scraper),
            activeTrackColor: AppColors.accent,
            activeThumbColor: AppColors.textPrimary,
            inactiveTrackColor: AppColors.surface2,
            inactiveThumbColor: AppColors.textSecondary,
            onChanged: _busy || !allowed
                ? null
                : (enabled) => _run(
                    () => _manager.setScraperEnabled(
                      repo.key,
                      scraper.id,
                      enabled,
                    ),
                    enabled ? l10n.enabled : l10n.disabled,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: AppText.headline),
  );

  Widget _panel({required Widget child}) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(28),
    ),
    child: child,
  );
}

/// TV focus treatment, mirroring the Stremio screen: focused
/// buttons invert, focused switches get a white outline.
ThemeData _nuvioTvTheme(ThemeData theme) {
  ButtonStyle focusedButtons(ButtonStyle? style) {
    final original = style ?? const ButtonStyle();
    return original.copyWith(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) &&
                !states.contains(WidgetState.disabled)
            ? Colors.white
            : original.backgroundColor?.resolve(states),
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) &&
                !states.contains(WidgetState.disabled)
            ? Colors.black
            : original.foregroundColor?.resolve(states),
      ),
      side: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) &&
                !states.contains(WidgetState.disabled)
            ? const BorderSide(color: Colors.white, width: 2)
            : original.side?.resolve(states),
      ),
    );
  }

  return theme.copyWith(
    focusColor: Colors.white.withValues(alpha: .2),
    iconButtonTheme: IconButtonThemeData(
      style: focusedButtons(theme.iconButtonTheme.style),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: focusedButtons(theme.filledButtonTheme.style),
    ),
    switchTheme: theme.switchTheme.copyWith(
      trackOutlineWidth: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? 2
            : theme.switchTheme.trackOutlineWidth?.resolve(states),
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? Colors.white
            : theme.switchTheme.trackOutlineColor?.resolve(states),
      ),
      overlayColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? Colors.white.withValues(alpha: .2)
            : theme.switchTheme.overlayColor?.resolve(states),
      ),
    ),
  );
}
