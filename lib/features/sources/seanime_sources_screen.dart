import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/repository/repo_lifecycle.dart';
import '../../core/di/injector.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/seanime/seanime_manager.dart';
import '../../core/seanime/seanime_marketplace.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_alert_dialog.dart';
import '../../core/tv/tv_text_field.dart';
import '../../l10n/l10n.dart';
import 'locked_sources_banner.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';

/// Seanime marketplaces: add by marketplace (or single manifest)
/// URL — or one tap on a suggested marketplace, which runs the
/// exact same add path — then switch individual extensions on.
/// Adding a marketplace enables nothing and downloads no code;
/// an extension's manifest+payload are fetched only when the
/// user switches it on. Torrent/plugin/custom-source entries
/// are filtered out and counted, never offered.
class SeanimeSourcesScreen extends StatefulWidget {
  const SeanimeSourcesScreen({super.key});

  @override
  State<SeanimeSourcesScreen> createState() => _SeanimeSourcesScreenState();
}

class _SeanimeSourcesScreenState extends State<SeanimeSourcesScreen> {
  final _url = TextEditingController();
  final _search = TextEditingController();
  var _busy = false;
  SeanimeExtensionType? _typeFilter;
  FocusNode? _tvUrlFocus;

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  SeanimeManager get _manager => sl<SeanimeManager>();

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
    if (error is SeanimeInstallException) {
      return switch (error.kind) {
        SeanimeInstallErrorKind.invalidUrl => l10n.seanimeInstallInvalidUrl,
        SeanimeInstallErrorKind.notMarketplace =>
          l10n.seanimeInstallNotMarketplace,
        SeanimeInstallErrorKind.noSupportedExtensionsFiltered =>
          switch (error.count) {
            final count? => l10n.seanimeInstallNoSupportedFiltered(count),
            null => l10n.seanimeInstallNoSupported,
          },
        SeanimeInstallErrorKind.noSupportedExtensions =>
          l10n.seanimeInstallNoSupported,
        SeanimeInstallErrorKind.notManifest => l10n.seanimeInstallNotManifest,
        SeanimeInstallErrorKind.manifestRefreshKeptInstalled =>
          l10n.seanimeInstallManifestRefreshKept,
        SeanimeInstallErrorKind.marketplaceRefreshKeptInstalled =>
          l10n.seanimeInstallMarketplaceRefreshKept,
        SeanimeInstallErrorKind.repositoryRemoved =>
          l10n.seanimeInstallRepositoryRemoved,
        SeanimeInstallErrorKind.extensionNoLongerInRepository =>
          l10n.seanimeInstallExtensionGone,
        SeanimeInstallErrorKind.unsupportedLanguage =>
          l10n.seanimeInstallUnsupportedLanguage(switch (error.detail) {
            final detail? => detail,
            null => 'unknown',
          }),
        SeanimeInstallErrorKind.flaggedSourcesToggleOff =>
          l10n.seanimeInstallFlaggedToggleOff,
        SeanimeInstallErrorKind.manifestNotJson =>
          l10n.seanimeInstallManifestNotJson,
        SeanimeInstallErrorKind.codeTooLarge => l10n.seanimeInstallCodeTooLarge,
        SeanimeInstallErrorKind.unsupportedType => switch (error.detail) {
          final detail? => l10n.seanimeInstallUnsupportedType(detail),
          null => l10n.seanimeInstallUnsupportedTypeUnknown,
        },
        SeanimeInstallErrorKind.unsupportedTypeUnknown =>
          l10n.seanimeInstallUnsupportedTypeUnknown,
        SeanimeInstallErrorKind.manifestTypeMismatch =>
          l10n.seanimeInstallManifestTypeMismatch,
        SeanimeInstallErrorKind.manifestNoId => l10n.seanimeInstallManifestNoId,
        SeanimeInstallErrorKind.manifestIdMismatch =>
          l10n.seanimeInstallManifestIdMismatch,
        SeanimeInstallErrorKind.manifestNoCode =>
          l10n.seanimeInstallManifestNoCode,
        SeanimeInstallErrorKind.codeUrlNotPublicHttps =>
          l10n.seanimeInstallCodeUrlNotPublicHttps,
        SeanimeInstallErrorKind.onlyPublicHttps =>
          l10n.seanimeInstallOnlyPublicHttps,
        SeanimeInstallErrorKind.rateLimited => l10n.seanimeInstallRateLimited,
        SeanimeInstallErrorKind.timedOut => l10n.seanimeInstallTimedOut,
        SeanimeInstallErrorKind.fileTooLarge => l10n.seanimeInstallFileTooLarge,
        SeanimeInstallErrorKind.httpStatus => switch (error.status) {
          final status? => l10n.seanimeInstallHttpStatus(status),
          null => l10n.seanimeInstallRequestFailed,
        },
        SeanimeInstallErrorKind.requestFailed =>
          l10n.seanimeInstallRequestFailed,
        SeanimeInstallErrorKind.tooManyRedirects =>
          l10n.seanimeInstallTooManyRedirects,
      };
    }
    if (error is SourcesLockedException) {
      return l10n.profileUsePrimarySourcesOnSubtitle;
    }
    return l10n.seanimeRequestFailed;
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
        : context.l10n.seanimeRepositoryAdded);
  }

  void _addSuggested(SuggestedRepo repo) {
    _addUrl(repo.url, clearField: false);
  }

  Future<void> _remove(SeanimeRepo repo) async {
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
      context.l10n.seanimeRepositoryRemoved,
    );
  }

  /// Enable, rendering the userConfig form first when the
  /// extension declares it requires configuration.
  Future<void> _toggle(
    SeanimeRepo repo,
    SeanimeExtensionInfo ext,
    bool enabled,
  ) async {
    if (!enabled) {
      await _run(
        () => _manager.setExtensionEnabled(repo.key, ext.id, false),
        context.l10n.disabled,
      );
      return;
    }
    var configError = false;
    await _run(() async {
      try {
        await _manager.setExtensionEnabled(repo.key, ext.id, true);
      } on SeanimeConfigRequiredException {
        configError = true;
      }
    }, context.l10n.enabled);
    if (!configError || !mounted) return;
    final saved = await _configure(repo, ext);
    if (saved && mounted) {
      await _run(
        () => _manager.setExtensionEnabled(repo.key, ext.id, true),
        context.l10n.enabled,
      );
    }
  }

  /// Renders the extension's userConfig form (text/switch/
  /// select). Values are saved per profile and never logged or
  /// backed up — they can be cookies or tokens.
  Future<bool> _configure(SeanimeRepo repo, SeanimeExtensionInfo ext) async {
    final config = _manager.userConfigFor(repo.key, ext.id);
    if (config == null) return false;
    final values = <String, String>{
      ...config.defaults,
      ..._manager.configValuesFor(repo.key, ext.id),
    };
    final controllers = <String, TextEditingController>{};
    final result = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, setDialogState) => AlertDialog(
          title: Text(context.l10n.seanimeConfigure),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(ext.name, style: AppText.caption),
                const SizedBox(height: 12),
                for (final field in config.fields) ...[
                  if (field.type == 'switch')
                    SwitchListTile(
                      title: Text(field.label),
                      value: values[field.name] == 'true',
                      onChanged: (v) => setDialogState(
                        () => values[field.name] = v ? 'true' : 'false',
                      ),
                    )
                  else if (field.type == 'select' && field.options.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue:
                          field.options.any(
                            (o) => o.value == values[field.name],
                          )
                          ? values[field.name]
                          : field.options.first.value,
                      decoration: InputDecoration(labelText: field.label),
                      items: [
                        for (final option in field.options)
                          DropdownMenuItem(
                            value: option.value,
                            child: Text(option.label),
                          ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => values[field.name] = v ?? ''),
                    )
                  else
                    TextField(
                      controller: controllers.putIfAbsent(
                        field.name,
                        () => TextEditingController(
                          text: values[field.name] ?? '',
                        ),
                      ),
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(labelText: field.label),
                      onChanged: (v) => values[field.name] = v,
                    ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    if (result != true) return false;
    await _manager.setUserConfig(repo.key, ext.id, values);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final screen = Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.seanimeExtensions, style: AppText.barTitle),
      ),
      body: ListenableBuilder(
        listenable: _manager,
        builder: (context, _) {
          final repos = _manager.repos;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              const LockedSourcesBanner(),
              _sectionLabel(l10n.seanimeAddMarketplace),
              _panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isTv)
                      TvTextField(
                        controller: _url,
                        focusNode: _tvUrlFocus ??= FocusNode(
                          debugLabel: 'seanime-repo-url',
                        ),
                        autofocus: true,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _busy ? null : _add(),
                        decoration: InputDecoration(
                          hintText: l10n.seanimeMarketplaceUrl,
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
                          hintText: l10n.seanimeMarketplaceUrl,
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
                        child: Text(_busy ? '…' : l10n.seanimeAddMarketplace),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SuggestedRepoSection(
                      repos: suggestedReposFor(SuggestedRepoFormat.seanime),
                      isAdded: (repo) => _manager.isAdded(repo.url),
                      onAdd: _addSuggested,
                      isTv: _isTv,
                      enabled: !_busy,
                    ),
                    Text(l10n.seanimePrivacyNote, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.seanimeExtensionsEnabled,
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
                                  ? l10n.seanimeExtensionsEnabled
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
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(l10n.all),
                      selected: _typeFilter == null,
                      onSelected: (_) => setState(() => _typeFilter = null),
                    ),
                    ChoiceChip(
                      label: Text(l10n.seanimeOnlineStream),
                      selected:
                          _typeFilter == SeanimeExtensionType.onlineStream,
                      onSelected: (_) => setState(
                        () => _typeFilter = SeanimeExtensionType.onlineStream,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(l10n.suggestedKindManga),
                      selected: _typeFilter == SeanimeExtensionType.manga,
                      onSelected: (_) => setState(
                        () => _typeFilter = SeanimeExtensionType.manga,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              if (repos.isEmpty)
                Text(l10n.seanimeNoRepositories, style: AppText.caption),
              for (final repo in repos) _repoCard(context, repo),
            ],
          );
        },
      ),
    );
    if (!_isTv) return screen;
    return Theme(data: _seanimeTvTheme(Theme.of(context)), child: screen);
  }

  Widget _repoCard(BuildContext context, SeanimeRepo repo) {
    final l10n = context.l10n;
    final query = _search.text.trim().toLowerCase();
    final visible = <SeanimeExtensionInfo>[];
    var hiddenNsfw = 0;
    for (final ext in repo.extensions) {
      if (ext.isNsfw && !_manager.nsfwAllowed) {
        hiddenNsfw++;
        continue;
      }
      if (_typeFilter != null && ext.type != _typeFilter) continue;
      if (query.isNotEmpty &&
          !ext.name.toLowerCase().contains(query) &&
          !ext.id.toLowerCase().contains(query) &&
          !ext.lang.toLowerCase().contains(query)) {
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
                          l10n.seanimeExtensionsCount(repo.extensions.length),
                          if (repo.filteredTotal > 0)
                            l10n.seanimeFilteredCount(repo.filteredTotal),
                          if (hiddenNsfw > 0)
                            l10n.seanimeHiddenNsfwCount(hiddenNsfw),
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
                          l10n.seanimeRepositoryRefreshed,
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
    SeanimeRepo repo,
    SeanimeExtensionInfo ext,
  ) {
    final l10n = context.l10n;
    final config = _manager.userConfigFor(repo.key, ext.id);
    final notes = <String>[
      ext.type == SeanimeExtensionType.manga
          ? l10n.suggestedKindManga
          : l10n.seanimeOnlineStream,
      if (ext.lang.isNotEmpty) ext.lang,
      if (ext.language == 'typescript') 'TypeScript',
      if (ext.language == 'javascript') 'JavaScript',
      if (!ext.languageSupported) l10n.seanimeUnsupportedLanguage,
      if (ext.isNsfw) '18+',
      if (ext.broken) 'broken',
      if (ext.deprecated) 'deprecated',
      if (config != null && config.requiresConfig) l10n.seanimeNeedsConfig,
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
          if (config != null)
            IconButton(
              tooltip: l10n.seanimeConfigure,
              icon: const Icon(Icons.settings_outlined),
              onPressed: _busy ? null : () => _configure(repo, ext),
            ),
          Switch(
            value: repo.isUserEnabled(ext),
            activeTrackColor: AppColors.accent,
            activeThumbColor: AppColors.textPrimary,
            inactiveTrackColor: AppColors.surface2,
            inactiveThumbColor: AppColors.textSecondary,
            onChanged: _busy || !ext.languageSupported
                ? null
                : (enabled) => _toggle(repo, ext, enabled),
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

/// TV focus treatment, mirroring the Nuvio screen.
ThemeData _seanimeTvTheme(ThemeData theme) {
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
