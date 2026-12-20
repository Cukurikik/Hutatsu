// Gerbang audit sumber danmaku: validator fail-closed dari fakta
// tercatat + penjaga kejujuran kandidat dan dokumen keputusan.
// Tidak ada provider yang didaftarkan di sini; yang dijaga adalah
// syarat sebelum provider produksi pertama boleh ada.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_source_gate.dart';

String read(String path) => File(path).readAsStringSync();

/// Snapshot eksternal yang memenuhi semua syarat — membuktikan
/// jalannya ada, bukan bahwa kandidat nyata sudah memenuhinya.
DanmakuSourceSnapshot readyExternal() => const DanmakuSourceSnapshot(
      sourceId: 'contoh-layak',
      documentedPublicApi: true,
      termsAllowThirdPartyDisplay: true,
      termsVerifiedFromOfficialSource: true,
      credentialModel: DanmakuCredentialModel.serverProxy,
      serverProxyLive: true,
      httpsOnly: true,
      rateLimitKnown: true,
      clientRespectsRateLimit: true,
      sendsUserIdentity: false,
      sendsWatchHistoryBeyondEpisode: false,
      optInDefaultOff: true,
      kidsIncognitoGateBeforeCall: true,
      nsfwProvenSafeGate: true,
      textSanitizedAndCapped: true,
      keywordFilteringAvailable: true,
      attributionRequired: true,
      attributionImplemented: true,
      noSyntheticFallback: true,
      ownerApprovedSource: true,
    );

DanmakuSourceSnapshot variant({
  DanmakuCredentialModel? credentialModel,
  bool? serverProxyLive,
  bool? sendsUserIdentity,
  bool? ownerApprovedSource,
}) {
  final base = readyExternal();
  return DanmakuSourceSnapshot(
    sourceId: base.sourceId,
    documentedPublicApi: base.documentedPublicApi,
    termsAllowThirdPartyDisplay: base.termsAllowThirdPartyDisplay,
    termsVerifiedFromOfficialSource: base.termsVerifiedFromOfficialSource,
    credentialModel: credentialModel ?? base.credentialModel,
    serverProxyLive: serverProxyLive ?? base.serverProxyLive,
    httpsOnly: base.httpsOnly,
    rateLimitKnown: base.rateLimitKnown,
    clientRespectsRateLimit: base.clientRespectsRateLimit,
    sendsUserIdentity: sendsUserIdentity ?? base.sendsUserIdentity,
    sendsWatchHistoryBeyondEpisode: base.sendsWatchHistoryBeyondEpisode,
    optInDefaultOff: base.optInDefaultOff,
    kidsIncognitoGateBeforeCall: base.kidsIncognitoGateBeforeCall,
    nsfwProvenSafeGate: base.nsfwProvenSafeGate,
    textSanitizedAndCapped: base.textSanitizedAndCapped,
    keywordFilteringAvailable: base.keywordFilteringAvailable,
    attributionRequired: base.attributionRequired,
    attributionImplemented: base.attributionImplemented,
    noSyntheticFallback: base.noSyntheticFallback,
    ownerApprovedSource: ownerApprovedSource ?? base.ownerApprovedSource,
  );
}

void main() {
  group('verdict sumber fail-closed', () {
    test('snapshot kosong jujur: tidak boleh daftar provider', () {
      final verdict = evaluateDanmakuSource(const DanmakuSourceSnapshot());
      expect(verdict.mayRegisterProductionProvider, isFalse);
      expect(
        verdict.blockers,
        containsAll(<DanmakuSourceBlocker>[
          DanmakuSourceBlocker.sourceIdMissing,
          DanmakuSourceBlocker.undocumentedOrScrapedApi,
          DanmakuSourceBlocker.termsForbidOrUnproven,
          DanmakuSourceBlocker.embeddedSecret,
          DanmakuSourceBlocker.sendsUserIdentity,
          DanmakuSourceBlocker.ownerApprovalMissing,
        ]),
      );
    });

    test('snapshot eksternal lengkap lolos nol pemblokir', () {
      final verdict = evaluateDanmakuSource(readyExternal());
      expect(verdict.blockers, isEmpty);
      expect(verdict.mayRegisterProductionProvider, isTrue);
    });

    test('secret tertanam selalu memblokir walau sisanya lengkap', () {
      final verdict = evaluateDanmakuSource(
        variant(credentialModel: DanmakuCredentialModel.embeddedSecret),
      );
      expect(verdict.mayRegisterProductionProvider, isFalse);
      expect(verdict.blockers, <DanmakuSourceBlocker>[
        DanmakuSourceBlocker.embeddedSecret,
      ]);
    });

    test('proxy server belum live memblokir model serverProxy', () {
      final verdict = evaluateDanmakuSource(variant(serverProxyLive: false));
      expect(verdict.blockers, <DanmakuSourceBlocker>[
        DanmakuSourceBlocker.serverProxyNotLive,
      ]);
    });

    test('mengirim identitas user memblokir', () {
      final verdict = evaluateDanmakuSource(variant(sendsUserIdentity: true));
      expect(verdict.blockers, <DanmakuSourceBlocker>[
        DanmakuSourceBlocker.sendsUserIdentity,
      ]);
    });

    test('tanpa persetujuan owner per sumber memblokir', () {
      final verdict =
          evaluateDanmakuSource(variant(ownerApprovedSource: false));
      expect(verdict.blockers, <DanmakuSourceBlocker>[
        DanmakuSourceBlocker.ownerApprovalMissing,
      ]);
    });

    test('impor berkas user butuh pengakuan hak + lokal saja', () {
      const snapshot = DanmakuSourceSnapshot(
        sourceId: 'impor',
        kind: DanmakuSourceKind.userImportedFile,
        credentialModel: DanmakuCredentialModel.none,
        sendsUserIdentity: false,
        sendsWatchHistoryBeyondEpisode: false,
        optInDefaultOff: true,
        kidsIncognitoGateBeforeCall: true,
        nsfwProvenSafeGate: true,
        textSanitizedAndCapped: true,
        keywordFilteringAvailable: true,
        attributionRequired: false,
        noSyntheticFallback: true,
        ownerApprovedSource: true,
      );
      final verdict = evaluateDanmakuSource(snapshot);
      expect(verdict.blockers, <DanmakuSourceBlocker>[
        DanmakuSourceBlocker.userRightsNotAcknowledged,
        DanmakuSourceBlocker.importedFileLeavesDevice,
      ]);
    });

    test('komunitas sendiri butuh moderasi/abuse/keamanan Anak', () {
      const snapshot = DanmakuSourceSnapshot(
        sourceId: 'komunitas',
        kind: DanmakuSourceKind.hutatsuCommunity,
        httpsOnly: true,
        credentialModel: DanmakuCredentialModel.none,
        sendsUserIdentity: false,
        sendsWatchHistoryBeyondEpisode: false,
        optInDefaultOff: true,
        kidsIncognitoGateBeforeCall: true,
        nsfwProvenSafeGate: true,
        textSanitizedAndCapped: true,
        keywordFilteringAvailable: true,
        attributionRequired: false,
        noSyntheticFallback: true,
        ownerApprovedSource: true,
      );
      final verdict = evaluateDanmakuSource(snapshot);
      expect(verdict.blockers, <DanmakuSourceBlocker>[
        DanmakuSourceBlocker.moderationPlanMissing,
        DanmakuSourceBlocker.abuseHandlingMissing,
        DanmakuSourceBlocker.kidsSafetyPlanMissing,
      ]);
    });
  });

  group('kandidat teraudit jujur', () {
    test('tidak ada kandidat yang boleh didaftarkan hari ini', () {
      expect(auditedDanmakuCandidates, isNotEmpty);
      for (final candidate in auditedDanmakuCandidates) {
        final verdict = evaluateDanmakuSource(candidate);
        expect(
          verdict.mayRegisterProductionProvider,
          isFalse,
          reason: '${candidate.sourceId} belum terbukti layak: '
              '${verdict.blockers}',
        );
        expect(verdict.blockers, isNotEmpty);
      }
    });

    test('kandidat API bertanda tangan terblokir proxy + ToS resmi', () {
      final candidate = auditedDanmakuCandidates
          .firstWhere((c) => c.sourceId == 'dandanplay-api');
      final verdict = evaluateDanmakuSource(candidate);
      expect(
        verdict.blockers,
        containsAll(<DanmakuSourceBlocker>[
          DanmakuSourceBlocker.termsForbidOrUnproven,
          DanmakuSourceBlocker.termsNotVerifiedOfficially,
          DanmakuSourceBlocker.serverProxyNotLive,
          DanmakuSourceBlocker.ownerApprovalMissing,
        ]),
      );
    });
  });

  group('dokumen keputusan di repo', () {
    test('DANMAKU-SOURCE-AUDIT.md jujur: registry kosong, tanpa karangan',
        () {
      final text = read('docs/DANMAKU-SOURCE-AUDIT.md');
      expect(text, contains('registry provider produksi'));
      expect(text, contains('kosong'));
      expect(text, contains('fail-closed'));
      // Klaim terlarang: danmaku nyata sudah tampil dari sumber mana pun.
      expect(text, isNot(contains('sudah menampilkan danmaku nyata')));
      expect(text, isNot(contains('provider produksi terpasang')));
    });

    test('modul gate tidak memegang endpoint atau kredensial', () {
      final text = read('lib/features/player/danmaku_source_gate.dart');
      expect(text, isNot(contains('http://')));
      expect(text, isNot(contains('https://')));
      expect(text.toLowerCase(), isNot(contains('appsecret')));
      expect(text.toLowerCase(), isNot(contains('api_key')));
    });
  });
}
