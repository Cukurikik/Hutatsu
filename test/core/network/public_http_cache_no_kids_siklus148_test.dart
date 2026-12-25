import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/public_http_cache.dart';

class _FakeAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      '{"v":$calls}',
      200,
      headers: {
        'content-type': ['application/json'],
        'cache-control': ['public, max-age=3600'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('siklus148 gate has no Kids leg; identity/incognito stay', () async {
    expect(
      PublicHttpCacheBypass.values.map((e) => e.name),
      isNot(contains('kidsProfile')),
    );
    final adapter = _FakeAdapter();
    final cache = PublicHttpCache(adapter: adapter);
    addTearDown(cache.dispose);
    final url = Uri.parse('https://catalog.example.com/api/items?page=1');

    final blocked = await cache.get(
      url,
      gate: const PublicHttpCacheGateContext(
        identityLoaded: false,
        isIncognito: false,
        adultToggle18: false,
        profileScope: 'profile-a',
      ),
    );
    expect(blocked.disposition, PublicHttpCacheDisposition.blocked);
    expect(blocked.block, PublicHttpCacheBlock.identityNotLoaded);

    final incognito = await cache.get(
      url,
      gate: const PublicHttpCacheGateContext(
        identityLoaded: true,
        isIncognito: true,
        adultToggle18: false,
        profileScope: 'profile-a',
      ),
    );
    expect(incognito.disposition, PublicHttpCacheDisposition.bypassed);
    expect(incognito.bypass, PublicHttpCacheBypass.incognito);

    final normal = await cache.get(
      url,
      gate: const PublicHttpCacheGateContext(
        identityLoaded: true,
        isIncognito: false,
        adultToggle18: false,
        profileScope: 'profile-a',
      ),
    );
    expect(normal.disposition, PublicHttpCacheDisposition.network);
    final hit = await cache.get(
      url,
      gate: const PublicHttpCacheGateContext(
        identityLoaded: true,
        isIncognito: false,
        adultToggle18: false,
        profileScope: 'profile-a',
      ),
    );
    expect(hit.fromCache, isTrue);
    expect(adapter.calls, 2);
  });
}
