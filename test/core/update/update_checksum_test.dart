// AY4: update APK checksum verification. The GitHub release asset
// `digest` (sha256:<hex>) is parsed by pickApk and verified fail-closed
// in downloadApk before the installer sees the file. Releases without a
// digest keep the size-only guard (no breakage of older releases).
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/update_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _BytesAdapter implements HttpClientAdapter {
  _BytesAdapter(this.bytes);
  final List<int> bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentLengthHeader: ['${bytes.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final tempDir = Directory.systemTemp.createTempSync('hutatsu_update_test');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => tempDir.path,
  );

  group('parseAssetDigest', () {
    test('accepts sha256:<64 hex>, normalises case', () {
      final hex = 'AB' * 32;
      expect(UpdateService.parseAssetDigest('sha256:$hex'), hex.toLowerCase());
    });

    test('rejects absent or malformed digests', () {
      expect(UpdateService.parseAssetDigest(null), isNull);
      expect(UpdateService.parseAssetDigest(''), isNull);
      expect(UpdateService.parseAssetDigest('md5:${'a' * 32}'), isNull);
      expect(UpdateService.parseAssetDigest('sha256:xyz'), isNull);
      expect(UpdateService.parseAssetDigest(42), isNull);
    });
  });

  test('pickApk carries the asset digest through', () {
    final svc = UpdateService();
    final hex = 'cd' * 32;
    final picked = svc.pickApk([
      {
        'name': 'hutatsu-universal.apk',
        'browser_download_url': 'https://example.invalid/u.apk',
        'size': 123,
        'digest': 'sha256:$hex',
      },
    ], const []);
    expect(picked, isNotNull);
    expect(picked!.$4, hex);
  });

  group('downloadApk checksum guard', () {
    final payload = List<int>.generate(4096, (i) => i % 251);
    late UpdateService svc;

    setUp(() {
      final dio = Dio()..httpClientAdapter = _BytesAdapter(payload);
      svc = UpdateService(dio: dio);
    });

    test('matching digest downloads fine', () async {
      final file = await svc.downloadApk(
        const WebUrl('https://example.invalid/u.apk'),
        expectedSize: payload.length,
        expectedSha256: sha256.convert(payload).toString(),
      );
      expect(await file.length(), payload.length);
      await file.delete();
    });

    test('mismatched digest fails closed and deletes the file', () async {
      await expectLater(
        svc.downloadApk(
          const WebUrl('https://example.invalid/u.apk'),
          expectedSize: payload.length,
          expectedSha256: '00' * 32,
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('no digest keeps the size-only guard', () async {
      final file = await svc.downloadApk(
        const WebUrl('https://example.invalid/u.apk'),
        expectedSize: payload.length,
      );
      expect(await file.length(), payload.length);
      await file.delete();
    });
  });
}
