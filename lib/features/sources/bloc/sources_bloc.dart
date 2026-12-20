import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive/hive.dart';

import '../../../core/di/injector.dart';
import '../../../core/error/human_error.dart';
import '../../../core/profiles/profile_sources.dart';
import '../../../core/provider/provider_registry.dart';
import '../../../core/provider/provider_repo_registry.dart';
import 'sources_event.dart';
import 'sources_state.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Owns the data for the Sources screen — the installed registry and the
/// tracked repos.
///
/// Subscribes to BOTH Hive boxes ([ProviderRegistry.watch] and
/// [ProviderReposRegistry.watch]) in the constructor and re-emits on any
/// change, so the Installed and Repos tabs auto-update regardless of who
/// mutated the registry (including the per-source Install/Uninstall
/// buttons that call the registry directly). Subscriptions are cancelled
/// in [close].
class SourcesBloc extends Bloc<SourcesEvent, SourcesState> {
  SourcesBloc({
    required ProviderRegistry registry,
    required ProviderReposRegistry repos,
  }) : _registry = registry,
       _repos = repos,
       super(const SourcesState()) {
    on<SourcesStarted>(_onStarted);
    on<SourcesRefreshed>(_onRefreshed);
    on<SourceInstalled>(_onInstalled);
    on<SourceUpdated>(_onUpdated);
    on<RepoUpdated>(_onRepoUpdated);
    on<SourceUninstalled>(_onUninstalled);
    on<SourceEnabledToggled>(_onEnabledToggled);
    on<RepoAdded>(_onRepoAdded);
    on<RepoRefreshed>(_onRepoRefreshed);
    on<RepoRemoved>(_onRepoRemoved);
    on<SourcesNoticeRequested>(_onNoticeRequested);

    _registrySub = _registry.watch().listen((_) {
      if (!isClosed) add(const SourcesRefreshed());
    });
    _reposSub = _repos.watch().listen((_) {
      if (!isClosed) add(const SourcesRefreshed());
    });
    _profiles?.revision.addListener(_onProfileSourcesChanged);

    add(const SourcesStarted());
  }

  final ProviderRegistry _registry;
  final ProviderReposRegistry _repos;
  final ProfileSources? _profiles = sl.isRegistered<ProfileSources>()
      ? sl<ProfileSources>()
      : null;

  void _onProfileSourcesChanged() {
    if (!isClosed) add(const SourcesRefreshed());
  }

  /// A profile on the main profile's list can look but not change it.
  bool get _locked => _profiles?.isLocked ?? false;

  /// True (and tells the user) when the change isn't theirs to make.
  bool _blocked(Emitter<SourcesState> emit) {
    if (!_locked) return false;
    _emitErrorNotice(emit, SourcesNoticeErrorAction.profileLocked, null);
    return true;
  }

  StreamSubscription<BoxEvent>? _registrySub;
  StreamSubscription<BoxEvent>? _reposSub;

  @override
  Future<void> close() async {
    _profiles?.revision.removeListener(_onProfileSourcesChanged);
    await _registrySub?.cancel();
    await _reposSub?.cancel();
    return super.close();
  }

  SourcesState _snapshot({
    String? notice,
    int? noticeSeq,
    HumanErrorKind? noticeErrorKind,
    SourcesNoticeErrorAction? noticeErrorAction,
    bool clearNotice = false,
    bool clearNoticeError = false,
  }) => state.copyWith(
    status: SourcesStatus.ready,
    installed: _registry.getAll(),
    repos: _repos.getAll(),
    notice: notice,
    noticeSeq: noticeSeq,
    noticeErrorKind: noticeErrorKind,
    noticeErrorAction: noticeErrorAction,
    clearNotice: clearNotice,
    clearNoticeError: clearNoticeError,
  );

  void _onStarted(SourcesStarted event, Emitter<SourcesState> emit) {
    emit(_snapshot());
  }

  void _onRefreshed(SourcesRefreshed event, Emitter<SourcesState> emit) {
    emit(_snapshot());
  }

  Future<void> _onInstalled(
    SourceInstalled event,
    Emitter<SourcesState> emit,
  ) async {
    if (_blocked(emit)) return;
    final source = event.source;
    final repo = event.repo;
    try {
      await _registry.install(
        sourceId: SourceId(source.id),
        fileUrl: DownloadUrl(_repos.resolveFileUrl(repo, source)),
        logoUrl: ImageUrl(ProviderReposRegistry.resolveLogoUrl(repo, source) ?? ''),
        repoUrl: RepoUrl(repo.url),
        displayName: source.name,
        version: source.version,
        // Always pull fresh JS on install: a leftover 24h Hive cache entry from
        // a prior install of this sourceId would otherwise be returned stale,
        // so a reinstall never picks up the provider's current code.
        force: true,
      );
      _emitNotice(emit, 'Installed ${source.name}');
    } catch (e) {
      _emitErrorNotice(emit, SourcesNoticeErrorAction.install, e);
    }
  }

  /// Force-reinstalls one source from its repo's current manifest.
  Future<void> _onUpdated(
    SourceUpdated event,
    Emitter<SourcesState> emit,
  ) async {
    final repoUrl = ProviderRegistry.repoUrlOf(event.key);
    final sourceId = ProviderRegistry.sourceIdOf(event.key);
    final repo = _repos.get(WebUrl(repoUrl));
    RepoSource? source;
    if (repo != null) {
      for (final s in repo.sources) {
        if (s.id == sourceId) {
          source = s;
          break;
        }
      }
    }
    if (repo == null || source == null) {
      _emitErrorNotice(
        emit,
        SourcesNoticeErrorAction.update,
        null,
        kind: HumanErrorKind.notFound,
      );
      return;
    }
    try {
      await _registry.install(
        sourceId: SourceId(source.id),
        fileUrl: DownloadUrl(_repos.resolveFileUrl(repo, source)),
        logoUrl: ImageUrl(ProviderReposRegistry.resolveLogoUrl(repo, source) ?? ''),
        repoUrl: RepoUrl(repo.url),
        displayName: source.name,
        version: source.version,
        force: true,
        claim: false,
      );
      _emitNotice(emit, 'Updated ${source.name} to v${source.version}');
    } catch (e) {
      _emitErrorNotice(emit, SourcesNoticeErrorAction.update, e);
    }
  }

  /// Updates every installed source in a repo that has a newer manifest version.
  Future<void> _onRepoUpdated(
    RepoUpdated event,
    Emitter<SourcesState> emit,
  ) async {
    final repo = _repos.get(WebUrl(event.repoUrl));
    if (repo == null) return;
    final installed = <String, ProviderRegistryEntry>{
      for (final e in _registry.getAll())
        ProviderRegistry.providerKey(e.originRepoUrl, SourceId(e.name)): e,
    };
    var updated = 0;
    for (final source in repo.sources) {
      final key = ProviderRegistry.providerKey(RepoUrl(repo.url), SourceId(source.id));
      final entry = installed[key];
      if (entry == null) continue;
      if (!isProviderVersionNewer(source.version, entry.version)) continue;
      try {
        await _registry.install(
          sourceId: SourceId(source.id),
          fileUrl: DownloadUrl(_repos.resolveFileUrl(repo, source)),
          logoUrl: ImageUrl(ProviderReposRegistry.resolveLogoUrl(repo, source) ?? ''),
          repoUrl: RepoUrl(repo.url),
          displayName: source.name,
          version: source.version,
          force: true,
          claim: false,
        );
        updated++;
      } catch (_) {}
    }
    _emitNotice(
      emit,
      updated > 0
          ? 'Updated $updated source${updated == 1 ? '' : 's'} in ${repo.displayName}'
          : '${repo.displayName} is already up to date',
    );
  }

  Future<void> _onUninstalled(
    SourceUninstalled event,
    Emitter<SourcesState> emit,
  ) async {
    if (_blocked(emit)) return;
    await _registry.uninstall(event.key);
    final name = event.displayName ?? ProviderRegistry.sourceIdOf(event.key);
    _emitNotice(emit, 'Removed $name');
  }

  Future<void> _onEnabledToggled(
    SourceEnabledToggled event,
    Emitter<SourcesState> emit,
  ) async {
    if (_blocked(emit)) return;
    await _registry.setEnabled(event.key, event.enabled);
    // The box-watch subscription re-emits the fresh snapshot.
  }

  Future<void> _onRepoAdded(RepoAdded event, Emitter<SourcesState> emit) async {
    if (_blocked(emit)) return;
    try {
      final repo = await _repos.fetchAndCache(
        event.url,
        customName: event.customName,
      );
      _emitNotice(emit, 'Added ${repo.displayName}');
    } catch (e) {
      _emitErrorNotice(emit, SourcesNoticeErrorAction.addRepo, e);
    }
  }

  Future<void> _onRepoRefreshed(
    RepoRefreshed event,
    Emitter<SourcesState> emit,
  ) async {
    try {
      final repo = await _repos.fetchAndCache(
        WebUrl(event.repoUrl),
        force: true,
      );
      // The box-watch re-emits the snapshot; surface a count of updates found.
      final installed = <String, ProviderRegistryEntry>{
        for (final e in _registry.getAll())
          ProviderRegistry.providerKey(e.originRepoUrl, SourceId(e.name)): e,
      };
      var updates = 0;
      for (final s in repo.sources) {
        final entry = installed[ProviderRegistry.providerKey(RepoUrl(repo.url), SourceId(s.id))];
        if (entry != null && isProviderVersionNewer(s.version, entry.version)) {
          updates++;
        }
      }
      final stale =
          _repos.lastFetchStatus(repo.url)?.name == 'stale';
      _emitNotice(
        emit,
        stale
            ? "Showing saved copy of ${repo.displayName} — couldn't refresh"
            : updates > 0
            ? '$updates update${updates == 1 ? '' : 's'} available in ${repo.displayName}'
            : '${repo.displayName} is up to date',
      );
    } catch (e) {
      _emitErrorNotice(emit, SourcesNoticeErrorAction.refreshRepo, e);
    }
  }

  /// Pull-to-refresh: re-fetch every tracked repo's manifest. Awaitable so the
  /// RefreshIndicator can spin until done.
  Future<void> refreshAllRepos() async {
    var failed = 0;
    final repos = _repos.getAll();
    for (final repo in repos) {
      try {
        await _repos.fetchAndCache(repo.url, force: true);
      } catch (_) {
        failed++;
      }
    }
    // Pulling to refresh and watching the spinner finish is read as success.
    // Only speak up when nothing got through; a single flaky repo out of
    // several isn't worth interrupting for.
    if (failed > 0 && failed == repos.length) {
      ErrorReporting.showError("Couldn't refresh sources");
    }
    if (!isClosed) add(const SourcesRefreshed());
  }

  Future<void> _onRepoRemoved(
    RepoRemoved event,
    Emitter<SourcesState> emit,
  ) async {
    if (_blocked(emit)) return;
    await _repos.remove(event.url);
    final name = event.displayName ?? event.url;
    _emitNotice(emit, 'Removed $name');
  }

  void _onNoticeRequested(
    SourcesNoticeRequested event,
    Emitter<SourcesState> emit,
  ) {
    _emitNotice(emit, event.message);
  }

  void _emitNotice(Emitter<SourcesState> emit, String message) {
    emit(
      _snapshot(
        notice: message,
        noticeSeq: state.noticeSeq + 1,
        clearNoticeError: true,
      ),
    );
  }

  /// Structured error notice (P7): stores only the action and the
  /// classified kind — never the raw error, which can carry URLs,
  /// tokens and stack fragments. The UI renders the localized
  /// human sentence. A locked profile keeps its specific sentence
  /// ([SourcesNoticeErrorAction.profileLocked], no kind).
  void _emitErrorNotice(
    Emitter<SourcesState> emit,
    SourcesNoticeErrorAction action,
    Object? error, {
    HumanErrorKind? kind,
  }) {
    final locked =
        error is SourcesLockedException ||
        action == SourcesNoticeErrorAction.profileLocked;
    emit(
      _snapshot(
        noticeSeq: state.noticeSeq + 1,
        clearNotice: true,
        noticeErrorAction: locked
            ? SourcesNoticeErrorAction.profileLocked
            : action,
        noticeErrorKind: locked ? null : kind ?? classifyHumanError(error),
        // copyWith keeps the old kind when the new one is null;
        // a locked notice must not inherit a stale kind.
        clearNoticeError: locked,
      ),
    );
  }

  /// Imperative add-repo used by the add-repo dialog, which needs the
  /// outcome inline (it shows the error in the dialog and keeps it open on
  /// failure). Returns null on success (and queues an "Added …" notice via
  /// [SourcesNoticeRequested]). On failure returns the classified kind
  /// (or `locked: true` for the main-profile sentence) — never the raw
  /// error text; the dialog renders the localized human sentence and
  /// keeps itself open.
  Future<({HumanErrorKind? kind, bool locked})?> addRepo(
    WebUrl url, {
    String? customName,
  }) async {
    if (_locked) return (kind: null, locked: true);
    try {
      final repo = await _repos.fetchAndCache(url, customName: customName);
      if (!isClosed) add(SourcesNoticeRequested('Added ${repo.displayName}'));
      return null;
    } catch (e) {
      if (e is SourcesLockedException) return (kind: null, locked: true);
      return (kind: classifyHumanError(e), locked: false);
    }
  }
}
