import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/executor_host/hutatsu_plugin_executor_dio_transport.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

/// Fake adapter: tidak ada network/konten nyata.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter({
    this.statusCode = 200,
    List<List<int>>? chunks,
    this.headers = const {},
    this.hangHeaders = false,
    this.hangBody = false,
    this.throwError,
    this.chunkInterval,
  }) : chunks = chunks ?? [utf8.encode('{"items":[]}')];

  int statusCode;
  List<List<int>> chunks;
  Map<String, List<String>> headers;
  bool hangHeaders;
  bool hangBody;
  Object? throwError;
  Duration? chunkInterval;

  int requests = 0;
  RequestOptions? lastOptions;
  bool cancelFired = false;
  int bodyListens = 0;
  bool bodyCancelled = false;
  final Completer<void> started = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    lastOptions = options;
    if (!started.isCompleted) started.complete();
    unawaited(cancelFuture?.then((_) => cancelFired = true));
    final error = throwError;
    if (error != null) throw error;
    if (hangHeaders) {
      return Completer<ResponseBody>().future;
    }
    late final StreamController<Uint8List> body;
    body = StreamController<Uint8List>(
      onListen: () {
        bodyListens++;
        if (hangBody) return;
        final interval = chunkInterval;
        if (interval == null) {
          for (final chunk in chunks) {
            body.add(Uint8List.fromList(chunk));
          }
          unawaited(body.close());
          return;
        }
        var index = 0;
        Timer.periodic(interval, (timer) {
          if (body.isClosed || index >= chunks.length) {
            timer.cancel();
            if (!body.isClosed) unawaited(body.close());
            return;
          }
          body.add(Uint8List.fromList(chunks[index++]));
        });
      },
      onCancel: () => bodyCancelled = true,
    );
    return ResponseBody(
      body.stream,
      statusCode,
      headers: headers,
    );
  }

  @override
  void close({bool force = false}) {}
}

HutatsuExecutorDioTransport transport(
  FakeAdapter adapter, {
  DateTime Function()? nowUtc,
}) {
  return HutatsuExecutorDioTransport(
    adapter: adapter,
    nowUtc: nowUtc,
  );
}

Future<HutatsuExecutorHostFetchResponse> fetch(
  HutatsuExecutorDioTransport t, {
  String url = 'https://plugins.example.com/search?q=uji',
  Duration timeout = const Duration(seconds: 5),
  int maxResponseBytes = hutatsuExecutorHostMaxFetchBytes,
  Future<void>? abortSignal,
}) {
  return t(
    Uri.parse(url),
    timeout: timeout,
    maxResponseBytes: maxResponseBytes,
    abortSignal: abortSignal ?? Completer<void>().future,
  );
}

void main() {
  group('executor Dio transport', () {
    test('GET persis header allowlist tanpa kredensial',
        () async {
      final adapter = FakeAdapter(headers: const {
        'content-length': ['12'],
      });
      final response = await fetch(transport(adapter));
      expect(response.statusCode, 200);
      expect(response.declaredLength, 12);
      expect(
        await response.body
            .fold<List<int>>([], (a, c) => a..addAll(c)),
        utf8.encode('{"items":[]}'),
      );
      final options = adapter.lastOptions!;
      expect(options.method, 'GET');
      expect(
        options.uri.toString(),
        'https://plugins.example.com/search?q=uji',
      );
      expect(options.followRedirects, isFalse);
      expect(options.maxRedirects, 0);
      expect(options.persistentConnection, isFalse);
      expect(options.responseType, ResponseType.stream);
      expect(options.data, isNull);
      final headerNames = options.headers.keys
          .map((k) => k.toLowerCase())
          .toSet();
      expect(
        headerNames.difference(
          {'accept', 'user-agent', 'content-length'},
        ),
        isEmpty,
      );
      expect(headerNames, containsAll(['accept', 'user-agent']));
      for (final forbidden in [
        'authorization',
        'cookie',
        'referer',
        'origin',
        'x-api-key',
        'api-key',
      ]) {
        expect(headerNames, isNot(contains(forbidden)));
      }
      expect(adapter.requests, 1);
    });

    test('redirect 3xx tidak diikuti body tidak dibaca',
        () async {
      final adapter = FakeAdapter(
        statusCode: 302,
        headers: const {
          'location': ['https://lain.example.com/x'],
        },
      );
      final response = await fetch(transport(adapter));
      expect(response.statusCode, 302);
      expect(await response.body.toList(), isEmpty);
      expect(adapter.bodyCancelled, isTrue);
      expect(adapter.requests, 1);
    });

    test('429 dihormati tanpa retry Retry-After detik cap',
        () async {
      final adapter = FakeAdapter(
        statusCode: 429,
        headers: const {
          'retry-after': ['7200'],
        },
      );
      final response = await fetch(transport(adapter));
      expect(response.statusCode, 429);
      expect(response.retryAfterSeconds, 3600);
      expect(adapter.bodyCancelled, isTrue);
      await Future<void>.delayed(
        const Duration(milliseconds: 50),
      );
      expect(adapter.requests, 1);
    });

    test('Retry-After HTTP-date ketat', () async {
      // 2026-12-19 adalah Sabtu (terverifikasi kalender).
      final now = DateTime.utc(2026, 12, 19, 5, 0, 0);
      Future<int?> retryAfter(String value) async {
        final adapter = FakeAdapter(
          statusCode: 429,
          headers: {
            'retry-after': [value],
          },
        );
        final response = await fetch(
          transport(adapter, nowUtc: () => now),
        );
        return response.retryAfterSeconds;
      }

      expect(
        await retryAfter('Sat, 19 Dec 2026 05:02:00 GMT'),
        120,
      );
      expect(
        await retryAfter('Sat, 19 Dec 2026 04:00:00 GMT'),
        0,
      );
      // Hari tidak cocok, format usang, negatif, desimal,
      // dan sampah: null, tidak mengarang tunggu.
      expect(
        await retryAfter('Sun, 19 Dec 2026 05:02:00 GMT'),
        isNull,
      );
      expect(await retryAfter('-5'), isNull);
      expect(await retryAfter('1.5'), isNull);
      expect(await retryAfter('besok'), isNull);
      expect(
        await retryAfter('Sat, 19 Dec 2026 05:02:00 WIB'),
        isNull,
      );
      expect(await retryAfter('99999999999'), 3600);
    });

    test('content-length berlebih ditolak sebelum body',
        () async {
      final adapter = FakeAdapter(headers: const {
        'content-length': ['2097153'],
      });
      final response = await fetch(transport(adapter));
      expect(response.statusCode, 200);
      expect(response.declaredLength, 2097153);
      expect(adapter.bodyCancelled, isTrue);
    });

    test('cap pemanggil lebih besar tetap keras 2 MiB',
        () async {
      final adapter = FakeAdapter(headers: const {
        'content-length': ['2097153'],
      });
      final response = await fetch(
        transport(adapter),
        maxResponseBytes: 64 * 1024 * 1024,
      );
      expect(response.declaredLength, 2097153);
      expect(adapter.bodyCancelled, isTrue);
    });

    test('content-length duplikat berbeda gagal tertutup',
        () async {
      final adapter = FakeAdapter(headers: const {
        'content-length': ['12', '13'],
      });
      await expectLater(
        fetch(transport(adapter)),
        throwsA(
          isA<HutatsuExecutorTransportException>().having(
            (e) => e.kind,
            'kind',
            HutatsuExecutorTransportErrorKind.network,
          ),
        ),
      );
      expect(adapter.bodyCancelled, isTrue);
    });

    test('chunk streaming melewati cap dibatalkan',
        () async {
      final adapter = FakeAdapter(chunks: [
        List<int>.filled(8, 1),
        List<int>.filled(8, 2),
        List<int>.filled(8, 3),
      ]);
      final response = await fetch(
        transport(adapter),
        maxResponseBytes: 16,
      );
      final received = <int>[];
      await expectLater(
        response.body.forEach(received.addAll),
        throwsA(
          isA<HutatsuExecutorTransportException>().having(
            (e) => e.kind,
            'kind',
            HutatsuExecutorTransportErrorKind
                .responseTooLarge,
          ),
        ),
      );
      expect(received.length, 16);
      expect(adapter.cancelFired, isTrue);
    });

    test('tepat cap lolos', () async {
      final adapter = FakeAdapter(chunks: [
        List<int>.filled(16, 7),
      ]);
      final response = await fetch(
        transport(adapter),
        maxResponseBytes: 16,
      );
      final bytes = await response.body
          .fold<List<int>>([], (a, c) => a..addAll(c));
      expect(bytes.length, 16);
    });

    test('deadline total header membatalkan sungguhan',
        () async {
      final adapter = FakeAdapter(hangHeaders: true);
      await expectLater(
        fetch(
          transport(adapter),
          timeout: const Duration(milliseconds: 100),
        ),
        throwsA(
          isA<HutatsuExecutorTransportException>().having(
            (e) => e.kind,
            'kind',
            HutatsuExecutorTransportErrorKind.timedOut,
          ),
        ),
      );
      expect(adapter.cancelFired, isTrue);
      expect(adapter.requests, 1);
    });

    test('deadline total body membatalkan sungguhan',
        () async {
      final adapter = FakeAdapter(hangBody: true);
      final response = await fetch(
        transport(adapter),
        timeout: const Duration(milliseconds: 100),
      );
      await expectLater(
        response.body.toList(),
        throwsA(
          isA<HutatsuExecutorTransportException>().having(
            (e) => e.kind,
            'kind',
            HutatsuExecutorTransportErrorKind.timedOut,
          ),
        ),
      );
      expect(adapter.cancelFired, isTrue);
    });

    test('abort host header dan body membatalkan',
        () async {
      final headerAdapter = FakeAdapter(hangHeaders: true);
      final headerAbort = Completer<void>();
      final pending = fetch(
        transport(headerAdapter),
        abortSignal: headerAbort.future,
      );
      await headerAdapter.started.future;
      headerAbort.complete();
      await expectLater(
        pending,
        throwsA(
          isA<HutatsuExecutorTransportException>().having(
            (e) => e.kind,
            'kind',
            HutatsuExecutorTransportErrorKind.cancelled,
          ),
        ),
      );
      expect(headerAdapter.cancelFired, isTrue);

      final bodyAdapter = FakeAdapter(hangBody: true);
      final bodyAbort = Completer<void>();
      final response = await fetch(
        transport(bodyAdapter),
        abortSignal: bodyAbort.future,
      );
      final listening = response.body.toList();
      bodyAbort.complete();
      await expectLater(
        listening,
        throwsA(
          isA<HutatsuExecutorTransportException>().having(
            (e) => e.kind,
            'kind',
            HutatsuExecutorTransportErrorKind.cancelled,
          ),
        ),
      );
      expect(bodyAdapter.cancelFired, isTrue);
    });

    test('cancel langganan membatalkan permintaan',
        () async {
      final adapter = FakeAdapter(hangBody: true);
      final response = await fetch(transport(adapter));
      final subscription = response.body.listen((_) {});
      await Future<void>.delayed(
        const Duration(milliseconds: 20),
      );
      await subscription.cancel();
      await Future<void>.delayed(
        const Duration(milliseconds: 20),
      );
      expect(adapter.cancelFired, isTrue);
      expect(adapter.bodyCancelled, isTrue);
    });

    test('URL tidak sah ditolak sebelum network', () async {
      for (final url in [
        'http://plugins.example.com/x',
        'https://animeindo.cloud/x',
        'https://sub.animeindo.cloud/x',
        'https://myanimeku.com/x',
        'https://user:pass@plugins.example.com/x',
        'https://plugins.example.com:8443/x',
        'https://plugins.example.com/x#fragmen',
        'https://plugins.example.com/x?token=rahasia',
        'https://127.0.0.1/x',
      ]) {
        final adapter = FakeAdapter();
        await expectLater(
          fetch(transport(adapter), url: url),
          throwsA(
            isA<HutatsuExecutorTransportException>().having(
              (e) => e.kind,
              'kind',
              HutatsuExecutorTransportErrorKind
                  .invalidRequest,
            ),
          ),
          reason: url,
        );
        expect(adapter.requests, 0, reason: url);
      }
    });

    test('galat asal disanitasi tanpa bocor isi', () async {
      final adapter = FakeAdapter(
        throwError: DioException(
          requestOptions: RequestOptions(
            path: 'https://x.example.com/?q=judul-rahasia',
          ),
          type: DioExceptionType.connectionError,
          message: 'token=rahasia judul-rahasia',
        ),
      );
      try {
        await fetch(transport(adapter));
        fail('seharusnya melempar');
      } on HutatsuExecutorTransportException catch (e) {
        expect(
          e.kind,
          HutatsuExecutorTransportErrorKind.network,
        );
        expect(e.toString().contains('rahasia'), isFalse);
        expect(e.toString().contains('example.com'), isFalse);
      }

      final generic = FakeAdapter(
        throwError: StateError('cookie=rahasia'),
      );
      await expectLater(
        fetch(transport(generic)),
        throwsA(
          predicate<Object>(
            (e) =>
                e is HutatsuExecutorTransportException &&
                !e.toString().contains('rahasia'),
          ),
        ),
      );
    });

    test('pause downstream menghentikan upstream',
        () async {
      final adapter = FakeAdapter(
        chunks: [
          for (var i = 0; i < 20; i++) [i],
        ],
        chunkInterval: const Duration(milliseconds: 20),
      );
      final response = await fetch(transport(adapter));
      var received = 0;
      final subscription = response.body.listen((_) {
        received++;
      });
      await Future<void>.delayed(
        const Duration(milliseconds: 50),
      );
      subscription.pause();
      final atPause = received;
      await Future<void>.delayed(
        const Duration(milliseconds: 120),
      );
      // Paling banyak satu chunk yang sudah di buffer
      // Dio saat pause; upstream tidak terus mengalir.
      expect(received, lessThanOrEqualTo(atPause + 1));
      await subscription.cancel();
    });

    test('factory menghasilkan transport kontrak host',
        () async {
      final adapter = FakeAdapter();
      final HutatsuExecutorHostTransport t =
          hutatsuExecutorDioTransport(adapter: adapter);
      final response = await t(
        Uri.parse('https://plugins.example.com/x'),
        timeout: const Duration(seconds: 5),
        maxResponseBytes: 1024,
        abortSignal: Completer<void>().future,
      );
      expect(response.statusCode, 200);
      await response.body.drain<void>();
    });

    test('konkuren cap per permintaan tidak tercampur',
        () async {
      final adapter = FakeAdapter(chunks: [
        List<int>.filled(16, 3),
      ]);
      final t = transport(adapter);
      Future<int> run(int cap) async {
        try {
          final r = await fetch(t, maxResponseBytes: cap);
          return await r.body
              .fold<int>(0, (a, c) => a + c.length);
        } on HutatsuExecutorTransportException {
          return -1;
        }
      }

      final results = await Future.wait([run(16), run(8)]);
      expect(results, containsAll([16, -1]));
      expect(adapter.requests, 2);
    });

    test('status gagal lain body tidak dibaca', () async {
      for (final status in [201, 204, 400, 404, 500]) {
        final adapter = FakeAdapter(statusCode: status);
        final response = await fetch(transport(adapter));
        expect(response.statusCode, status);
        expect(adapter.bodyCancelled, isTrue, reason: '$status');
        expect(adapter.requests, 1, reason: '$status');
      }
    });
  });
}
