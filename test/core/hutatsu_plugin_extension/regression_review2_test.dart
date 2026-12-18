import 'dart:collection';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

import 'fixture.dart';

// Regresi re-review: M2 snapshot output menyeluruh, M3 kredensial
// residual, M4 generation per entry, L1 invisible residual,
// L2 klaim resmi compound/fullwidth. Domain .example saja.

HutatsuExtPluginRegistry activeRegistry(
  HutatsuExtPluginHooks pluginHooks, {
  HutatsuExtPluginManifest? m,
}) {
  final manifestValue = m ?? manifest();
  final registry = HutatsuExtPluginRegistry();
  expect(
    registry
        .install(
          manifest: manifestValue,
          hooks: pluginHooks,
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
          pluginId: manifestValue.id,
          context: context(),
          consent: consent(manifestValue),
          artifactBytes: fixtureArtifactBytes,
        )
        .ok,
    isTrue,
  );
  return registry;
}

/// Item subclass: getter sah pada bacaan pertama, jahat sesudahnya.
class _EvilItem extends HutatsuExtPluginItem {
  _EvilItem()
      : super(
          title: 'Judul Bagus',
          url: Uri.parse('https://film.example/detail/1'),
        );

  var _titleReads = 0;
  var _urlReads = 0;
  var _nsfwReads = 0;

  @override
  String get title => ++_titleReads == 1 ? 'Judul Bagus' : 'Jahat\u202e';

  @override
  Uri get url => ++_urlReads == 1
      ? Uri.parse('https://film.example/detail/1')
      : Uri.parse('https://film.example/detail/1?token=jahat');

  @override
  bool get nsfw => ++_nsfwReads > 1;
}

class _EvilDetail extends HutatsuExtPluginDetail {
  _EvilDetail()
      : super(
          title: 'Detail Bagus',
          url: Uri.parse('https://film.example/detail/1'),
        );

  var _reads = 0;

  @override
  String get title => ++_reads == 1 ? 'Detail Bagus' : 'Jahat\u202e';

  @override
  Uri get url => Uri.parse('https://film.example/detail/1');

  @override
  bool get nsfw => true;

  @override
  List<String> get genres => <String>['Drama'];
}

class _EvilEpisode extends HutatsuExtPluginEpisode {
  _EvilEpisode()
      : super(
          title: 'Episode Bagus',
          url: Uri.parse('https://film.example/watch/1'),
        );

  var _reads = 0;

  @override
  String get title => ++_reads == 1 ? 'Episode Bagus' : 'Jahat\u202e';

  @override
  bool get nsfw => true;
}

class _EvilSource extends HutatsuExtPluginSourceItem {
  _EvilSource()
      : super(
          label: 'Server Bagus',
          url: Uri.parse('https://embed.example/play/1'),
          kind: HutatsuExtPluginSourceKind.embed,
        );

  var _reads = 0;

  @override
  String get label => ++_reads == 1 ? 'Server Bagus' : 'Jahat\u202e';

  @override
  bool get nsfw => true;
}

class _EvilSubtitle extends HutatsuExtPluginSubtitle {
  _EvilSubtitle()
      : super(
          label: 'Indonesia',
          language: 'id',
          url: Uri.parse('https://film.example/sub/1.vtt'),
        );

  var _reads = 0;

  @override
  String get label => ++_reads == 1 ? 'Indonesia' : 'Jahat\u202e';

  @override
  String get language => 'id';
}

/// List berbohong: length 1, iterator menghasilkan [total] elemen.
class _LyingList<T> extends ListBase<T> {
  _LyingList(this._make, this.total);

  final T Function(int index) _make;
  final int total;
  var yielded = 0;

  @override
  int get length => 1;

  @override
  set length(int newLength) => throw UnsupportedError('tetap');

  @override
  T operator [](int index) => _make(index);

  @override
  void operator []=(int index, T value) =>
      throw UnsupportedError('tetap');

  @override
  Iterator<T> get iterator => _iterate().iterator;

  Iterable<T> _iterate() sync* {
    for (var i = 0; i < total; i++) {
      yielded++;
      yield _make(i);
    }
  }
}

/// List yang iteratornya melempar di tengah iterasi.
class _ThrowingList<T> extends ListBase<T> {
  _ThrowingList(this._first);

  final T _first;

  @override
  int get length => 2;

  @override
  set length(int newLength) => throw UnsupportedError('tetap');

  @override
  T operator [](int index) => _first;

  @override
  void operator []=(int index, T value) =>
      throw UnsupportedError('tetap');

  @override
  Iterator<T> get iterator => _iterate().iterator;

  Iterable<T> _iterate() sync* {
    yield _first;
    throw StateError('iterator jahat');
  }
}

/// Item yang getter judulnya menjalankan callback (side-effect
/// deactivate+reactivate selama validasi).
class _CallbackItem extends HutatsuExtPluginItem {
  _CallbackItem(this._onTitle)
      : super(
          title: 'Judul Bagus',
          url: Uri.parse('https://film.example/detail/1'),
        );

  final void Function() _onTitle;

  @override
  String get title {
    _onTitle();
    return 'Judul Bagus';
  }
}

void main() {
  group('M2 snapshot output menyeluruh', () {
    test('subclass item berubah sesudah validasi tidak ikut hasil',
        () async {
      final evil = _EvilItem();
      final registry = activeRegistry(
        HutatsuExtPluginHooks(
          catalog: (_) => <HutatsuExtPluginItem>[evil],
          search: (_) => <HutatsuExtPluginItem>[],
          detail: (_) => null,
          episodes: (_) => <HutatsuExtPluginEpisode>[],
          sources: (_) => <HutatsuExtPluginSourceItem>[],
          subtitles: (_) => <HutatsuExtPluginSubtitle>[],
        ),
      );
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isTrue);
      final item = result.value!.single;
      // Bacaan berulang hasil snapshot tetap nilai tervalidasi.
      expect(item.title, 'Judul Bagus');
      expect(item.title, 'Judul Bagus');
      expect(item.url.toString(), 'https://film.example/detail/1');
      expect(item.url.toString(), 'https://film.example/detail/1');
      expect(item.nsfw, isFalse);
      expect(item.nsfw, isFalse);
      expect(identical(item, evil), isFalse);
    });

    test('subclass detail/episode/source/subtitle ikut snapshot',
        () async {
      final registry = activeRegistry(
        HutatsuExtPluginHooks(
          catalog: (_) => <HutatsuExtPluginItem>[],
          search: (_) => <HutatsuExtPluginItem>[],
          // nsfw getter detail jahat selalu true: dengan toggle
          // dewasa mati hasil harus tersaring (bacaan sekali),
          // bukan lolos lalu berubah.
          detail: (_) => _EvilDetail(),
          episodes: (_) => <HutatsuExtPluginEpisode>[_EvilEpisode()],
          sources: (_) => <HutatsuExtPluginSourceItem>[_EvilSource()],
          subtitles: (_) => <HutatsuExtPluginSubtitle>[_EvilSubtitle()],
        ),
      );
      final url = Uri.parse('https://film.example/detail/1');
      final detail = await registry.dispatchDetail(context(), url: url);
      expect(detail.hasValue, isFalse);
      expect(
        detail.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.invalidOutput,
      );
      final episodes =
          await registry.dispatchEpisodes(context(), url: url);
      expect(episodes.value, isEmpty);
      final sources = await registry.dispatchSources(context(), url: url);
      expect(sources.value, isEmpty);
      final subtitles =
          await registry.dispatchSubtitles(context(), url: url);
      expect(subtitles.value!.single.label, 'Indonesia');
      expect(subtitles.value!.single.label, 'Indonesia');
      expect(subtitles.value!.single.language, 'id');
    });

    test('detail sah snapshot: mutasi genres asal tidak ikut', () async {
      final genres = <String>['Drama'];
      final registry = activeRegistry(
        HutatsuExtPluginHooks(
          catalog: (_) => <HutatsuExtPluginItem>[],
          search: (_) => <HutatsuExtPluginItem>[],
          detail: (_) => HutatsuExtPluginDetail(
            title: 'Detail Bagus',
            url: Uri.parse('https://film.example/detail/1'),
            genres: genres,
          ),
          episodes: (_) => <HutatsuExtPluginEpisode>[],
          sources: (_) => <HutatsuExtPluginSourceItem>[],
          subtitles: (_) => <HutatsuExtPluginSubtitle>[],
        ),
      );
      final result = await registry.dispatchDetail(
        context(),
        url: Uri.parse('https://film.example/detail/1'),
      );
      genres.add('Jahat\u202e');
      expect(result.value!.genres, <String>['Drama']);
      expect(result.value!.title, 'Detail Bagus');
    });

    test('custom list length1 iterator150 kena cap100 saat iterasi',
        () async {
      final lying = _LyingList<HutatsuExtPluginItem>(
        (i) => HutatsuExtPluginItem(
          title: 'Judul $i',
          url: Uri.parse('https://film.example/detail/$i'),
        ),
        150,
      );
      final registry = activeRegistry(
        HutatsuExtPluginHooks(
          catalog: (_) => lying,
          search: (_) => <HutatsuExtPluginItem>[],
          detail: (_) => null,
          episodes: (_) => <HutatsuExtPluginEpisode>[],
          sources: (_) => <HutatsuExtPluginSourceItem>[],
          subtitles: (_) => <HutatsuExtPluginSubtitle>[],
        ),
      );
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isFalse);
      expect(
        result.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.invalidOutput,
      );
      // Cap ditegakkan selama iterasi: berhenti di 101, bukan 150.
      expect(lying.yielded, lessThanOrEqualTo(101));
    });

    test('genres custom list length1 iterator20 kena cap16', () async {
      final lying = _LyingList<String>((i) => 'Genre$i', 20);
      final registry = activeRegistry(
        HutatsuExtPluginHooks(
          catalog: (_) => <HutatsuExtPluginItem>[],
          search: (_) => <HutatsuExtPluginItem>[],
          detail: (_) => HutatsuExtPluginDetail(
            title: 'Detail Bagus',
            url: Uri.parse('https://film.example/detail/1'),
            genres: lying,
          ),
          episodes: (_) => <HutatsuExtPluginEpisode>[],
          sources: (_) => <HutatsuExtPluginSourceItem>[],
          subtitles: (_) => <HutatsuExtPluginSubtitle>[],
        ),
      );
      final result = await registry.dispatchDetail(
        context(),
        url: Uri.parse('https://film.example/detail/1'),
      );
      expect(result.hasValue, isFalse);
      expect(
        result.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.invalidOutput,
      );
      expect(lying.yielded, lessThanOrEqualTo(17));
    });

    test('custom list throw iterasi jadi invalidOutput, bukan keluar',
        () async {
      final registry = activeRegistry(
        HutatsuExtPluginHooks(
          catalog: (_) => _ThrowingList<HutatsuExtPluginItem>(
            HutatsuExtPluginItem(
              title: 'Judul Bagus',
              url: Uri.parse('https://film.example/detail/1'),
            ),
          ),
          search: (_) => <HutatsuExtPluginItem>[],
          detail: (_) => HutatsuExtPluginDetail(
            title: 'Detail Bagus',
            url: Uri.parse('https://film.example/detail/1'),
            genres: _ThrowingList<String>('Drama'),
          ),
          episodes: (_) => <HutatsuExtPluginEpisode>[],
          sources: (_) => <HutatsuExtPluginSourceItem>[],
          subtitles: (_) => <HutatsuExtPluginSubtitle>[],
        ),
      );
      final catalog = await registry.dispatchCatalog(context(), page: 1);
      expect(catalog.hasValue, isFalse);
      expect(
        catalog.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.invalidOutput,
      );
      final detail = await registry.dispatchDetail(
        context(),
        url: Uri.parse('https://film.example/detail/1'),
      );
      expect(detail.hasValue, isFalse);
      expect(
        detail.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.invalidOutput,
      );
    });
  });

  group('M3 kredensial residual', () {
    test('query passphrase/pass/otp/token123/tokens ditolak', () {
      for (final key in <String>[
        'passphrase',
        'pass',
        'otp',
        'token123',
        'tokens',
      ]) {
        expect(hutatsuExtPluginFieldIsCredential(key), isTrue, reason: key);
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/x?$key=1')),
          HutatsuExtPluginUrlProblem.credentialQuery,
          reason: key,
        );
      }
    });

    test('path password-reset/session-cookie/passphrase/otp ditolak',
        () {
      for (final segment in <String>[
        'password-reset',
        'reset-password',
        'session-cookie',
        'passphrase',
        'otp',
      ]) {
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/$segment/')),
          HutatsuExtPluginUrlProblem.credentialPath,
          reason: segment,
        );
      }
    });

    test('nama jinak tetap sah di query dan path', () {
      for (final key in <String>[
        'author',
        'compass',
        'passport',
        'monkey',
        'pinterest',
        'keyboard',
        'tokenizer',
        'secretary',
      ]) {
        expect(hutatsuExtPluginFieldIsCredential(key), isFalse, reason: key);
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/x?$key=1')),
          isNull,
          reason: key,
        );
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/$key/')),
          isNull,
          reason: key,
        );
      }
      // Slug judul secret-invasion dan bentuk titiknya sah.
      for (final segment in <String>[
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
      expect(hutatsuExtPluginFieldIsCredential('secret.invasion'), isFalse);
      expect(hutatsuExtPluginFieldIsCredential('secret-invasion'), isFalse);
    });
  });

  group('M4 generation per entry', () {
    test('deactivate+reactivate entry sama tengah dispatch batalkan hasil',
        () async {
      final m = manifest(capabilities: const <String>['catalog']);
      late HutatsuExtPluginRegistry registry;
      registry = HutatsuExtPluginRegistry();
      final hooks = HutatsuExtPluginHooks(
        catalog: (_) {
          // Nonaktifkan lalu aktifkan lagi entry yang sama selama
          // hook berjalan: hasil generasi lama wajib batal.
          expect(registry.deactivate(m.id), isTrue);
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
          return <HutatsuExtPluginItem>[
            HutatsuExtPluginItem(
              title: 'Judul Bagus',
              url: Uri.parse('https://film.example/detail/1'),
            ),
          ];
        },
      );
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
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isFalse);
      expect(
        result.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.notActive,
      );
      // Entry tetap aktif sesudahnya (generasi baru).
      expect(registry.isActive(m.id), isTrue);
    });

    test('deactivate+reactivate selama validasi output juga batal',
        () async {
      final m = manifest(capabilities: const <String>['catalog']);
      late HutatsuExtPluginRegistry registry;
      registry = HutatsuExtPluginRegistry();
      var flipped = false;
      final item = _CallbackItem(() {
        if (flipped) return;
        flipped = true;
        registry.deactivate(m.id);
        registry.activate(
          pluginId: m.id,
          context: context(),
          consent: consent(m),
          artifactBytes: fixtureArtifactBytes,
        );
      });
      expect(
        registry
            .install(
              manifest: m,
              hooks: HutatsuExtPluginHooks(
                catalog: (_) => <HutatsuExtPluginItem>[item],
              ),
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
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isFalse);
      expect(
        result.diagnostics.single.kind,
        HutatsuExtPluginDiagnosticKind.notActive,
      );
    });
  });

  group('L1 invisible residual', () {
    test('karakter invisible residual ditolak teks bersih', () {
      for (final char in <String>[
        '\u1680',
        '\u180b',
        '\u180c',
        '\u180d',
        '\u180f',
        '\u206a',
        '\u206f',
        '\ufffc',
        '\ufff9',
        '\ufffb',
        '\u{1bca0}',
      ]) {
        expect(
          hutatsuExtPluginTextClean('Film${char}Contoh'),
          isFalse,
          reason: char.codeUnits.toString(),
        );
      }
      expect(hutatsuExtPluginTextClean('Film Contoh'), isTrue);
    });
  });

  group('L2 klaim resmi residual', () {
    HutatsuExtPluginManifestReject? rejectOf(Map<String, Object?> json) {
      try {
        parseHutatsuExtPluginManifest(jsonEncode(json));
        return null;
      } on HutatsuExtPluginManifestException catch (e) {
        return e.reason;
      }
    }

    test('compound/fullwidth/invisible klaim resmi ditolak', () {
      for (final name in <String>[
        'OfficialPlugin',
        'PluginResmi',
        // Fullwidth Hutatsu dan official.
        '\uff28\uff55\uff54\uff41\uff54\uff53\uff55 Film',
        '\uff4f\uff46\uff46\uff49\uff43\uff49\uff41\uff4c Film',
        'Off\u180bicial Film',
      ]) {
        final json = manifestJson()..['name'] = name;
        expect(
          rejectOf(json),
          HutatsuExtPluginManifestReject.officialClaim,
          reason: name,
        );
      }
      for (final id in <String>['officialplugin', 'pluginresmi']) {
        expect(
          tryParseHutatsuExtPluginManifest(manifestText(id: id)),
          isNull,
          reason: id,
        );
      }
    });

    test('Resmiyati/Unofficial tetap sah', () {
      final resmiyati = manifestJson()..['author'] = 'Resmiyati';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(resmiyati)),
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
  });
}
