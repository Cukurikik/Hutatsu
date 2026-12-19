import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/community/hutatsu_plugin_community_catalog_publish.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

const _pin =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _sha =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _generatedAt = '2026-12-19T03:00:00Z';

Map<String, Object?> _entry({
  String id = 'komunitas.satu',
  String signerStatus = 'consistent',
  String? signerFingerprint = 'AA:BB:CC',
  String scanStatus = 'passed',
  String nsfwDeclaration = 'declaredSafe',
  bool nsfw = false,
  String pin = _pin,
  String? quarantineUntil,
  Map<String, Object?> extra = const {},
}) {
  return <String, Object?>{
    'manifest': <String, Object?>{
      'schemaVersion': 1,
      'id': id,
      'name': 'Komunitas $id',
      'version': '1.0.0',
      'kind': 'extension',
      'capabilities': const ['catalogProvide'],
      'entry': 'https://example.com/$id/entry.json',
      'artifact': 'https://example.com/$id/artifact.zip',
      'sha256': _sha,
      'entrySha256': pin,
      'nsfw': nsfw,
      'minAppVersion': '2.0.0',
    },
    'entrySha256Pin': pin,
    'signerStatus': signerStatus,
    'signerFingerprint': ?signerFingerprint,
    'scanStatus': scanStatus,
    'nsfwDeclaration': nsfwDeclaration,
    'quarantineUntil': ?quarantineUntil,
    ...extra,
  };
}

String _input({
  String generatedAt = _generatedAt,
  Map<String, Object?> catalogs = const {},
  Map<String, Object?> extra = const {},
}) {
  return jsonEncode(<String, Object?>{
    'schemaVersion': 1,
    'generatedAt': generatedAt,
    'catalogs': catalogs,
    ...extra,
  });
}

void _expectRejected(String raw) {
  expect(
    () => hutatsuCommunityCatalogPublishFromJson(raw),
    throwsA(isA<HutatsuCommunityCatalogPublishException>()),
  );
}

void main() {
  group('penerbit katalog komunitas', () {
    test(
      'kosong jujur: tepat enam file entries [] + '
      'manifest hash cocok, slug sama dengan pembaca',
      () {
        final result = hutatsuCommunityCatalogPublishEmpty(
          _generatedAt,
        );
        expect(result.files, hasLength(6));
        expect(result.totalEntries, 0);
        for (final file in result.files) {
          expect(
            file.path,
            'ext-index/community/'
            '${hutatsuCommunityCatalogSlug(file.ecosystem)}'
            '.json',
          );
          final decoded =
              jsonDecode(utf8.decode(file.bytes))
                  as Map<String, dynamic>;
          expect(decoded['schemaVersion'], 1);
          expect(decoded['ecosystem'], file.ecosystem.name);
          expect(decoded['generatedAt'], _generatedAt);
          expect(decoded['entries'], isEmpty);
          expect(
            file.sha256Hex,
            sha256.convert(file.bytes).toString(),
          );
          expect(
            hutatsuCommunityCatalogValidatePublished(
              utf8.decode(file.bytes),
              ecosystem: file.ecosystem,
            ),
            0,
          );
        }
        final manifest =
            jsonDecode(utf8.decode(result.manifestBytes))
                as Map<String, dynamic>;
        expect(manifest['generatedAt'], _generatedAt);
        final rows = manifest['files'] as List;
        expect(rows, hasLength(6));
        for (var i = 0; i < 6; i++) {
          final row = rows[i] as Map<String, dynamic>;
          expect(row['path'], result.files[i].path);
          expect(row['sha256'], result.files[i].sha256Hex);
          expect(row['bytes'], result.files[i].bytes.length);
          expect(row['entries'], 0);
        }
        expect(
          result.manifestSha256Hex,
          sha256.convert(result.manifestBytes).toString(),
        );
      },
    );

    test(
      'deterministik: urutan entri dan representasi '
      'zona generatedAt tidak mengubah byte',
      () {
        final a = hutatsuCommunityCatalogPublishFromJson(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(id: 'komunitas.dua'),
                _entry(id: 'komunitas.satu'),
              ],
            },
          ),
        );
        final b = hutatsuCommunityCatalogPublishFromJson(
          _input(
            // Instan sama, zona lain.
            generatedAt: '2026-12-19T12:00:00+09:00',
            catalogs: {
              'cloudStream': [
                _entry(id: 'komunitas.satu'),
                _entry(id: 'komunitas.dua'),
              ],
            },
          ),
        );
        expect(b.generatedAt, _generatedAt);
        for (var i = 0; i < 6; i++) {
          expect(b.files[i].bytes, a.files[i].bytes);
          expect(b.files[i].sha256Hex, a.files[i].sha256Hex);
        }
        expect(b.manifestBytes, a.manifestBytes);
        final cloud = a.files.singleWhere(
          (f) =>
              f.ecosystem ==
              HutatsuCommunityEcosystem.cloudStream,
        );
        final decoded =
            jsonDecode(utf8.decode(cloud.bytes))
                as Map<String, dynamic>;
        final ids = [
          for (final e in decoded['entries'] as List)
            ((e as Map)['manifest'] as Map)['id'],
        ];
        expect(ids, ['komunitas.dua', 'komunitas.satu']
          ..sort());
      },
    );

    test(
      'roundtrip pembaca: katalog terbit dimuat sumber '
      'produksi, tetap belum terverifikasi',
      () async {
        final result =
            hutatsuCommunityCatalogPublishFromJson(
              _input(
                catalogs: {
                  'hayase': [_entry()],
                },
              ),
            );
        final file = result.files.singleWhere(
          (f) =>
              f.ecosystem ==
              HutatsuCommunityEcosystem.hayase,
        );
        var calls = 0;
        final source = HutatsuCommunityCatalogSource(
          ecosystem: HutatsuCommunityEcosystem.hayase,
          endpoint: Uri.parse(
            'https://assets.example.com/${file.path}',
          ),
          contextProvider: () => HutatsuPluginGateContext(
                identityLoaded: true,
                isKids: false,
                isIncognito: false,
                adultToggle18: false,
                currentAppVersion: '2.3.7',
              ),
          now: () => DateTime.utc(2026, 12, 19, 4),
          transport: (url, headers) async {
            calls++;
            return HutatsuPluginIndexHttpResponse(
              statusCode: 200,
              headers: {
                'content-length': '${file.bytes.length}',
              },
              body: Stream.value(file.bytes),
            );
          },
        );
        final entries = await source.load();
        expect(calls, 1);
        expect(entries, hasLength(1));
        expect(entries.single.id, 'komunitas.satu');
        expect(entries.single.unverified, isTrue);
        expect(entries.single.candidate.unverified, isTrue);
      },
    );

    test(
      'tolak kredensial/asing/duplikat/pin rusak/'
      'ekosistem asing/kunci duplikat',
      () {
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(extra: {'apiToken': 'rahasia'}),
              ],
            },
          ),
        );
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(extra: {'asing': true}),
              ],
            },
          ),
        );
        _expectRejected(_input(extra: {'asing': 1}));
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [_entry(), _entry()],
            },
          ),
        );
        // Duplikat lintas ekosistem juga ditolak.
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [_entry()],
              'hayase': [_entry()],
            },
          ),
        );
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [_entry(pin: 'XYZ')],
            },
          ),
        );
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(pin: _pin.toUpperCase()),
              ],
            },
          ),
        );
        _expectRejected(
          _input(
            catalogs: {
              'ekosistemAsing': [_entry()],
            },
          ),
        );
        _expectRejected(
          '{"schemaVersion":1,"schemaVersion":1,'
          '"generatedAt":"$_generatedAt"}',
        );
        // Manifest berkredensial ditolak parser manifest.
        final badManifest = _entry();
        (badManifest['manifest'] as Map<String, Object?>)
            ['secret'] = 'x';
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [badManifest],
            },
          ),
        );
      },
    );

    test(
      'tolak NSFW tak terdeklarasi/tidak konsisten dan '
      'status belum lolos gerbang seam',
      () {
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(nsfwDeclaration: 'undeclared'),
              ],
            },
          ),
        );
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(
                  nsfwDeclaration: 'declaredSafe',
                  nsfw: true,
                ),
              ],
            },
          ),
        );
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(
                  nsfwDeclaration: 'declaredAdult',
                  nsfw: false,
                ),
              ],
            },
          ),
        );
        for (final signer in [
          'changed',
          'unchecked',
          'missing',
        ]) {
          _expectRejected(
            _input(
              catalogs: {
                'cloudStream': [
                  _entry(signerStatus: signer),
                ],
              },
            ),
          );
        }
        _expectRejected(
          _input(
            catalogs: {
              'cloudStream': [
                _entry(signerFingerprint: null),
              ],
            },
          ),
        );
        for (final scan in [
          'pending',
          'failed',
          'quarantined',
          'unknown',
        ]) {
          _expectRejected(
            _input(
              catalogs: {
                'cloudStream': [_entry(scanStatus: scan)],
              },
            ),
          );
        }
        // Dewasa terdeklarasi konsisten boleh terbit;
        // filter 18+/Kids tetap urusan aplikasi.
        final adult = hutatsuCommunityCatalogPublishFromJson(
          _input(
            catalogs: {
              'other': [
                _entry(
                  nsfwDeclaration: 'declaredAdult',
                  nsfw: true,
                ),
              ],
            },
          ),
        );
        expect(adult.totalEntries, 1);
      },
    );

    test(
      'generatedAt wajib eksplisit ketat; karantina '
      'terlalu jauh ditolak, yang wajar kanonik',
      () {
        _expectRejected(
          jsonEncode({'schemaVersion': 1, 'catalogs': {}}),
        );
        _expectRejected(_input(generatedAt: 'kemarin'));
        _expectRejected(
          _input(generatedAt: '2026-12-19T03:00:00'),
        );
        _expectRejected(
          jsonEncode({
            'schemaVersion': 2,
            'generatedAt': _generatedAt,
          }),
        );
        _expectRejected(
          _input(
            catalogs: {
              'shiru': [
                _entry(
                  quarantineUntil: '2027-06-01T00:00:00Z',
                ),
              ],
            },
          ),
        );
        final ok = hutatsuCommunityCatalogPublishFromJson(
          _input(
            catalogs: {
              'shiru': [
                _entry(
                  quarantineUntil:
                      '2026-12-20T12:00:00+09:00',
                ),
              ],
            },
          ),
        );
        final shiru = ok.files.singleWhere(
          (f) =>
              f.ecosystem == HutatsuCommunityEcosystem.shiru,
        );
        expect(
          utf8.decode(shiru.bytes),
          contains(
            '"quarantineUntil": "2026-12-20T03:00:00Z"',
          ),
        );
      },
    );

    test(
      'validator terbit menolak katalog diubah: '
      'ekosistem salah, generatedAt tak kanonik, '
      'entri tak tersortir',
      () {
        final result =
            hutatsuCommunityCatalogPublishFromJson(
              _input(
                catalogs: {
                  'cloudStream': [
                    _entry(id: 'komunitas.dua'),
                    _entry(id: 'komunitas.satu'),
                  ],
                },
              ),
            );
        final file = result.files.singleWhere(
          (f) =>
              f.ecosystem ==
              HutatsuCommunityEcosystem.cloudStream,
        );
        final raw = utf8.decode(file.bytes);
        expect(
          hutatsuCommunityCatalogValidatePublished(
            raw,
            ecosystem:
                HutatsuCommunityEcosystem.cloudStream,
          ),
          2,
        );
        expect(
          () => hutatsuCommunityCatalogValidatePublished(
            raw,
            ecosystem: HutatsuCommunityEcosystem.hayase,
          ),
          throwsA(
            isA<HutatsuCommunityCatalogPublishException>(),
          ),
        );
        expect(
          () => hutatsuCommunityCatalogValidatePublished(
            raw.replaceFirst(
              _generatedAt,
              '2026-12-19T12:00:00+09:00',
            ),
            ecosystem:
                HutatsuCommunityEcosystem.cloudStream,
          ),
          throwsA(
            isA<HutatsuCommunityCatalogPublishException>(),
          ),
        );
        final decoded =
            jsonDecode(raw) as Map<String, dynamic>;
        decoded['entries'] =
            (decoded['entries'] as List).reversed.toList();
        expect(
          () => hutatsuCommunityCatalogValidatePublished(
            jsonEncode(decoded),
            ecosystem:
                HutatsuCommunityEcosystem.cloudStream,
          ),
          throwsA(
            isA<HutatsuCommunityCatalogPublishException>(),
          ),
        );
      },
    );
  });
}
