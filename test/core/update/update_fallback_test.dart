import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/update/update_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Fake network: answers by URL, records every URL asked.
class _Fake implements HttpClientAdapter {
  _Fake(this.routes);
  final Map<String, Object> routes; // url prefix -> json body, or int status
  final asked = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    final url = o.uri.toString();
    asked.add(url);
    for (final e in routes.entries) {
      if (!url.startsWith(e.key)) continue;
      final v = e.value;
      if (v is int) return ResponseBody.fromString('{}', v);
      return ResponseBody.fromString(
        jsonEncode(v),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    throw DioException(
      requestOptions: o,
      type: DioExceptionType.connectionError,
    );
  }

  @override
  void close({bool force = false}) {}
}

UpdateService _svc(_Fake f) => UpdateService(dio: Dio()..httpClientAdapter = f);

const _gh = 'https://api.github.com/';
const _cb = 'https://codeberg.org/api/v1/';

void main() {
  const latest = {'tag_name': 'v2.0.0'};

  test('GitHub answers -> Codeberg is never asked', () async {
    final f = _Fake({
      _gh: latest,
      _cb: {'tag_name': 'v1.0.0'},
    });
    final r = await _svc(
      f,
    ).getFirst<Map<String, dynamic>>([WebUrl('${_gh}latest'), WebUrl('${_cb}latest')]);
    expect(r!['tag_name'], 'v2.0.0');
    expect(f.asked, ['${_gh}latest']);
  });

  test('GitHub unreachable -> falls back to Codeberg', () async {
    final f = _Fake({_cb: latest}); // GitHub = connection error
    final r = await _svc(
      f,
    ).getFirst<Map<String, dynamic>>([WebUrl('${_gh}latest'), WebUrl('${_cb}latest')]);
    expect(r!['tag_name'], 'v2.0.0');
    expect(f.asked.length, 2);
  });

  test('GitHub 404/403 (account gone) -> falls back to Codeberg', () async {
    for (final code in [404, 403, 500]) {
      final f = _Fake({_gh: code, _cb: latest});
      final r = await _svc(
        f,
      ).getFirst<Map<String, dynamic>>([WebUrl('${_gh}latest'), WebUrl('${_cb}latest')]);
      expect(r!['tag_name'], 'v2.0.0', reason: 'status $code');
    }
  });

  test('both down -> throws (checkForUpdate turns that into null)', () async {
    final f = _Fake({});
    expect(
      _svc(f).getFirst<Map<String, dynamic>>([WebUrl('${_gh}x'), WebUrl('${_cb}x')]),
      throwsA(isA<DioException>()),
    );
  });

  test('Codeberg list endpoint returns a List', () async {
    final f = _Fake({
      _cb: [latest],
    });
    final r = await _svc(
      f,
    ).getFirst<List<dynamic>>([WebUrl('${_gh}l'), WebUrl('${_cb}l?limit=10')]);
    expect(r, hasLength(1));
  });

  test('Codeberg release JSON -> right APK picked for the device', () {
    // Shape copied from a real Forgejo response (codeberg.org).
    final assets = [
      for (final n in [
        'app-armeabi-v7a-release.apk',
        'app-arm64-v8a-release.apk',
        'app-x86_64-release.apk',
      ])
        {
          'name': n,
          'size': 1234,
          'type': 'attachment',
          'browser_download_url':
              'https://codeberg.org/VIP-Potato/Hutatsu/releases/download/v1.9.3/$n',
        },
    ];
    final svc = UpdateService();
    final arm = svc.pickApk(assets, ['arm64-v8a', 'armeabi-v7a']);
    expect(arm!.$1, contains('arm64-v8a'));
    expect(arm.$2, startsWith('https://codeberg.org/'));
    expect(arm.$3, 1234);
    // Unknown device ABI: arm64-v8a split is the fallback.
    expect(svc.pickApk(assets, const [])!.$1, contains('arm64-v8a'));
  });
}
