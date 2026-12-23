import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/repository/repo_lifecycle.dart';
import '../../core/di/injector.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/shosetsu/shosetsu_index.dart';
import '../../core/shosetsu/shosetsu_manager.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_alert_dialog.dart';
import '../../core/tv/tv_text_field.dart';
import '../../l10n/l10n.dart';
import 'locked_sources_banner.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';

/// Shosetsu repositories: add by repository base URL — or one
/// tap on a suggested repository, which runs the exact same
/// add path — then switch individual Lua extensions on.
/// Adding a repository enables nothing and downloads no Lua;
/// an extension (and its declared theme libraries) is fetched
/// only when the user switches it on. The index carries no
/// 18+ marking, so adult-signalled names are gated by the
/// general 18+ toggle and the rest is honestly unmarked.
class ShosetsuSourcesScreen extends StatefulWidget {
  const ShosetsuSourcesScreen({super.key});

  @override
  State<ShosetsuSourcesScreen> createState() => _ShosetsuSourcesScreenState();
}

class _ShosetsuSourcesScreenState extends State<ShosetsuSourcesScreen> {
  final _url = TextEditingController();
  final _search = TextEditingController();
  var _busy = false;
  FocusNode? _tvUrlFocus;

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  ShosetsuManager get _manager => sl<ShosetsuManager>();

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
    if (error is ShosetsuInstallException) {
      return switch (error.kind) {
        ShosetsuInstallErrorKind.invalidUrl => l10n.shosetsuInstallInvalidUrl,
        ShosetsuInstallErrorKind.noUsableExtensions =>
          l10n.shosetsuInstallNoUsable,
        ShosetsuInstallErrorKind.refreshKeptInstalled =>
          l10n.shosetsuInstallRefreshKept,
        ShosetsuInstallErrorKind.repositoryRemoved =>
          l10n.shosetsuInstallRepositoryRemoved,
        ShosetsuInstallErrorKind.extensionNoLongerInRepository =>
          l10n.shosetsuInstallExtensionGone,
        ShosetsuInstallErrorKind.libraryVersionUnsupported =>
          l10n.shosetsuInstallLibraryVersionUnsupported(switch (error.detail) {
            final detail? => detail,
            null => 'unknown',
          }, shosetsuSupportedLibVer),
        ShosetsuInstallErrorKind.flaggedSourcesToggleOff =>
          l10n.shosetsuInstallFlaggedToggleOff,
        ShosetsuInstallErrorKind.extensionHashMismatch =>
          l10n.shosetsuInstallExtensionHashMismatch,
        ShosetsuInstallErrorKind.libraryHashMismatch =>
          l10n.shosetsuInstallLibraryHashMismatch,
        ShosetsuInstallErrorKind.noUsableDownloadUrl =>
          l10n.shosetsuInstallNoUsableDownloadUrl,
        ShosetsuInstallErrorKind.noShosetsuHeader =>
          l10n.shosetsuInstallNoHeader,
        ShosetsuInstallErrorKind.headerIncomplete =>
          l10n.shosetsuInstallHeaderIncomplete,
        ShosetsuInstallErrorKind.headerIdMismatch =>
          l10n.shosetsuInstallHeaderIdMismatch,
        ShosetsuInstallErrorKind.headerVersionMismatch =>
          l10n.shosetsuInstallHeaderVersionMismatch,
        ShosetsuInstallErrorKind.headerLibraryVersionMismatch =>
          l10n.shosetsuInstallHeaderLibraryVersionMismatch,
        ShosetsuInstallErrorKind.missingExtensionLibrary =>
          switch (error.detail) {
            final detail? => l10n.shosetsuInstallMissingLibrary(detail),
            null => l10n.shosetsuInstallNoUsable,
          },
        ShosetsuInstallErrorKind.notIndex => l10n.shosetsuInstallNotIndex,
        ShosetsuInstallErrorKind.onlyPublicHttps =>
          l10n.shosetsuInstallOnlyPublicHttps,
        ShosetsuInstallErrorKind.rateLimited => l10n.shosetsuInstallRateLimited,
        ShosetsuInstallErrorKind.timedOut => l10n.shosetsuInstallTimedOut,
        ShosetsuInstallErrorKind.fileTooLarge =>
          l10n.shosetsuInstallFileTooLarge,
        ShosetsuInstallErrorKind.httpStatus => switch (error.status) {
          final status? => l10n.shosetsuInstallHttpStatus(status),
          null => l10n.shosetsuInstallRequestFailed,
        },
        ShosetsuInstallErrorKind.requestFailed =>
          l10n.shosetsuInstallRequestFailed,
        ShosetsuInstallErrorKind.tooManyRedirects =>
          l10n.shosetsuInstallTooManyRedirects,
      };
    }
    if (error is SourcesLockedException) {
      return l10n.profileUsePrimarySourcesOnSubtitle;
    }
    return l10n.shosetsuRequestFailed;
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
        : context.l10n.shosetsuRepositoryAdded);
  }

  void _addSuggested(SuggestedRepo repo) {
    _addUrl(repo.url, clearField: false);
  }

  Future<void> _remove(ShosetsuRepo repo) async {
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
      context.l10n.shosetsuRepositoryRemoved,
    );
  }

  Future<void> _toggle(
    ShosetsuRepo repo,
    ShosetsuScriptInfo script,
    bool enabled,
  ) async {
    await _run(
      () => _manager.setExtensionEnabled(repo.key, script.id, enabled),
      enabled ? context.l10n.enabled : context.l10n.disabled,
    );
  }

  /// Renders the extension's declared settings schema (known
  /// after its first load). Values are saved per profile and
  /// never logged or backed up.
  Future<void> _configure(ShosetsuRepo repo, ShosetsuScriptInfo script) async {
    final schema = _manager.settingsSchemaFor(repo.key, script.id);
    if (schema == null) return;
    final values = <String, Object?>{
      for (final field in schema)
        if (field['id'] != null)
          '${field['id']}': field['value'] ?? field['state'],
      ..._manager.settingValuesFor(repo.key, script.id),
    };
    final controllers = <String, TextEditingController>{};
    final result = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, setDialogState) => AlertDialog(
          title: Text(context.l10n.shosetsuConfigure),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(script.name, style: AppText.caption),
                const SizedBox(height: 12),
                for (final field in schema) ...[
                  if (field['type'] == 'checkbox' || field['type'] == 'switch')
                    SwitchListTile(
                      title: Text('${field['name'] ?? field['id']}'),
                      value: values['${field['id']}'] == true,
                      onChanged: (v) =>
                          setDialogState(() => values['${field['id']}'] = v),
                    )
                  else if (field['type'] == 'select' &&
                      field['options'] is List &&
                      (field['options'] as List).isNotEmpty)
                    DropdownButtonFormField<int>(
                      initialValue: () {
                        final options = field['options'] as List;
                        final current = values['${field['id']}'];
                        final index = current is num
                            ? current.toInt()
                            : options.indexOf(current);
                        return index >= 0 && index < options.length ? index : 0;
                      }(),
                      decoration: InputDecoration(
                        labelText: '${field['name'] ?? field['id']}',
                      ),
                      items: [
                        for (
                          var i = 0;
                          i < (field['options'] as List).length;
                          i++
                        )
                          DropdownMenuItem(
                            value: i,
                            child: Text('${(field['options'] as List)[i]}'),
                          ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => values['${field['id']}'] = v),
                    )
                  else
                    TextField(
                      controller: controllers.putIfAbsent(
                        '${field['id']}',
                        () => TextEditingController(
                          text: '${values['${field['id']}'] ?? ''}',
                        ),
                      ),
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: '${field['name'] ?? field['id']}',
                      ),
                      onChanged: (v) => values['${field['id']}'] = v,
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
    if (result != true || !mounted) return;
    await _run(
      () => _manager.setSettingValues(repo.key, script.id, values),
      context.l10n.shosetsuConfigure,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final screen = Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.shosetsuExtensions, style: AppText.barTitle),
      ),
      body: ListenableBuilder(
        listenable: _manager,
        builder: (context, _) {
          final repos = _manager.repos;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              const LockedSourcesBanner(),
              _sectionLabel(l10n.shosetsuAddRepository),
              _panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isTv)
                      TvTextField(
                        controller: _url,
                        focusNode: _tvUrlFocus ??= FocusNode(
                          debugLabel: 'shosetsu-repo-url',
                        ),
                        autofocus: true,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _busy ? null : _add(),
                        decoration: InputDecoration(
                          hintText: l10n.shosetsuRepositoryUrl,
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
                          hintText: l10n.shosetsuRepositoryUrl,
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
                        child: Text(_busy ? '…' : l10n.shosetsuAddRepository),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SuggestedRepoSection(
                      repos: suggestedReposFor(SuggestedRepoFormat.shosetsu),
                      isAdded: (repo) => _manager.isAdded(repo.url),
                      onAdd: _addSuggested,
                      isTv: _isTv,
                      enabled: !_busy,
                    ),
                    Text(l10n.shosetsuPrivacyNote, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.shosetsuExtensionsEnabled,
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
                                  ? l10n.shosetsuExtensionsEnabled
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
                Text(l10n.shosetsuNoRepositories, style: AppText.caption),
              for (final repo in repos) _repoCard(context, repo),
            ],
          );
        },
      ),
    );
    if (!_isTv) return screen;
    return Theme(data: _shosetsuTvTheme(Theme.of(context)), child: screen);
  }

  Widget _repoCard(BuildContext context, ShosetsuRepo repo) {
    final l10n = context.l10n;
    final query = _search.text.trim().toLowerCase();
    final visible = <ShosetsuScriptInfo>[];
    var hiddenNsfw = 0;
    for (final script in repo.scripts) {
      if (script.isNsfw && !_manager.nsfwAllowed) {
        hiddenNsfw++;
        continue;
      }
      if (query.isNotEmpty &&
          !script.name.toLowerCase().contains(query) &&
          !script.id.toLowerCase().contains(query) &&
          !script.lang.toLowerCase().contains(query)) {
        continue;
      }
      visible.add(script);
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
                          l10n.shosetsuExtensionsCount(repo.scripts.length),
                          if (hiddenNsfw > 0)
                            l10n.shosetsuHiddenNsfwCount(hiddenNsfw),
                          if (_manager.repoIsStale(repo.key))
                            l10n.shosetsuStaleIndex,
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
                          l10n.shosetsuRepositoryRefreshed,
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
            for (final script in visible) _extensionRow(context, repo, script),
          ],
        ),
      ),
    );
  }

  Widget _extensionRow(
    BuildContext context,
    ShosetsuRepo repo,
    ShosetsuScriptInfo script,
  ) {
    final l10n = context.l10n;
    final schema = _manager.settingsSchemaFor(repo.key, script.id);
    final notes = <String>[
      l10n.suggestedKindNovel,
      if (script.lang.isNotEmpty) script.lang,
      if (script.version.isNotEmpty) 'v${script.version}',
      if (!script.libVerSupported)
        l10n.shosetsuUnsupportedLibVer(script.libVer),
      if (script.isNsfw) '18+',
      if (schema != null) l10n.shosetsuNeedsConfig,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(script.name, style: AppText.body),
                Text(notes.join(' · '), style: AppText.caption),
              ],
            ),
          ),
          if (schema != null)
            IconButton(
              tooltip: l10n.shosetsuConfigure,
              icon: const Icon(Icons.settings_outlined),
              onPressed: _busy ? null : () => _configure(repo, script),
            ),
          Switch(
            value: repo.isUserEnabled(script),
            activeTrackColor: AppColors.accent,
            activeThumbColor: AppColors.textPrimary,
            inactiveTrackColor: AppColors.surface2,
            inactiveThumbColor: AppColors.textSecondary,
            onChanged: _busy || !script.libVerSupported
                ? null
                : (enabled) => _toggle(repo, script, enabled),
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
ThemeData _shosetsuTvTheme(ThemeData theme) {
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
