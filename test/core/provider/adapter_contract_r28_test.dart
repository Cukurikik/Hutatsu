import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/provider/adapter_contract.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Gate per adapter for the uniform extension contract (audit R28).
///
/// Every ecosystem named in the queue — aniyomi/mihon/mangayomi/kotatsu/
/// lnreader/ireader/shosetsu/tsundoku/hayase/nuvio/seanime/stremio plus
/// ext A/B and the DEX gate — must either sit behind the same
/// BaseProvider contract (with ReadingProvider exactly where the kind
/// claims it) or be honestly catalog-only. Fixture-only: no extension
/// or content is downloaded or run here.
void main() {
  group('registry: every adapter behind one provider contract', () {
    // kind -> (provider file, provider class)
    const providers = <AdapterKind, (String, String)>{
      AdapterKind.aniyomi: (
        'lib/core/aniyomi/aniyomi_provider.dart',
        'AniyomiProvider',
      ),
      AdapterKind.mihon: ('lib/core/mihon/mihon_provider.dart', 'MihonProvider'),
      AdapterKind.mangayomi: (
        'lib/core/mangayomi/mangayomi_provider.dart',
        'MangayomiProvider',
      ),
      AdapterKind.kotatsu: (
        'lib/core/kotatsu/kotatsu_provider.dart',
        'KotatsuProvider',
      ),
      AdapterKind.lnreader: (
        'lib/core/lnreader/lnreader_provider.dart',
        'LnReaderProvider',
      ),
      AdapterKind.ireader: (
        'lib/core/ireader/ireader_provider.dart',
        'IReaderProvider',
      ),
      AdapterKind.shosetsu: (
        'lib/core/shosetsu/shosetsu_provider.dart',
        'ShosetsuProvider',
      ),
      AdapterKind.tsundoku: (
        'lib/core/tsundoku/tsundoku_provider.dart',
        'TsundokuProvider',
      ),
      AdapterKind.hayase: ('lib/core/hayase/hayase_provider.dart', 'HayaseProvider'),
      AdapterKind.nuvio: ('lib/core/nuvio/nuvio_provider.dart', 'NuvioProvider'),
      AdapterKind.seanime: (
        'lib/core/seanime/seanime_provider.dart',
        'SeanimeProvider',
      ),
      AdapterKind.stremio: (
        'lib/core/stremio/stremio_provider.dart',
        'StremioProvider',
      ),
      AdapterKind.cloudstream: (
        'lib/core/provider/cloudstream_source.dart',
        'CloudStreamProvider',
      ),
      AdapterKind.hutatsuJs: (
        'lib/core/provider/provider_manager.dart',
        'JsProvider',
      ),
    };

    test('registry covers every non-catalog kind, no more no less', () {
      final expected = AdapterKind.values
          .where((k) => !k.catalogOnly)
          .toSet();
      expect(providers.keys.toSet(), expected);
    });

    for (final entry in providers.entries) {
      test('${entry.key.name} implements BaseProvider'
          '${entry.key.reading ? ' + ReadingProvider' : ''}', () {
        final (path, cls) = entry.value;
        final src = File(path).readAsStringSync();
        final decl = RegExp(
          'class $cls implements ([^{]+)\\{',
        ).firstMatch(src);
        expect(decl, isNotNull, reason: '$cls declaration in $path');
        final interfaces = decl!.group(1)!;
        expect(interfaces, contains('BaseProvider'));
        expect(
          interfaces.contains('ReadingProvider'),
          entry.key.reading,
          reason: '${entry.key.name} reading claim vs $path',
        );
      });
    }

    test('ext A/B + dexgate are catalog-only, honestly no provider', () {
      for (final kind in [
        AdapterKind.hutatsuExtA,
        AdapterKind.hutatsuExtB,
        AdapterKind.dexgate,
      ]) {
        expect(kind.catalogOnly, isTrue);
        expect(kind.prefix, isNull);
        expect(providers.containsKey(kind), isFalse);
      }
      // Their gate surfaces exist and stay fail-closed enums.
      expect(
        File('lib/core/hutatsu_ext_a/hutatsu_ext_a_gate.dart')
            .readAsStringSync(),
        contains('enum HutatsuExtAGateDecision'),
      );
      expect(
        File('lib/core/hutatsu_ext_b/hutatsu_ext_b_gate.dart')
            .readAsStringSync(),
        contains('enum HutatsuExtBGateDecision'),
      );
      expect(
        File('lib/core/dexgate/dex_trust.dart').readAsStringSync(),
        contains('enum DexTrustReason'),
      );
    });
  });

  group('source-id routing table', () {
    test('every prefixed kind round-trips its own ids', () {
      for (final kind in AdapterKind.values) {
        final prefix = kind.prefix;
        if (prefix == null) continue;
        final id = kind == AdapterKind.stremio ? prefix : '${prefix}x1';
        expect(AdapterKind.ofSourceId(id), kind, reason: id);
      }
    });

    test('stremio is an exact id, unprefixed ids are Hutatsu JS', () {
      expect(AdapterKind.ofSourceId('stremio'), AdapterKind.stremio);
      expect(AdapterKind.ofSourceId('stremio:other'), AdapterKind.hutatsuJs);
      expect(AdapterKind.ofSourceId('some-js-source'), AdapterKind.hutatsuJs);
    });
  });

  group('coded error taxonomy', () {
    test('wire codes are stable and unique', () {
      final wires = AdapterErrorCode.values.map((c) => c.wire).toList();
      expect(wires.toSet().length, wires.length);
      expect(wires, everyElement(startsWith('adapter.')));
    });

    test('typed errors classify by type', () {
      expect(
        classifyAdapterError(
          const CloudflareRequiredException(WebUrl('https://example.invalid')),
        ),
        AdapterErrorCode.cloudflareBlocked,
      );
      expect(
        classifyAdapterError(TimeoutException('slow')),
        AdapterErrorCode.timeout,
      );
      expect(
        classifyAdapterError(UnsupportedError('no leaf')),
        AdapterErrorCode.unsupported,
      );
      expect(
        classifyAdapterError(
          const DexTrustRefused(DexTrustReason.hashMismatchPin),
        ),
        AdapterErrorCode.trustRejected,
      );
      expect(
        classifyAdapterError(NetworkException('x', statusCode: 429)),
        AdapterErrorCode.rateLimited,
      );
      expect(
        classifyAdapterError(NetworkException('x', statusCode: 403)),
        AdapterErrorCode.cloudflareBlocked,
      );
      expect(
        classifyAdapterError(NetworkException('x', statusCode: 500)),
        AdapterErrorCode.network,
      );
      expect(
        classifyAdapterError(const FormatException('bad json')),
        AdapterErrorCode.parse,
      );
      expect(
        classifyAdapterError(StateError('Provider not loaded: ani:1')),
        AdapterErrorCode.notLoaded,
      );
      expect(
        classifyAdapterError(const SocketException('Failed host lookup')),
        AdapterErrorCode.offline,
      );
    });

    test('wrapped/string errors keep health precedence: timeout > blocked',
        () {
      expect(
        classifyAdapterError(ProviderException('request timed out')),
        AdapterErrorCode.timeout,
      );
      expect(
        classifyAdapterError(ProviderException('cloudflare challenge')),
        AdapterErrorCode.cloudflareBlocked,
      );
      // Native CloudStream error strings arrive bare.
      expect(classifyAdapterError('deadline exceeded'), AdapterErrorCode.timeout);
      expect(classifyAdapterError('403 forbidden'), AdapterErrorCode.cloudflareBlocked);
      expect(
        classifyAdapterError('native boom'),
        AdapterErrorCode.providerFailure,
      );
      expect(
        classifyAdapterError(ProviderException('boom')),
        AdapterErrorCode.providerFailure,
      );
      expect(classifyAdapterError(Object()), AdapterErrorCode.unknown);
    });
  });

  group('guardAdapterCall', () {
    test('success passes through for every adapter kind', () async {
      for (final kind in AdapterKind.values.where((k) => !k.catalogOnly)) {
        final v = await guardAdapterCall(
          kind: kind,
          operation: 'search',
          call: () async => kind.name,
        );
        expect(v, kind.name);
      }
    });

    test('failure leaves coded, with kind + cause, as a StateError',
        () async {
      final cause = ProviderException('boom');
      await expectLater(
        guardAdapterCall<int>(
          kind: AdapterKind.kotatsu,
          operation: 'search',
          call: () async => throw cause,
        ),
        throwsA(
          isA<AdapterException>()
              .having((e) => e.kind, 'kind', AdapterKind.kotatsu)
              .having((e) => e.code, 'code', AdapterErrorCode.providerFailure)
              .having((e) => e.cause, 'cause', same(cause))
              .having((e) => e, 'is StateError', isA<StateError>()),
        ),
      );
    });

    test('Cloudflare passes through unwrapped for the solve UI', () async {
      const cf = CloudflareRequiredException(
        WebUrl('https://example.invalid'),
      );
      await expectLater(
        guardAdapterCall<int>(
          kind: AdapterKind.aniyomi,
          operation: 'search',
          call: () async => throw cf,
        ),
        throwsA(same(cf)),
      );
    });

    test('already-coded errors are not re-wrapped', () async {
      final coded = AdapterException(
        kind: AdapterKind.mihon,
        code: AdapterErrorCode.notLoaded,
        operation: 'resolve',
        message: 'Provider not loaded: mihon:9',
      );
      await expectLater(
        guardAdapterCall<int>(
          kind: AdapterKind.mihon,
          operation: 'search',
          call: () async => throw coded,
        ),
        throwsA(same(coded)),
      );
    });
  });

  group('DEX loaders: one hash/signature pattern', () {
    test('every Dex/PathClassLoader construction is verify-gated', () {
      final root = Directory('android/app/src/main/kotlin');
      final construction = RegExp(
        r'(DexClassLoader|PathClassLoader|DexFile)\s*\(',
      );
      var constructions = 0;
      final offenders = <String>[];
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.kt')) continue;
        final lines = entity.readAsLinesSync();
        int? firstVerify;
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].contains('DexTrustMirror.verify(')) {
            firstVerify ??= i;
          }
        }
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.startsWith('//') ||
              line.startsWith('*') ||
              line.startsWith('/*') ||
              line.startsWith('import ')) {
            continue;
          }
          // Subclass super-call (KotatsuPluginClassLoader : DexClassLoader)
          // is not a load site; its construction site is checked instead.
          if (line.startsWith(') : DexClassLoader(')) continue;
          if (!construction.hasMatch(line)) continue;
          constructions++;
          if (firstVerify == null || firstVerify > i) {
            offenders.add('${entity.path}:${i + 1}: $line');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
      // Ratchet: the known loader sites (aniyomi/mihon/kotatsu/ireader/
      // tsundoku/echo/hutatsu-ext + cloudstream x2 + kotatsu DexFile).
      expect(constructions, greaterThanOrEqualTo(9));
    });

    test('DEX-loading kinds are exactly the verify-gated ecosystems', () {
      final dexKinds = AdapterKind.values
          .where((k) => k.loadsDex)
          .map((k) => k.name)
          .toSet();
      expect(dexKinds, {
        'aniyomi',
        'mihon',
        'kotatsu',
        'ireader',
        'tsundoku',
        'cloudstream',
      });
    });
  });
}
