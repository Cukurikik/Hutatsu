import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/repository/repo_lifecycle.dart';
import '../../core/di/injector.dart';
import '../../core/hayase/hayase_manager.dart';
import '../../core/hayase/hayase_manifest.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/torrent/torrent_privacy.dart';
import '../../core/tv/tv_alert_dialog.dart';
import '../../core/tv/tv_text_field.dart';
import '../../l10n/l10n.dart';
import 'hayase_privacy_dialog.dart';
import 'locked_sources_banner.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';

/// Hayase torrent indexes: add by index URL — or one tap on a
/// suggested index, which runs the exact same add path — then
/// switch individual extensions on. Adding an index enables
/// nothing, downloads no code, and contacts no peer; an
/// extension's JS is fetched only when the user switches it
/// on, and torrent playback additionally needs the per-profile
/// P2P privacy warning accepted. NZB, subtitle and WebSeed
/// entries are filtered out and counted, never offered.
class HayaseSourcesScreen extends StatefulWidget {
  const HayaseSourcesScreen({super.key});

  @override
  State<HayaseSourcesScreen> createState() => _HayaseSourcesScreenState();
}

class _HayaseSourcesScreenState extends State<HayaseSourcesScreen> {
  final _url = TextEditingController();
  final _search = TextEditingController();
  var _busy = false;
  FocusNode? _tvUrlFocus;

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  HayaseManager get _manager => sl<HayaseManager>();

  @override
  void dispose() {
    _tvUrlFocus?.dispose();
    _url.dispose();
    _search.dispose();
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
    if (error is HayaseInstallException) {
      return switch (error.kind) {
        HayaseInstallErrorKind.notIndex => l10n.hayaseInstallNotIndex,
        HayaseInstallErrorKind.invalidIndexUrl => l10n.hayaseInstallInvalidUrl,
        HayaseInstallErrorKind.noSupportedExtensionsFiltered =>
          switch (error.count) {
            final count? => l10n.hayaseInstallNoSupportedFiltered(count),
            null => l10n.hayaseInstallNoSupported,
          },
        HayaseInstallErrorKind.noSupportedExtensions =>
          l10n.hayaseInstallNoSupported,
        HayaseInstallErrorKind.refreshKeptInstalled =>
          l10n.hayaseInstallRefreshKept,
        HayaseInstallErrorKind.repositoryRemoved =>
          l10n.hayaseInstallRepositoryRemoved,
        HayaseInstallErrorKind.extensionNoLongerInRepository =>
          l10n.hayaseInstallExtensionGone,
        HayaseInstallErrorKind.flaggedSourcesToggleOff =>
          l10n.hayaseInstallFlaggedToggleOff,
        HayaseInstallErrorKind.codeTooLarge => l10n.hayaseInstallCodeTooLarge,
        HayaseInstallErrorKind.noHayaseSourceExport =>
          l10n.hayaseInstallNoSourceExport,
        HayaseInstallErrorKind.onlyPublicHttps =>
          l10n.hayaseInstallOnlyPublicHttps,
        HayaseInstallErrorKind.rateLimited => l10n.hayaseInstallRateLimited,
        HayaseInstallErrorKind.timedOut => l10n.hayaseInstallTimedOut,
        HayaseInstallErrorKind.fileTooLarge => l10n.hayaseInstallFileTooLarge,
        HayaseInstallErrorKind.httpStatus => switch (error.status) {
          final status? => l10n.hayaseInstallHttpStatus(status),
          null => l10n.hayaseInstallRequestFailed,
        },
        HayaseInstallErrorKind.requestFailed => l10n.hayaseInstallRequestFailed,
        HayaseInstallErrorKind.tooManyRedirects =>
          l10n.hayaseInstallTooManyRedirects,
      };
    }
    if (error is SourcesLockedException) {
      return l10n.profileUsePrimarySourcesOnSubtitle;
    }
    return l10n.hayaseRequestFailed;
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

  /// One add path for the manual field and a suggested tap alike.
  Future<void> _addUrl(String url, {required bool clearField}) {
    // AY24: duplikat bukan tambahan baru — katakan apa adanya.
    final alreadyInProfile = _manager.isAdded(url);
    return _run(() async {
      await _manager.addRepo(url);
      if (clearField && mounted) _url.clear();
    }, alreadyInProfile
        ? context.l10n.repositoryAlreadyInProfile
        : context.l10n.hayaseRepositoryAdded);
  }

  void _addSuggested(SuggestedRepo repo) {
    _addUrl(repo.url, clearField: false);
  }

  Future<void> _remove(HayaseRepo repo) async {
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
      context.l10n.hayaseRepositoryRemoved,
    );
  }

  /// Enable, showing the P2P privacy warning first when this
  /// profile has not accepted it. Declining still enables the
  /// extension (searching contacts no peer), but torrent
  /// playback/download stays blocked until consent is given
  /// here or in Settings › Torrents.
  Future<void> _toggle(
    HayaseRepo repo,
    HayaseExtensionInfo ext,
    bool enabled,
  ) async {
    if (enabled &&
        sl.isRegistered<TorrentPrivacy>() &&
        !sl<TorrentPrivacy>().consented) {
      await showTorrentPrivacyDialog(context, isTv: _isTv);
      if (!mounted) return;
    }
    await _run(
      () => _manager.setExtensionEnabled(repo.key, ext.id, enabled),
      enabled ? context.l10n.enabled : context.l10n.disabled,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The adult index tile hides while the 18+ toggle is off;
    // its absence is stated, not silent.
    final allSuggested = suggestedReposFor(SuggestedRepoFormat.hayase);
    final suggested = [
      for (final repo in allSuggested)
        if (_manager.nsfwAllowed || repo.nsfw != SuggestedRepoNsfw.mixed) repo,
    ];
    final hiddenSuggested = allSuggested.length - suggested.length;
    final screen = Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.hayaseExtensions, style: AppText.barTitle),
      ),
      body: ListenableBuilder(
        listenable: _manager,
        builder: (context, _) {
          final repos = _manager.repos;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              const LockedSourcesBanner(),
              if (!_manager.torrentSupported) ...[
                _panel(
                  child: Text(l10n.hayaseAndroidOnly, style: AppText.body),
                ),
                const SizedBox(height: 22),
              ],
              _sectionLabel(l10n.hayaseAddIndex),
              _panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isTv)
                      TvTextField(
                        controller: _url,
                        focusNode: _tvUrlFocus ??= FocusNode(
                          debugLabel: 'hayase-repo-url',
                        ),
                        autofocus: true,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _busy ? null : _add(),
                        decoration: InputDecoration(
                          hintText: l10n.hayaseIndexUrl,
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
                          hintText: l10n.hayaseIndexUrl,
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
                        child: Text(_busy ? '…' : l10n.hayaseAddIndex),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SuggestedRepoSection(
                      repos: suggested,
                      isAdded: (repo) => _manager.isAdded(repo.url),
                      onAdd: _addSuggested,
                      isTv: _isTv,
                      enabled: !_busy,
                    ),
                    if (hiddenSuggested > 0)
                      Text(
                        l10n.hayaseHiddenNsfwCount(hiddenSuggested),
                        style: AppText.caption,
                      ),
                    Text(l10n.hayasePrivacyNote, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.hayaseExtensionsEnabled,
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
                                  ? l10n.hayaseExtensionsEnabled
                                  : l10n.disabled,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _sectionLabel(l10n.providers),
              if (repos.isNotEmpty) ...[
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: l10n.search,
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (repos.isEmpty)
                Text(l10n.hayaseNoRepositories, style: AppText.caption),
              for (final repo in repos) _repoCard(context, repo),
            ],
          );
        },
      ),
    );
    if (!_isTv) return screen;
    return Theme(data: _hayaseTvTheme(Theme.of(context)), child: screen);
  }

  Widget _repoCard(BuildContext context, HayaseRepo repo) {
    final l10n = context.l10n;
    final query = _search.text.trim().toLowerCase();
    final visible = <HayaseExtensionInfo>[];
    var hiddenNsfw = 0;
    for (final ext in repo.extensions) {
      if (ext.isNsfw && !_manager.nsfwAllowed) {
        hiddenNsfw++;
        continue;
      }
      if (query.isNotEmpty &&
          !ext.name.toLowerCase().contains(query) &&
          !ext.id.toLowerCase().contains(query)) {
        continue;
      }
      visible.add(ext);
    }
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
                        [
                          l10n.hayaseExtensionsCount(repo.extensions.length),
                          if (repo.filteredTotal > 0)
                            l10n.hayaseFilteredCount(repo.filteredTotal),
                          if (hiddenNsfw > 0)
                            l10n.hayaseHiddenNsfwCount(hiddenNsfw),
                          if (_manager.repoIsStale(repo.key)) 'stale',
                        ].join(' · '),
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
                          l10n.hayaseRepositoryRefreshed,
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
            for (final ext in visible) _extensionRow(context, repo, ext),
          ],
        ),
      ),
    );
  }

  Widget _extensionRow(
    BuildContext context,
    HayaseRepo repo,
    HayaseExtensionInfo ext,
  ) {
    final l10n = context.l10n;
    final notes = <String>[
      ext.media,
      if (ext.languages.isNotEmpty) ext.languages.join(', '),
      ext.accuracy,
      if (ext.isNsfw) '18+',
      if (ext.deprecated) 'deprecated',
      if (ext.credentialOptionCount > 0)
        l10n.hayaseCredentialOptions(ext.credentialOptionCount),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ext.name, style: AppText.body),
                Text(notes.join(' · '), style: AppText.caption),
              ],
            ),
          ),
          Switch(
            value: repo.isUserEnabled(ext),
            activeTrackColor: AppColors.accent,
            activeThumbColor: AppColors.textPrimary,
            inactiveTrackColor: AppColors.surface2,
            inactiveThumbColor: AppColors.textSecondary,
            onChanged: _busy ? null : (enabled) => _toggle(repo, ext, enabled),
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

/// TV focus treatment, mirroring the Seanime screen.
ThemeData _hayaseTvTheme(ThemeData theme) {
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
