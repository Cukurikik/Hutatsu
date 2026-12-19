import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/error/human_error.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/bloc/sources_bloc.dart';
import 'package:hutatsu/features/sources/bloc/sources_event.dart';
import 'package:hutatsu/features/sources/bloc/sources_state.dart';

/// P7: SourcesBloc error notices are structured (action + kind),
/// never rendered raw strings. The bloc has no locale; the UI
/// renders the human sentence, so a raw URL/token in the failure
/// cannot reach the snackbar.
void main() {
  late Directory dir;
  late SourcesBloc bloc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sources-bloc-human');
    Hive.init(dir.path);
    await Hive.openBox<Map>(ProviderRegistry.boxName);
    await Hive.openBox<Map>(ProviderReposRegistry.boxName);
    bloc = SourcesBloc(
      registry: ProviderRegistry(
        downloader: _ThrowingFetcher(),
        manager: _NoopLoader(),
      ),
      repos: ProviderReposRegistry(dio: Dio()),
    );
  });

  tearDown(() async {
    await bloc.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('addRepo failure returns the kind, never the raw message', () async {
    final error = await bloc.addRepo(WebUrl('not a url'));
    expect(error, isNotNull);
    expect(error!.locked, isFalse);
    // "Repo URL is not valid" -> the invalid human sentence.
    expect(error.kind, HumanErrorKind.invalid);
  });

  test('install failure emits a structured notice, no raw text', () async {
    final source = RepoSource(
      id: EntityId('src1'),
      name: 'Src',
      version: '1.0.0',
      type: 'anime',
      lang: 'en',
      file: 'src.js',
    );
    final repo = ProviderRepo(
      url: WebUrl('https://repo.example/index.json'),
      name: 'Repo',
      description: '',
      sources: [source],
      lastSyncedAt: DateTime.now(),
    );
    final future = bloc.stream
        .firstWhere((s) => s.noticeErrorAction != null)
        .timeout(const Duration(seconds: 10));
    bloc.add(SourceInstalled(repo: repo, source: source));
    final state = await future;
    expect(state.noticeErrorAction, SourcesNoticeErrorAction.install);
    // The fetcher threw with a URL + token; classification is
    // unknown and no part of it is stored in the state.
    expect(state.noticeErrorKind, HumanErrorKind.unknown);
    expect(state.notice, isNull);
  });

  test('update of a missing repo is update + notFound', () async {
    final future = bloc.stream
        .firstWhere((s) => s.noticeErrorAction != null)
        .timeout(const Duration(seconds: 10));
    bloc.add(
      SourceUpdated(
        ProviderRegistry.providerKey(
          RepoUrl('https://repo.example/index.json'),
          SourceId('src1'),
        ),
      ),
    );
    final state = await future;
    expect(state.noticeErrorAction, SourcesNoticeErrorAction.update);
    expect(state.noticeErrorKind, HumanErrorKind.notFound);
    expect(state.notice, isNull);
  });

  test('a plain notice clears a previous error notice', () async {
    final errorFuture = bloc.stream
        .firstWhere((s) => s.noticeErrorAction != null)
        .timeout(const Duration(seconds: 10));
    bloc.add(
      SourceUpdated(
        ProviderRegistry.providerKey(
          RepoUrl('https://repo.example/index.json'),
          SourceId('src1'),
        ),
      ),
    );
    await errorFuture;
    final plainFuture = bloc.stream
        .firstWhere((s) => s.notice == 'Installed Src')
        .timeout(const Duration(seconds: 10));
    bloc.add(const SourcesNoticeRequested('Installed Src'));
    final state = await plainFuture;
    expect(state.noticeErrorAction, isNull);
    expect(state.noticeErrorKind, isNull);
  });
}

class _ThrowingFetcher implements ProviderJsFetcher {
  @override
  Future<CachedProvider> fetch({
    required String name,
    required WebUrl url,
    bool force = false,
  }) async => throw Exception(
    'boom https://repo.example/src.js?key=tok_live_SECRET123',
  );
  @override
  Future<void> remove(String name) async {}
}

class _NoopLoader implements ProviderRuntimeLoader {
  @override
  JsProvider? get(EntityId id) => null;
  @override
  Future<void> load({
    required SourceId sourceId,
    required String jsSource,
    RepoUrl originRepoUrl = const RepoUrl(''),
    String displayName = '',
  }) async {}
  @override
  void setSettings(SourceId sourceId, Map<String, dynamic> settings) {}
  @override
  void remove(EntityId id) {}
}
