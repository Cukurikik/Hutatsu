import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

import 'fixture.dart';

// Regresi re-review final: M2 Uri manifest/target tidak snapshot,
// M3 path senyawa terbalik, L1 noncharacter/specials, L2
// confusable matematis/circled/diakritik/small caps + nama
// orang Resmi* jinak. Domain .example saja.

/// Uri jahat: mengaku [good] sampai [flipped] dinyalakan, lalu
/// host/toString berbalik ke [evil]. [raw] memaksa toString
/// bentuk non-roundtrip (mis. host huruf besar).
class _EvilUri implements Uri {
  _EvilUri(String good, String evil, {this.raw})
      : _good = Uri.parse(good),
        _evil = Uri.parse(evil);

  final Uri _good;
  final Uri _evil;
  final String? raw;
  bool flipped = false;

  Uri get _current => flipped ? _evil : _good;

  @override
  String get scheme => _current.scheme;
  @override
  String get host => _current.host;
  @override
  String get userInfo => _current.userInfo;
  @override
  String get fragment => _current.fragment;
  @override
  bool get hasFragment => _current.hasFragment;
  @override
  bool get hasPort => _current.hasPort;
  @override
  String get path => _current.path;
  @override
  List<String> get pathSegments => _current.pathSegments;
  @override
  bool get hasQuery => _current.hasQuery;
  @override
  String get query => _current.query;
  @override
  Map<String, String> get queryParameters => _current.queryParameters;
  @override
  Map<String, List<String>> get queryParametersAll =>
      _current.queryParametersAll;
  @override
  bool get hasAuthority => _current.hasAuthority;
  @override
  bool get isAbsolute => _current.isAbsolute;
  @override
  String get origin => _current.origin;
  @override
  int get port => _current.port;
  @override
  String get authority => _current.authority;

  @override
  String toString() => raw ?? _current.toString();

  @override
  bool operator ==(Object other) =>
      other is Uri && toString() == other.toString();

  @override
  int get hashCode => toString().hashCode;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

HutatsuExtPluginManifest manifestWithUris({
  Uri? baseUrl,
  Uri? entryUrl,
  Uri? artifactUrl,
}) {
  final base = manifest();
  return HutatsuExtPluginManifest(
    schemaVersion: base.schemaVersion,
    kind: base.kind,
    id: base.id,
    name: base.name,
    author: base.author,
    version: base.version,
    minAppVersion: base.minAppVersion,
    site: HutatsuExtPluginSite(
      siteId: base.site.siteId,
      baseUrls: <Uri>[baseUrl ?? base.site.baseUrls.first],
      embedHosts: base.site.embedHosts,
      language: base.site.language,
      category: base.site.category,
      mechanism: base.site.mechanism,
      subtitleMode: base.site.subtitleMode,
    ),
    capabilities: base.capabilities,
    entryUrl: entryUrl ?? base.entryUrl,
    artifactUrl: artifactUrl ?? base.artifactUrl,
    sha256: base.sha256,
    nsfw: base.nsfw,
  );
}

HutatsuExtPluginHooks catalogHooks(
        List<HutatsuExtPluginItem> Function() items) =>
    HutatsuExtPluginHooks(
      catalog: (_) => items(),
      search: (_) => <HutatsuExtPluginItem>[],
      detail: (_) => null,
      episodes: (_) => <HutatsuExtPluginEpisode>[],
      sources: (_) => <HutatsuExtPluginSourceItem>[],
      subtitles: (_) => <HutatsuExtPluginSubtitle>[],
    );

HutatsuExtPluginRegistry installActivate(
  HutatsuExtPluginManifest m,
  HutatsuExtPluginHooks hooks,
) {
  final registry = HutatsuExtPluginRegistry();
  expect(
    registry
        .install(
          manifest: m,
          hooks: hooks,
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          artifactBytes: fixtureArtifactBytes,
        )
        .ok,
    isTrue,
  );
  expect(
    registry
        .activate(
          pluginId: m.id,
          context: context(),
          consent: consent(m),
          artifactBytes: fixtureArtifactBytes,
        )
        .ok,
    isTrue,
  );
  return registry;
}

void main() {
  group('M2 snapshot Uri manifest', () {
    test('baseUrl berbalik evil sesudah activate tidak memperluas host',
        () async {
      final evilBase =
          _EvilUri('https://film.example/', 'https://evil.example/');
      final m = manifestWithUris(baseUrl: evilBase);
      var itemUrl = Uri.parse('https://evil.example/detail/1');
      final registry = installActivate(
        m,
        catalogHooks(() => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(title: 'Judul', url: itemUrl),
            ]),
      );
      // Host manifest berbalik sesudah activate: snapshot registry
      // tetap film.example, item evil.example wajib ditolak.
      evilBase.flipped = true;
      final evilResult = await registry.dispatchCatalog(context(), page: 1);
      expect(evilResult.hasValue, isFalse);
      expect(
        evilResult.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.invalidOutput,
      );
      // Item se-host snapshot tetap diterima.
      itemUrl = Uri.parse('https://film.example/detail/1');
      final goodResult = await registry.dispatchCatalog(context(), page: 1);
      expect(goodResult.hasValue, isTrue);
      expect(goodResult.value!.single.url.host, 'film.example');
    });

    test('entry/artifact berbalik sesudah activate tidak mengubah consent',
        () async {
      final evilEntry = _EvilUri(
        'https://plugins.example/contoh-film/entry.json',
        'https://evil.example/entry.json',
      );
      final evilArtifact = _EvilUri(
        'https://plugins.example/contoh-film/artifact.zip',
        'https://evil.example/artifact.zip',
      );
      final m =
          manifestWithUris(entryUrl: evilEntry, artifactUrl: evilArtifact);
      final registry = installActivate(
        m,
        catalogHooks(() => <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                title: 'Judul',
                url: Uri.parse('https://film.example/detail/1'),
              ),
            ]),
      );
      evilEntry.flipped = true;
      evilArtifact.flipped = true;
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isTrue);
    });

    test('Uri manifest non-roundtrip ditolak install dan sideload', () {
      final rawBase = _EvilUri(
        'https://film.example/',
        'https://evil.example/',
        raw: 'https://FILM.example/',
      );
      final registry = HutatsuExtPluginRegistry();
      final installResult = registry.install(
        manifest: manifestWithUris(baseUrl: rawBase),
        hooks: catalogHooks(() => <HutatsuExtPluginItem>[]),
        context: context(),
        source: HutatsuExtPluginSource.officialIndex,
        artifactBytes: fixtureArtifactBytes,
      );
      expect(installResult.ok, isFalse);
      expect(installResult.reject, HutatsuExtPluginRegistryReject.gateDenied);
      expect(registry.installedCount, 0);

      final rawEntry = _EvilUri(
        'https://plugins.example/contoh-film/entry.json',
        'https://evil.example/entry.json',
        raw: 'https://PLUGINS.example/contoh-film/entry.json',
      );
      final m = manifestWithUris(entryUrl: rawEntry);
      final sideloadResult = registry.sideload(
        manifest: m,
        hooks: catalogHooks(() => <HutatsuExtPluginItem>[]),
        context: context(),
        consent: consent(m, sideloadWarning: true, hashAck: true),
        artifactBytes: fixtureArtifactBytes,
      );
      expect(sideloadResult.ok, isFalse);
      expect(registry.installedCount, 0);

      final rawArtifact = _EvilUri(
        'https://plugins.example/contoh-film/artifact.zip',
        'https://evil.example/artifact.zip',
        raw: 'https://PLUGINS.example/contoh-film/artifact.zip',
      );
      final artifactResult = registry.install(
        manifest: manifestWithUris(artifactUrl: rawArtifact),
        hooks: catalogHooks(() => <HutatsuExtPluginItem>[]),
        context: context(),
        source: HutatsuExtPluginSource.officialIndex,
        artifactBytes: fixtureArtifactBytes,
      );
      expect(artifactResult.ok, isFalse);
      expect(registry.installedCount, 0);
    });

    test('target dispatch di-snapshot: hook menerima Uri polos yang sama',
        () async {
      final m = manifest(capabilities: const <String>['detail']);
      final evilTarget = _EvilUri(
        'https://film.example/detail/1',
        'https://evil.example/detail/1',
      );
      Uri? captured;
      final registry = installActivate(
        m,
        HutatsuExtPluginHooks(
          detail: (input) {
            captured = input.url;
            // Balik sesudah gate: input snapshot tidak ikut berubah.
            evilTarget.flipped = true;
            return HutatsuExtPluginDetail(
              title: 'Detail',
              url: Uri.parse('https://film.example/detail/1'),
            );
          },
        ),
      );
      final result =
          await registry.dispatchDetail(context(), url: evilTarget);
      expect(result.hasValue, isTrue);
      expect(captured!.host, 'film.example');
      expect(captured, isNot(same(evilTarget)));
    });

    test('target evil/non-roundtrip tidak sampai hook', () async {
      final m = manifest(capabilities: const <String>['detail']);
      var hookCalls = 0;
      final registry = installActivate(
        m,
        HutatsuExtPluginHooks(
          detail: (input) {
            hookCalls++;
            return HutatsuExtPluginDetail(
              title: 'Detail',
              url: Uri.parse('https://film.example/detail/1'),
            );
          },
        ),
      );
      final flipped = _EvilUri(
        'https://film.example/detail/1',
        'https://evil.example/detail/1',
      )..flipped = true;
      final evilResult =
          await registry.dispatchDetail(context(), url: flipped);
      expect(evilResult.hasValue, isFalse);
      expect(hookCalls, 0);

      final raw = _EvilUri(
        'https://film.example/detail/1',
        'https://evil.example/detail/1',
        raw: 'https://FILM.example/detail/1',
      );
      final rawResult = await registry.dispatchDetail(context(), url: raw);
      expect(rawResult.hasValue, isFalse);
      expect(hookCalls, 0);
    });
  });

  group('M3 path senyawa terbalik', () {
    test('cookie-session/reset-pass/pass-reset/cookie-jar ditolak', () {
      for (final segment in <String>[
        'cookie-session',
        'reset-pass',
        'pass-reset',
        'cookie-jar',
        'cookie-session.json',
        'cookiesession',
        'resetpass',
        'passreset',
        'cookiejar',
        'user-auth',
        'auth-callback',
        'my-cookie',
        'cookieSession',
        'resetPass',
      ]) {
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/$segment/')),
          HutatsuExtPluginUrlProblem.credentialPath,
          reason: segment,
        );
      }
    });

    test('nama jinak tetap sah di path', () {
      for (final segment in <String>[
        'author',
        'author-page',
        'compass',
        'compass-rose',
        'passport',
        'passport-photo',
        'monkey',
        'monkey-business',
        'tokenizer',
        'tokenizer-tool',
        'secretary',
        'secretary-general',
        'secret-invasion',
        'secret.invasion',
      ]) {
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/$segment/')),
          isNull,
          reason: segment,
        );
      }
    });
  });

  group('L1 noncharacter dan specials', () {
    test('noncharacter semua plane + specials + hieroglyph ditolak', () {
      final chars = <String>[
        '\uFFFE',
        '\uFFFF',
        '\u{1FFFE}',
        '\u{1FFFF}',
        '\u{2FFFE}',
        '\u{10FFFF}',
        '\uFDD0',
        '\uFDEF',
        '\u{13430}',
        '\u{13434}',
        '\u{13438}',
        for (var cp = 0xfff0; cp <= 0xfff8; cp++)
          String.fromCharCode(cp),
      ];
      for (final char in chars) {
        expect(
          hutatsuExtPluginTextClean('Film${char}Contoh'),
          isFalse,
          reason: char.runes.toString(),
        );
      }
      expect(hutatsuExtPluginTextClean('Film Contoh'), isTrue);
      // Replacement character terlihat, tetap sah.
      expect(hutatsuExtPluginTextClean('Film\uFFFDContoh'), isTrue);
    });

    test('noncharacter di nama manifest ditolak, penyamaran klaim resmi',
        () {
      final badName = manifestJson()..['name'] = 'Film\uFFFEContoh';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(badName)), isNull);
      final disguised = manifestJson()..['name'] = 'Off\uFFFEicial Film';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(disguised)), isNull);
      final hieroglyph = manifestJson()
        ..['name'] = 'Off\u{13430}icial Film';
      expect(
          tryParseHutatsuExtPluginManifest(jsonEncode(hieroglyph)), isNull);
    });
  });

  group('L2 confusable klaim resmi', () {
    HutatsuExtPluginManifestReject? rejectOf(Map<String, Object?> json) {
      try {
        parseHutatsuExtPluginManifest(jsonEncode(json));
        return null;
      } on HutatsuExtPluginManifestException catch (e) {
        return e.reason;
      }
    }

    test('matematis/circled/diakritik/small caps official ditolak', () {
      for (final name in <String>[
        // Mathematical bold Official.
        '\u{1D40E}\u{1D41F}\u{1D41F}\u{1D422}\u{1D41C}\u{1D422}'
            '\u{1D41A}\u{1D425} Film',
        // Mathematical sans bold Resmi.
        '\u{1D5E5}\u{1D5F2}\u{1D600}\u{1D5FA}\u{1D5F6} Film',
        // Circled Official.
        '\u24C4\u24D5\u24D5\u24D8\u24D2\u24D8\u24D0\u24DB Film',
        // Parenthesized official.
        '\u24AA\u24A1\u24A1\u24A4\u249E\u24A4\u249C\u24A7 Film',
        // Squared OFFICIAL.
        '\u{1F13E}\u{1F135}\u{1F135}\u{1F138}\u{1F132}\u{1F138}'
            '\u{1F130}\u{1F13B} Film',
        // Regional indicator RESMI.
        '\u{1F1F7}\u{1F1EA}\u{1F1F8}\u{1F1F2}\u{1F1EE} Film',
        // Script Official.
        '\u{1D4AA}\u{1D4BB}\u{1D4BB}\u{1D4BE}\u{1D4B8}\u{1D4BE}'
            '\u{1D4B6}\u{1D4C1} Film',
        // Fraktur Official.
        '\u{1D512}\u{1D523}\u{1D523}\u{1D526}\u{1D520}\u{1D526}'
            '\u{1D51E}\u{1D529} Film',
        // Diakritik precomposed dan terurai.
        '\u00D3fficial Film',
        'Off\u00EFcial Film',
        'R\u00E8smi Film',
        'Hut\u00E4tsu Film',
        'O\u0301fficial Film',
        'Offi\u0308cial Film',
        '\u1E5Aesmi Film',
        'Re\u1E63mi Film',
        // Small caps official dan resmi.
        '\u1D0F\uA730\uA730\u026A\u1D04\u026A\u1D00\u029F Film',
        '\u0280\u1D07\uA731\u1D0D\u026A Film',
        // Ligatur ffi.
        'O\uFB03cial Film',
      ]) {
        final json = manifestJson()..['name'] = name;
        expect(
          rejectOf(json),
          HutatsuExtPluginManifestReject.officialClaim,
          reason: name,
        );
      }
    });

    test('nama orang Resmi* dan Unofficial tetap sah', () {
      for (final author in <String>[
        'Resmiati',
        'Resmiyanti',
        'Resmiana',
        'Resmiyati',
        'Resm\u00EDati',
      ]) {
        final json = manifestJson()..['author'] = author;
        expect(
          tryParseHutatsuExtPluginManifest(jsonEncode(json)),
          isNotNull,
          reason: author,
        );
      }
      final resmiatiName = manifestJson()..['name'] = 'Resmiati Film';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(resmiatiName)),
          isNotNull);
      final unofficial = manifestJson()..['name'] = 'Unofficial Film';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(unofficial)),
          isNotNull);
      final unofficialPlugin = manifestJson()
        ..['name'] = 'UnofficialPlugin Film';
      expect(
          tryParseHutatsuExtPluginManifest(jsonEncode(unofficialPlugin)),
          isNotNull);
    });

    test('Resmi utuh dan senyawanya tetap klaim', () {
      for (final name in <String>[
        'Resmi Film',
        'PluginResmi',
        'ResmiPlugin Film',
        'resmiplugin Film',
        'Official Film',
      ]) {
        final json = manifestJson()..['name'] = name;
        expect(
          rejectOf(json),
          HutatsuExtPluginManifestReject.officialClaim,
          reason: name,
        );
      }
      expect(
        tryParseHutatsuExtPluginManifest(manifestText(id: 'pluginresmi')),
        isNull,
      );
    });
  });
}
