import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

List<int> artifactFor(String version) =>
    utf8.encode('artefak-update-$version');

List<int> entryFor(
  String version, {
  String id = 'contoh.player',
  String kind = 'player',
  String runtime = 'declarative',
  List<String> hooks = const ['playbackProvide'],
  Map<String, dynamic> extra = const {},
}) {
  return utf8.encode(
    jsonEncode({
      'id': id,
      'version': version,
      'kind': kind,
      'runtime': runtime,
      'hooks': hooks,
      ...extra,
    }),
  );
}

HutatsuPluginManifest manifestFor(
  String version, {
  String id = 'contoh.player',
  HutatsuPluginKind kind = HutatsuPluginKind.player,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.playbackProvide,
    HutatsuPluginCapability.networkFetch,
  ],
  bool nsfw = false,
  String minAppVersion = '2.3.0',
  String? sha256,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh Player',
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/player/entry.json',
    artifactUrl: 'https://cdn.example.com/player.zip',
    sha256: sha256 ?? hutatsuPluginSha256Hex(artifactFor(version)),
    entrySha256: hutatsuPluginSha256Hex(entryFor(version)),
    nsfw: nsfw,
    minAppVersion: minAppVersion,
  );
}

HutatsuPluginInstalledVersion slotFor(String version) {
  final entry = entryFor(version);
  return HutatsuPluginInstalledVersion(
    manifest: manifestFor(version),
    artifactBytes: artifactFor(version),
    entryBytes: entry,
    entrySha256: hutatsuPluginSha256Hex(entry),
  );
}

HutatsuPluginUpdateState stateV1() =>
    HutatsuPluginUpdateState(current: slotFor('1.0.0'));

String changelogFor(
  String version, {
  String pluginId = 'contoh.player',
  List<Map<String, dynamic>>? entries,
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'pluginId': pluginId,
    'entries': entries ??
        [
          {'version': version, 'notes': 'Perbaikan pemutaran.'},
          {'version': '1.0.0', 'notes': 'Rilis awal.'},
        ],
  });
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.networkFetch,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuPluginUpdateResult applyV2(
  HutatsuPluginUpdateState state, {
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? candidate,
  List<int>? artifactBytes,
  List<int>? entryBytes,
  String? entrySha256,
  String? changelogRaw,
  HutatsuPluginConsentBinding? consentBinding,
  bool omitBinding = false,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
}) {
  final manifest = candidate ?? manifestFor('2.0.0');
  final entry = entryBytes ?? entryFor(manifest.version);
  return hutatsuPluginApplyUpdate(
    ctx ?? context(),
    state,
    manifest,
    artifactBytes: artifactBytes ?? artifactFor(manifest.version),
    entryBytes: entry,
    entrySha256: entrySha256 ?? hutatsuPluginSha256Hex(entry),
    changelogRaw: changelogRaw ?? changelogFor(manifest.version),
    consentBinding: omitBinding
        ? null
        : consentBinding ??
            HutatsuPluginConsentBinding.fromManifest(manifest),
    source: source,
  );
}

void main() {
  group('cek versi update', () {
    test('versi lebih baru tersedia + kemampuan baru terlaporkan', () {
      final check = hutatsuPluginCheckUpdate(
        context(),
        stateV1(),
        manifestFor(
          '2.0.0',
          capabilities: const [
            HutatsuPluginCapability.playbackProvide,
            HutatsuPluginCapability.networkFetch,
            HutatsuPluginCapability.notificationShow,
          ],
        ),
        changelogRaw: changelogFor('2.0.0'),
      );
      expect(check.isUpdateAvailable, isTrue);
      expect(check.candidateVersion, '2.0.0');
      expect(check.changelogEntry?.notes, 'Perbaikan pemutaran.');
      expect(
        check.addedSensitiveCapabilities,
        {HutatsuPluginCapability.notificationShow},
      );
      expect(check.nsfwEscalation, isFalse);
    });

    test('versi sama isi sama = upToDate, hash beda = republish', () {
      final same = hutatsuPluginCheckUpdate(
        context(),
        stateV1(),
        manifestFor('1.0.0'),
        candidateEntrySha256:
            hutatsuPluginSha256Hex(entryFor('1.0.0')),
      );
      expect(same.status, HutatsuPluginUpdateCheckStatus.upToDate);
      final republish = hutatsuPluginCheckUpdate(
        context(),
        stateV1(),
        manifestFor('1.0.0+build2'),
        candidateEntrySha256:
            hutatsuPluginSha256Hex(entryFor('9.9.9')),
      );
      expect(
        republish.status,
        HutatsuPluginUpdateCheckStatus.sameVersionRepublish,
      );
      expect(republish.candidateVersion, isNull);
    });

    test('downgrade dan prerelease lebih lama ditolak', () {
      final down = hutatsuPluginCheckUpdate(
        context(),
        HutatsuPluginUpdateState(current: slotFor('2.0.0')),
        manifestFor('1.9.9'),
      );
      expect(
        down.status,
        HutatsuPluginUpdateCheckStatus.downgradeRejected,
      );
      final pre = hutatsuPluginCheckUpdate(
        context(),
        stateV1(),
        manifestFor('1.0.0-beta'),
      );
      expect(
        pre.status,
        HutatsuPluginUpdateCheckStatus.downgradeRejected,
      );
    });

    test('incognito/identitas fail-closed tanpa rincian', () {
      for (final ctx in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final check = hutatsuPluginCheckUpdate(
          ctx,
          stateV1(),
          manifestFor('2.0.0'),
          changelogRaw: changelogFor('2.0.0'),
        );
        expect(
          check.status,
          HutatsuPluginUpdateCheckStatus.blocked,
        );
        expect(check.candidateVersion, isNull);
        expect(check.changelogEntry, isNull);
      }
    });

    test('beda plugin/jenis dan state rusak diblokir', () {
      expect(
        hutatsuPluginCheckUpdate(
          context(),
          stateV1(),
          manifestFor('2.0.0', id: 'contoh.lain'),
        ).reject,
        HutatsuPluginUpdateReject.pluginMismatch,
      );
      expect(
        hutatsuPluginCheckUpdate(
          context(),
          stateV1(),
          manifestFor(
            '2.0.0',
            kind: HutatsuPluginKind.reader,
            capabilities: const [
              HutatsuPluginCapability.chapterProvide,
            ],
          ),
        ).reject,
        HutatsuPluginUpdateReject.kindMismatch,
      );
      final corrupt = HutatsuPluginUpdateState(
        current: HutatsuPluginInstalledVersion(
          manifest: manifestFor('1.0.0'),
          artifactBytes: artifactFor('diubah'),
          entryBytes: entryFor('1.0.0'),
          entrySha256: hutatsuPluginSha256Hex(entryFor('1.0.0')),
        ),
      );
      expect(
        hutatsuPluginCheckUpdate(
          context(),
          corrupt,
          manifestFor('2.0.0'),
        ).reject,
        HutatsuPluginUpdateReject.installedCorrupt,
      );
    });

    test('eskalasi NSFW dan aplikasi terlalu lama ditandai', () {
      final check = hutatsuPluginCheckUpdate(
        context(),
        stateV1(),
        manifestFor('2.0.0', nsfw: true, minAppVersion: '9.0.0'),
      );
      expect(check.isUpdateAvailable, isTrue);
      expect(check.nsfwEscalation, isTrue);
      expect(check.appVersionTooOld, isTrue);
    });
  });

  group('changelog ekstensi ketat', () {
    test('parse sah terurut menurun + entryForVersion', () {
      final changelog =
          hutatsuPluginParseChangelog(changelogFor('2.0.0'));
      expect(changelog?.pluginId, 'contoh.player');
      expect(changelog?.entries.length, 2);
      expect(
        changelog?.entryForVersion('2.0.0+build')?.notes,
        'Perbaikan pemutaran.',
      );
      expect(changelog?.entryForVersion('3.0.0'), isNull);
    });

    test('kredensial, kunci ganda, field asing ditolak', () {
      expect(
        hutatsuPluginParseChangelog(
          changelogFor(
            '2.0.0',
            entries: [
              {
                'version': '2.0.0',
                'notes': 'Baru.',
                'apiKey': 'rahasia',
              },
            ],
          ),
        ),
        isNull,
      );
      expect(
        hutatsuPluginParseChangelog(
          '{"schemaVersion":1,"schemaVersion":1,'
          '"pluginId":"contoh.player","entries":'
          '[{"version":"2.0.0","notes":"Baru."}]}',
        ),
        isNull,
      );
      expect(
        hutatsuPluginParseChangelog(
          jsonEncode({
            'schemaVersion': 1,
            'pluginId': 'contoh.player',
            'entries': [
              {'version': '2.0.0', 'notes': 'Baru.'},
            ],
            'token': 'x',
          }),
        ),
        isNull,
      );
    });

    test('urutan naik, versi setara ganda, notes bidi ditolak', () {
      expect(
        hutatsuPluginParseChangelog(
          changelogFor(
            '2.0.0',
            entries: [
              {'version': '1.0.0', 'notes': 'Awal.'},
              {'version': '2.0.0', 'notes': 'Baru.'},
            ],
          ),
        ),
        isNull,
      );
      expect(
        hutatsuPluginParseChangelog(
          changelogFor(
            '2.0.0',
            entries: [
              {'version': '2.0.0', 'notes': 'Baru.'},
              {'version': '2.0.0+build', 'notes': 'Lagi.'},
            ],
          ),
        ),
        isNull,
      );
      expect(
        hutatsuPluginParseChangelog(
          changelogFor(
            '2.0.0',
            entries: [
              {'version': '2.0.0', 'notes': 'Baru\u202e.'},
            ],
          ),
        ),
        isNull,
      );
    });
  });

  group('apply update terkelola', () {
    test('sukses: current baru, lama jadi slot rollback', () {
      final state = stateV1();
      final result = applyV2(state);
      expect(result.isOk, isTrue);
      expect(result.state.current.version, '2.0.0');
      expect(result.state.previous?.version, '1.0.0');
      expect(result.state.canRollback, isTrue);
      expect(identical(result.state, state), isFalse);
    });

    test('gagal hash artefak: state asal sama persis', () {
      final state = stateV1();
      final result = applyV2(
        state,
        artifactBytes: artifactFor('palsu'),
      );
      expect(result.isOk, isFalse);
      expect(result.reject, HutatsuPluginUpdateReject.gateRejected);
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.hashMismatch,
      );
      expect(identical(result.state, state), isTrue);
      expect(result.state.current.version, '1.0.0');
    });

    test('pin entry salah/rusak: state asal sama persis', () {
      final state = stateV1();
      final mismatch = applyV2(
        state,
        entrySha256: hutatsuPluginSha256Hex(entryFor('1.0.0')),
      );
      expect(
        mismatch.reject,
        HutatsuPluginUpdateReject.entryPinMismatch,
      );
      expect(identical(mismatch.state, state), isTrue);
      final malformed = applyV2(state, entrySha256: 'bukan-hash');
      expect(
        malformed.reject,
        HutatsuPluginUpdateReject.entryPinMalformed,
      );
      expect(identical(malformed.state, state), isTrue);
    });

    test('entry identitas/runtime/hooks/kredensial ditolak', () {
      final state = stateV1();
      for (final entry in [
        entryFor('2.0.0', id: 'contoh.lain'),
        entryFor('1.0.0'),
        entryFor('2.0.0', runtime: 'js'),
        entryFor('2.0.0', hooks: const ['syncWrite']),
        entryFor(
          '2.0.0',
          extra: const {'password': 'rahasia'},
        ),
      ]) {
        final result = applyV2(state, entryBytes: entry);
        expect(
          result.reject,
          HutatsuPluginUpdateReject.entryInvalid,
        );
        expect(identical(result.state, state), isTrue);
      }
    });

    test('changelog wajib memuat versi tujuan plugin ini', () {
      final state = stateV1();
      expect(
        applyV2(
          state,
          changelogRaw: changelogFor(
            '2.0.0',
            entries: [
              {'version': '1.5.0', 'notes': 'Tengah.'},
              {'version': '1.0.0', 'notes': 'Awal.'},
            ],
          ),
        ).reject,
        HutatsuPluginUpdateReject.changelogMissingTarget,
      );
      expect(
        applyV2(
          state,
          changelogRaw:
              changelogFor('2.0.0', pluginId: 'contoh.lain'),
        ).reject,
        HutatsuPluginUpdateReject.changelogPluginMismatch,
      );
      expect(
        applyV2(state, changelogRaw: 'bukan json').reject,
        HutatsuPluginUpdateReject.changelogInvalid,
      );
    });

    test('binding wajib cocok manifest kandidat persis', () {
      final state = stateV1();
      expect(
        applyV2(state, omitBinding: true).reject,
        HutatsuPluginUpdateReject.consentBindingMissing,
      );
      final oldBinding = HutatsuPluginConsentBinding.fromManifest(
        manifestFor('1.0.0'),
      );
      final result = applyV2(state, consentBinding: oldBinding);
      expect(
        result.reject,
        HutatsuPluginUpdateReject.consentBindingMismatch,
      );
      expect(identical(result.state, state), isTrue);
    });

    test('kemampuan sensitif baru tanpa persetujuan ditolak gate',
        () {
      final state = stateV1();
      final candidate = manifestFor(
        '2.0.0',
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.notificationShow,
        ],
      );
      final result = applyV2(state, candidate: candidate);
      expect(result.reject, HutatsuPluginUpdateReject.gateRejected);
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      expect(identical(result.state, state), isTrue);
      final approved = applyV2(
        state,
        candidate: candidate,
        ctx: context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
            HutatsuPluginCapability.notificationShow,
          },
        ),
      );
      expect(approved.isOk, isTrue);
    });

    test('eskalasi NSFW tanpa toggle 18+ ditolak gate', () {
      final state = stateV1();
      final candidate = manifestFor('2.0.0', nsfw: true);
      final result = applyV2(state, candidate: candidate);
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      expect(identical(result.state, state), isTrue);
      expect(
        applyV2(
          state,
          candidate: candidate,
          ctx: context(adultToggle18: true),
        ).isOk,
        isTrue,
      );
    });

    test('konteks umur gate fondasi/incognito/sideload/'
        'downgrade fail-closed', () {
      final state = stateV1();
      final ageCtx = applyV2(state, ctx: context(isKids: true));
      expect(ageCtx.reject, HutatsuPluginUpdateReject.gateRejected);
      expect(
        ageCtx.gateDecision,
        HutatsuPluginGateDecision.kidsProfile,
      );
      expect(identical(ageCtx.state, state), isTrue);
      expect(
        applyV2(state, ctx: context(isIncognito: true)).reject,
        HutatsuPluginUpdateReject.incognito,
      );
      expect(
        applyV2(
          state,
          source: HutatsuPluginSource.manualSideload,
        ).reject,
        HutatsuPluginUpdateReject.sideloadSourceNotAllowed,
      );
      final down = applyV2(
        HutatsuPluginUpdateState(current: slotFor('2.0.0')),
        candidate: manifestFor('1.0.0'),
      );
      expect(down.reject, HutatsuPluginUpdateReject.versionNotNewer);
    });

    test('update kedua membuang slot rollback lama (satu versi)',
        () {
      final afterV2 = applyV2(stateV1()).state;
      final candidate = manifestFor('3.0.0');
      final afterV3 = applyV2(afterV2, candidate: candidate);
      expect(afterV3.isOk, isTrue);
      expect(afterV3.state.current.version, '3.0.0');
      expect(afterV3.state.previous?.version, '2.0.0');
    });
  });

  group('rollback satu versi', () {
    HutatsuPluginUpdateState stateV2() => applyV2(stateV1()).state;

    test('sukses menukar slot, roll-forward tersedia', () {
      final state = stateV2();
      final rolled = hutatsuPluginRollback(
        context(),
        state,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('1.0.0'),
        ),
      );
      expect(rolled.isOk, isTrue);
      expect(rolled.state.current.version, '1.0.0');
      expect(rolled.state.previous?.version, '2.0.0');
      final forward = hutatsuPluginRollback(
        context(),
        rolled.state,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('2.0.0'),
        ),
      );
      expect(forward.isOk, isTrue);
      expect(forward.state.current.version, '2.0.0');
    });

    test('tanpa slot/binding salah/konteks umur: sama persis', () {
      final single = stateV1();
      final none = hutatsuPluginRollback(
        context(),
        single,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('1.0.0'),
        ),
      );
      expect(
        none.reject,
        HutatsuPluginUpdateReject.noRollbackAvailable,
      );
      expect(identical(none.state, single), isTrue);

      final state = stateV2();
      final wrongBinding = hutatsuPluginRollback(
        context(),
        state,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('2.0.0'),
        ),
      );
      expect(
        wrongBinding.reject,
        HutatsuPluginUpdateReject.consentBindingMismatch,
      );
      expect(identical(wrongBinding.state, state), isTrue);

      final kids = hutatsuPluginRollback(
        context(isKids: true),
        state,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('1.0.0'),
        ),
      );
      expect(kids.reject, HutatsuPluginUpdateReject.gateRejected);
      expect(
        kids.gateDecision,
        HutatsuPluginGateDecision.kidsProfile,
      );
      expect(identical(kids.state, state), isTrue);
    });

    test('byte slot rollback berubah: ditolak tanpa mengubah', () {
      final tampered = HutatsuPluginUpdateState(
        current: slotFor('2.0.0'),
        previous: HutatsuPluginInstalledVersion(
          manifest: manifestFor('1.0.0'),
          artifactBytes: artifactFor('diubah'),
          entryBytes: entryFor('1.0.0'),
          entrySha256: hutatsuPluginSha256Hex(entryFor('1.0.0')),
        ),
      );
      final result = hutatsuPluginRollback(
        context(),
        tampered,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('1.0.0'),
        ),
      );
      expect(
        result.reject,
        HutatsuPluginUpdateReject.installedCorrupt,
      );
      expect(identical(result.state, tampered), isTrue);
    });

    test('kemampuan sensitif versi lama wajib disetujui ulang', () {
      final state = stateV2();
      final result = hutatsuPluginRollback(
        context(approved: const {}),
        state,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('1.0.0'),
        ),
      );
      expect(result.reject, HutatsuPluginUpdateReject.gateRejected);
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      expect(identical(result.state, state), isTrue);
    });
  });

  group('state tersimpan ketat', () {
    test('round-trip JSON utuh termasuk slot rollback', () {
      final state = applyV2(stateV1()).state;
      final parsed =
          HutatsuPluginUpdateState.tryParseJson(state.toJson());
      expect(parsed?.current.version, '2.0.0');
      expect(parsed?.previous?.version, '1.0.0');
      expect(
        parsed?.current.entrySha256,
        state.current.entrySha256,
      );
      expect(parsed?.current.artifactBytes, artifactFor('2.0.0'));
    });

    test('hash/base64/kredensial rusak = null, tidak setengah', () {
      final state = applyV2(stateV1()).state;
      final decoded =
          jsonDecode(state.toJson()) as Map<String, dynamic>;
      final current = decoded['current'] as Map<String, dynamic>;

      final badHash = jsonDecode(state.toJson())
          as Map<String, dynamic>;
      (badHash['current'] as Map<String, dynamic>)['entrySha256'] =
          hutatsuPluginSha256Hex(entryFor('1.0.0'));
      expect(
        HutatsuPluginUpdateState.tryParseJson(jsonEncode(badHash)),
        isNull,
      );

      final badBase64 = jsonDecode(state.toJson())
          as Map<String, dynamic>;
      (badBase64['current']
          as Map<String, dynamic>)['artifactBase64'] =
          '${current['artifactBase64']} ';
      expect(
        HutatsuPluginUpdateState.tryParseJson(jsonEncode(badBase64)),
        isNull,
      );

      final credential = jsonDecode(state.toJson())
          as Map<String, dynamic>;
      credential['apiKey'] = 'rahasia';
      expect(
        HutatsuPluginUpdateState.tryParseJson(jsonEncode(credential)),
        isNull,
      );
      expect(
        HutatsuPluginUpdateState.tryParseJson('bukan json'),
        isNull,
      );
    });

    test('slot rollback beda plugin/versi setara = null', () {
      final other = HutatsuPluginUpdateState(
        current: slotFor('2.0.0'),
        previous: HutatsuPluginInstalledVersion(
          manifest: manifestFor('1.0.0', id: 'contoh.lain'),
          artifactBytes: artifactFor('1.0.0'),
          entryBytes: entryFor('1.0.0', id: 'contoh.lain'),
          entrySha256: hutatsuPluginSha256Hex(
            entryFor('1.0.0', id: 'contoh.lain'),
          ),
        ),
      );
      expect(
        HutatsuPluginUpdateState.tryParseJson(other.toJson()),
        isNull,
      );
      final equal = HutatsuPluginUpdateState(
        current: slotFor('1.0.0'),
        previous: slotFor('1.0.0+build'),
      );
      // Entry slot build menyebut versi build; integritas
      // hash lolos tetapi versi setara wajib ditolak.
      expect(
        HutatsuPluginUpdateState.tryParseJson(equal.toJson()),
        isNull,
      );
    });
  });

  group('probe adversarial', () {
    test('URL kandidat privat/non-kanonik diblokir saat cek', () {
      final evil = HutatsuPluginManifest(
        schemaVersion: 1,
        id: 'contoh.player',
        name: 'Contoh Player',
        version: '2.0.0',
        kind: HutatsuPluginKind.player,
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
        ],
        entryUrl: 'https://127.0.0.1/entry.json',
        artifactUrl: 'https://cdn.example.com/player.zip',
        sha256: hutatsuPluginSha256Hex(artifactFor('2.0.0')),
        entrySha256: hutatsuPluginSha256Hex(entryFor('2.0.0')),
        nsfw: false,
        minAppVersion: '2.3.0',
      );
      final check = hutatsuPluginCheckUpdate(
        context(),
        stateV1(),
        evil,
      );
      expect(
        check.status,
        HutatsuPluginUpdateCheckStatus.blocked,
      );
      expect(check.candidateVersion, isNull);
      final applied = applyV2(stateV1(), candidate: evil);
      expect(
        applied.reject,
        HutatsuPluginUpdateReject.candidateInvalid,
      );
    });

    test('rollback ke versi NSFW tanpa toggle ditolak gate', () {
      final nsfwSlot = HutatsuPluginInstalledVersion(
        manifest: manifestFor('1.0.0', nsfw: true),
        artifactBytes: artifactFor('1.0.0'),
        entryBytes: entryFor('1.0.0'),
        entrySha256: hutatsuPluginSha256Hex(entryFor('1.0.0')),
      );
      final state = HutatsuPluginUpdateState(
        current: slotFor('2.0.0'),
        previous: nsfwSlot,
      );
      final result = hutatsuPluginRollback(
        context(),
        state,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          manifestFor('1.0.0', nsfw: true),
        ),
      );
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      expect(identical(result.state, state), isTrue);
    });

    test('artefak kosong/byte invalid dan entry raksasa ditolak',
        () {
      final state = stateV1();
      expect(
        applyV2(state, artifactBytes: const []).gateDecision,
        HutatsuPluginGateDecision.artifactEmpty,
      );
      expect(
        applyV2(state, artifactBytes: const [0, 256]).gateDecision,
        HutatsuPluginGateDecision.artifactInvalidBytes,
      );
      final bigEntry = List<int>.filled(
        hutatsuPluginUpdateEntryMaxBytes + 1,
        0x61,
      );
      expect(
        applyV2(state, entryBytes: bigEntry).reject,
        HutatsuPluginUpdateReject.entryTooLarge,
      );
      expect(identical(state.current.version, '1.0.0'), isTrue);
    });

    test('changelog notes kepanjangan/entri kebanyakan null', () {
      expect(
        hutatsuPluginParseChangelog(
          changelogFor(
            '2.0.0',
            entries: [
              {'version': '2.0.0', 'notes': 'a' * 2001},
            ],
          ),
        ),
        isNull,
      );
      expect(
        hutatsuPluginParseChangelog(
          changelogFor(
            '2.0.0',
            entries: [
              for (var i = 65; i >= 1; i--)
                {'version': '$i.0.0', 'notes': 'Catatan.'},
            ],
          ),
        ),
        isNull,
      );
    });

    test('state kunci ganda dan skema salah null', () {
      final state = stateV1();
      final raw = state.toJson();
      expect(
        HutatsuPluginUpdateState.tryParseJson(
          raw.replaceFirst(
            '"schemaVersion":1',
            '"schemaVersion":1,"schemaVersion":1',
          ),
        ),
        isNull,
      );
      expect(
        HutatsuPluginUpdateState.tryParseJson(
          raw.replaceFirst('"schemaVersion":1', '"schemaVersion":2'),
        ),
        isNull,
      );
    });
  });
}
