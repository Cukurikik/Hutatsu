import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/anilist/anilist_network_policy.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/error/failure.dart';
import 'package:hutatsu/core/error/result.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Ronde 22: the sealed Result + typed Failure taxonomy, and the catalogue
// repository boundary that produces it. The mapping cases pin the exact
// categories the home cubit's old catch branches distinguished, so the
// migration cannot silently reclassify a failure.

void main() {
  group('Result', () {
    test('Ok carries its value through fold, map and switch', () {
      const Result<int> result = Ok(41);
      expect(result.fold((_) => -1, (v) => v + 1), 42);
      expect(result.map((v) => '$v').fold((_) => 'err', (v) => v), '41');
      final label = switch (result) {
        Ok(:final value) => 'ok $value',
        Err(:final failure) => 'err $failure',
      };
      expect(label, 'ok 41');
    });

    test('Err carries its failure through fold and map untouched', () {
      final failure = UnknownFailure(cause: StateError('boom'));
      final Result<int> result = Err(failure);
      expect(result.fold((f) => identical(f, failure), (_) => false), isTrue);
      final mapped = result.map((v) => v + 1);
      expect(
        mapped.fold((f) => identical(f, failure), (_) => false),
        isTrue,
      );
      final label = switch (result) {
        Ok(:final value) => 'ok $value',
        Err(failure: UnknownFailure()) => 'unknown',
        Err() => 'other failure',
      };
      expect(label, 'unknown');
    });

    test('guard returns Ok for a value and Err for a throw', () async {
      expect(
        (await Result.guard(() async => 7)).fold((_) => -1, (v) => v),
        7,
      );
      final boom = StateError('boom');
      final result = await Result.guard<int>(() async => throw boom);
      switch (result) {
        case Ok():
          fail('a throw must not come back as Ok');
        case Err(:final failure):
          expect(failure, isA<UnknownFailure>());
          expect(identical(failure.cause, boom), isTrue);
          expect(failure.stackTrace, isNotNull);
      }
    });
  });

  group('Failure.fromException', () {
    final req = RequestOptions(path: '/x');

    test('cloudflare keeps its solve url', () {
      const e = CloudflareRequiredException(WebUrl('https://source.example/cf'));
      final f = Failure.fromException(e);
      expect(f, isA<CloudflareFailure>());
      expect((f as CloudflareFailure).url, 'https://source.example/cf');
      expect(identical(f.cause, e), isTrue);
    });

    test('a direct timeout is a TimeoutFailure', () {
      expect(
        Failure.fromException(TimeoutException('slow')),
        isA<TimeoutFailure>(),
      );
    });

    test('the AniList rate limit keeps its clamped wait, wrapped or not',
        () {
      final direct = Failure.fromException(
        const AniListRateLimited(Duration(seconds: 42)),
      );
      expect(direct, isA<RateLimitedFailure>());
      expect((direct as RateLimitedFailure).seconds, 42);

      final wrapped = Failure.fromException(
        DioException(
          requestOptions: req,
          type: DioExceptionType.cancel,
          error: const AniListRateLimited(Duration(seconds: 5)),
        ),
      );
      expect(wrapped, isA<RateLimitedFailure>());
      expect((wrapped as RateLimitedFailure).seconds, 5);
    });

    test('socket failures are offline, including provider-wrapped ones', () {
      expect(
        Failure.fromException(const SocketException('no route')),
        isA<OfflineFailure>(),
      );
      expect(
        Failure.fromException(
          ProviderException('SocketException: Failed host lookup: x'),
        ),
        isA<OfflineFailure>(),
      );
    });

    test('a Dio receive-timeout is offline, not a deadline timeout', () {
      // The old home cubit only treated its own Future.timeout
      // TimeoutException as "timed out"; a Dio timeout fell into the
      // generic branch and was confirmed as offline. Keep that split.
      expect(
        Failure.fromException(
          DioException(
            requestOptions: req,
            type: DioExceptionType.receiveTimeout,
          ),
        ),
        isA<OfflineFailure>(),
      );
    });

    test('a source saying no is unknown, not offline', () {
      expect(
        Failure.fromException(
          DioException(
            requestOptions: req,
            type: DioExceptionType.badResponse,
          ),
        ),
        isA<UnknownFailure>(),
      );
      expect(
        Failure.fromException(StateError('parse failed')),
        isA<UnknownFailure>(),
      );
      // A wrapped timeout was generic before the migration; it stays so.
      expect(
        Failure.fromException(ProviderException('TimeoutException')),
        isA<UnknownFailure>(),
      );
    });

    test('the stack trace rides along untouched', () {
      final stack = StackTrace.current;
      final f = Failure.fromException(StateError('x'), stack);
      expect(identical(f.stackTrace, stack), isTrue);
    });
  });

  group('catalogue repository Result boundary', () {
    test('homeResult returns sections as Ok', () async {
      final repo = _Repo(sections: [_section('Latest')]);
      final result = await repo.homeResult(sourceId: SourceId('ani:1'));
      expect(repo.askedFor, 'ani:1');
      expect(
        result.fold((_) => 'err', (s) => s.single.title),
        'Latest',
      );
    });

    test('homeResult maps a throw to Err instead of throwing', () async {
      final repo = _Repo(error: const SocketException('no route'));
      final result = await repo.homeResult();
      switch (result) {
        case Ok():
          fail('a throwing repository must not come back as Ok');
        case Err(:final failure):
          expect(failure, isA<OfflineFailure>());
      }
    });

    test('the boundary timeout surfaces as TimeoutFailure', () async {
      final repo = _Repo(hangs: true);
      final result = await repo.homeResult(
        timeout: const Duration(milliseconds: 10),
      );
      switch (result) {
        case Ok():
          fail('a hanging repository must not come back as Ok');
        case Err(:final failure):
          expect(failure, isA<TimeoutFailure>());
      }
    });

    test('searchResult and searchStatusResult map throws to Err', () async {
      final repo = _Repo(error: StateError('boom'));
      expect(
        (await repo.searchResult('q')).fold((_) => 'err', (_) => 'ok'),
        'err',
      );
      expect(
        (await repo.searchStatusResult('q')).fold(
          (_) => 'err',
          (_) => 'ok',
        ),
        'err',
      );
    });

    test('searchStatusResult keeps items and outcome on success', () async {
      final repo = _Repo(items: [_item('A show')]);
      final result = await repo.searchStatusResult('q', page: 2);
      expect(repo.lastPage, 2);
      expect(
        result.fold((_) => 'err', (r) => '${r.items.single.title}/${r.outcome}'),
        'A show/SourceOutcome.ok',
      );
    });
  });
}

HomeSection _section(String title) =>
    HomeSection(title: title, items: [_item(title)]);

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('https://x/$title'),
  type: ProviderType.anime,
  sourceId: SourceId('ani:1'),
);

class _Repo implements CatalogueRepository {
  _Repo({this.sections = const [], this.items = const [], this.error, this.hangs = false});

  final List<HomeSection> sections;
  final List<MediaItem> items;
  final Object? error;
  final bool hangs;
  String? askedFor;
  int? lastPage;

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    askedFor = sourceId;
    if (hangs) await Completer<void>().future;
    if (error != null) throw error!;
    return sections;
  }

  @override
  Future<List<MediaItem>> search(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    if (error != null) throw error!;
    return items;
  }

  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) async {
    lastPage = page;
    if (error != null) throw error!;
    return (items: items, outcome: SourceOutcome.ok);
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
