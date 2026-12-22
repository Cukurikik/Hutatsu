import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_provider.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/ireader/ireader_provider.dart';
import 'package:hutatsu/core/ireader/ireader_source_info.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_provider.dart';
import 'package:hutatsu/core/kotatsu/kotatsu_source_info.dart';
import 'package:hutatsu/core/mihon/mihon_provider.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/mihon/mihon_source_info.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_provider.dart';
import 'package:hutatsu/core/tsundoku/tsundoku_source_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus74 RB2 jarum74: cabang e.message Cloudflare di lima
// provider verbatim hanya cek isNotEmpty (jarum73 reviewer
// item5). Pesan native cf.url ekstensi/native-controlled
// tidak boleh jadi WebUrl solve apa adanya; buruk fail-closed
// ke fallback baseUrl ter-guard, challenge valid+query sah.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('siklus74_rb2_');
    Hive.init(dir.path);
  });

  const base = 'https://example.com';

  final providers = <String, (String, Future<Object?> Function())>{
    'aniyomi': (
      'hutatsu/aniyomi',
      () => AniyomiProvider(
            platform: const PlatformInfo.android(),
            info: const AniyomiSourceInfo(
              id: EntityNumericId(7),
              name: 'Sumber',
              lang: 'en',
              baseUrl: BaseUrl(base),
              pkg: 'x.y.z',
              nsfw: false,
            ),
          ).popular(),
    ),
    'mihon': (
      'hutatsu/mihon',
      () => MihonProvider(
            info: const MihonSourceInfo(
              id: EntityNumericId(7),
              name: 'Sumber',
              lang: 'en',
              baseUrl: BaseUrl(base),
              pkg: 'x.y.z',
              nsfw: false,
            ),
          ).popular(),
    ),
    'kotatsu': (
      'hutatsu/kotatsu',
      () => KotatsuProvider(
            info: const KotatsuSourceInfo(
              artifactKey: 'tag@x.y.z',
              runtimeKey: 'SRC',
              name: 'Sumber',
              lang: 'en',
              baseUrl: BaseUrl(base),
              pkg: 'x.y.z',
              nsfw: false,
            ),
          ).popular(),
    ),
    'ireader': (
      'hutatsu/ireader',
      () => IReaderProvider(
            info: const IReaderSourceInfo(
              id: EntityNumericId(7),
              name: 'Sumber',
              lang: 'en',
              baseUrl: BaseUrl(base),
              pkg: 'x.y.z',
              nsfw: false,
            ),
          ).popular(),
    ),
    'tsundoku': (
      'hutatsu/tsundoku',
      () => TsundokuProvider(
            info: const TsundokuSourceInfo(
              id: EntityNumericId(7),
              name: 'Sumber',
              lang: 'en',
              baseUrl: BaseUrl(base),
              pkg: 'x.y.z',
              nsfw: false,
            ),
          ).popular(),
    ),
  };

  void mockCf(String channel, String message) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(channel), (call) async {
      throw PlatformException(code: 'CLOUDFLARE', message: message);
    });
  }

  tearDown(() {
    for (final (channel, _) in providers.values) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(channel), null);
    }
  });

  const bad = <String>[
    'javascript:alert(1)',
    'file:///etc/passwd',
    'data:text/html,<script>1</script>',
    'intent://example.com/#Intent;scheme=https;end',
    'https://user:pass@example.com/challenge',
    'https://example.com/challenge#frag',
    'https://example.com/\nSet-Cookie: x',
    'https://example..com/challenge',
    'https://example.com:99999/challenge',
    '//example.com/challenge',
    'not a url',
    r'https://example.com\@evil.example/challenge',
  ];

  for (final entry in providers.entries) {
    test('siklus74 ${entry.key} e.message buruk -> fallback basis',
        () async {
      final (channel, run) = entry.value;
      for (final message in bad) {
        mockCf(channel, message);
        await expectLater(
          run(),
          throwsA(isA<CloudflareRequiredException>()
              .having((e) => e.url, 'url', base)),
          reason: '${entry.key} message=$message',
        );
      }
    });
  }

  test('siklus74 pin valid: challenge path+query dipertahankan 5 provider',
      () async {
    const challenge = 'https://example.com/cdn-cgi/challenge?x=1&y=2';
    for (final entry in providers.entries) {
      final (channel, run) = entry.value;
      mockCf(channel, challenge);
      await expectLater(
        run(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', challenge)),
        reason: entry.key,
      );
      mockCf(channel, '');
      await expectLater(
        run(),
        throwsA(isA<CloudflareRequiredException>()
            .having((e) => e.url, 'url', base)),
        reason: '${entry.key} kosong -> basis',
      );
    }
  });
}
