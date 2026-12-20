import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_offline_download.dart';

EchoOfflineKey key(String track, {String profile = 'p1'}) => EchoOfflineKey(
    profileId: profile, extensionKey: 'repo@ext', trackId: track);

EchoEnqueueRequest req(
  String track, {
  EchoDownloadOrigin origin = EchoDownloadOrigin.manual,
  bool installed = true,
  bool declared = true,
  bool incognito = false,
  int? estimated = 1000,
  String profile = 'p1',
}) =>
    EchoEnqueueRequest(
      key: key(track, profile: profile),
      origin: origin,
      extensionInstalledEnabled: installed,
      offlineDeclared: declared,
      activeProfileId: 'p1',
      incognito: incognito,
      estimatedBytes: estimated,
    );

EchoOfflineRecord rec(
  String track, {
  EchoDownloadOrigin origin = EchoDownloadOrigin.playlist,
  EchoDownloadStatus status = EchoDownloadStatus.ready,
  int? bytes = 1000,
  bool pinned = false,
  int? lastPlayed,
  String? hash = 'abc',
  int? licenseExpiry,
  bool withdrawn = false,
  String profile = 'p1',
}) =>
    EchoOfflineRecord(
      key: key(track, profile: profile),
      origin: origin,
      status: status,
      bytesTotal: bytes,
      bytesDone: bytes ?? 0,
      sha256Hex: hash,
      pinned: pinned,
      lastPlayedAtMs: lastPlayed,
      licenseExpiresAtMs: licenseExpiry,
      sourceWithdrawn: withdrawn,
    );

const open = EchoOfflinePolicy(gate: EchoOfflineGate(open: true));
const wifi = EchoNetworkKind.wifi;
const plentyFree = 10 * 1024 * 1024 * 1024;

EchoHoldReason? hold(EchoEnqueueRequest r,
        {List<EchoOfflineRecord> records = const [],
        EchoNetworkKind network = wifi,
        int free = plentyFree,
        EchoOfflinePolicy policy = open}) =>
    policy.enqueueHold(
        request: r, records: records, network: network, freeBytes: free);

void main() {
  group('EA5 gate + eligibility', () {
    test('gate closed by default refuses everything', () {
      expect(hold(req('t1'), policy: const EchoOfflinePolicy()),
          EchoHoldReason.gateClosed);
    });
    test('incognito never enqueues', () {
      expect(hold(req('t1', incognito: true)), EchoHoldReason.incognito);
    });
    test('profile mismatch refused', () {
      expect(hold(req('t1', profile: 'p2')),
          EchoHoldReason.profileMismatch);
    });
    test('extension missing/disabled refused', () {
      expect(hold(req('t1', installed: false)),
          EchoHoldReason.extensionUnavailable);
    });
    test('stream-only source without offline declaration refused', () {
      expect(hold(req('t1', declared: false)),
          EchoHoldReason.offlineNotDeclared);
    });
    test('eligible manual request allowed', () {
      expect(hold(req('t1')), isNull);
    });
  });

  group('EA5 dedupe + queue + network', () {
    test('already ready / already queued deduped per identity', () {
      expect(hold(req('t1'), records: [rec('t1')]),
          EchoHoldReason.alreadyReady);
      expect(
          hold(req('t1'),
              records: [rec('t1', status: EchoDownloadStatus.queued)]),
          EchoHoldReason.alreadyQueued);
      // Same track, other profile: not a duplicate.
      expect(hold(req('t1'), records: [rec('t1', profile: 'p2')]), isNull);
    });
    test('queue full holds', () {
      const p = EchoOfflinePolicy(
          gate: EchoOfflineGate(open: true), maxQueue: 1);
      expect(
          hold(req('t2'),
              records: [rec('t1', status: EchoDownloadStatus.queued)],
              policy: p),
          EchoHoldReason.queueFull);
    });
    test('metered and unknown network hold under wifi-only', () {
      expect(hold(req('t1'), network: EchoNetworkKind.metered),
          EchoHoldReason.meteredNetwork);
      expect(hold(req('t1'), network: EchoNetworkKind.unknown),
          EchoHoldReason.unknownNetwork);
    });
    test('low free space holds even manual', () {
      expect(hold(req('t1'), free: 1024), EchoHoldReason.lowFreeSpace);
    });
    test('startable honours concurrency, priority, network, gate', () {
      final records = [
        rec('s1',
            origin: EchoDownloadOrigin.smart,
            status: EchoDownloadStatus.queued),
        rec('m1',
            origin: EchoDownloadOrigin.manual,
            status: EchoDownloadStatus.queued),
        rec('p1x', status: EchoDownloadStatus.queued),
        rec('d1', status: EchoDownloadStatus.downloading),
      ];
      final start = open.startable(records: records, network: wifi);
      expect(start.map((r) => r.key.trackId), ['m1']);
      expect(
          open.startable(records: records, network: EchoNetworkKind.metered),
          isEmpty);
      expect(
          const EchoOfflinePolicy()
              .startable(records: records, network: wifi),
          isEmpty);
    });
  });

  group('EA5 cap + unknown size + eviction', () {
    const capped = EchoOfflinePolicy(
        gate: EchoOfflineGate(open: true), autoCapBytes: 1500);
    test('auto over cap holds, manual outside cap', () {
      final records = [rec('t1', bytes: 1000)];
      expect(
          hold(req('t2', origin: EchoDownloadOrigin.playlist),
              records: records, policy: capped),
          EchoHoldReason.capExceeded);
      expect(hold(req('t2'), records: records, policy: capped), isNull);
    });
    test('unknown size: one at a time, only provably under cap', () {
      expect(
          hold(req('t2', origin: EchoDownloadOrigin.smart, estimated: null),
              policy: capped),
          isNull);
      final unknownActive = [
        rec('t1', bytes: null, status: EchoDownloadStatus.downloading)
      ];
      expect(
          hold(req('t2', origin: EchoDownloadOrigin.smart, estimated: null),
              records: unknownActive, policy: capped),
          EchoHoldReason.unknownSizeHold);
      final atCap = [rec('t1', bytes: 1500)];
      expect(
          hold(req('t2', origin: EchoDownloadOrigin.smart, estimated: null),
              records: atCap, policy: capped),
          EchoHoldReason.unknownSizeHold);
    });
    test('eviction: auto unpinned LRU only, manual untouchable', () {
      final records = [
        rec('manual-old',
            origin: EchoDownloadOrigin.manual, bytes: 5000, lastPlayed: 1),
        rec('pinned', bytes: 1000, pinned: true, lastPlayed: 2),
        rec('recent', bytes: 1000, lastPlayed: 900),
        rec('stale', bytes: 1000, lastPlayed: 100),
        rec('never', bytes: 1000),
      ];
      final plan = capped.evictionPlan(records: records, profileId: 'p1');
      expect(plan.map((r) => r.key.trackId), ['never', 'stale', 'recent']);
    });
    test('under cap evicts nothing', () {
      expect(
          capped.evictionPlan(records: [rec('t1')], profileId: 'p1'),
          isEmpty);
    });
  });

  group('EA5 integrity + resume + library', () {
    test('completion requires exact size and matching hash', () {
      final bytes = utf8.encode('audio-bytes');
      final hash = sha256.convert(bytes).toString();
      expect(
          open.completionVerified(
              bytesReceived: bytes.length,
              declaredBytes: bytes.length,
              receivedBytes: bytes,
              declaredSha256Hex: hash),
          isTrue);
      expect(
          open.completionVerified(
              bytesReceived: bytes.length - 1,
              declaredBytes: bytes.length,
              receivedBytes: bytes,
              declaredSha256Hex: hash),
          isFalse);
      expect(
          open.completionVerified(
              bytesReceived: bytes.length,
              declaredBytes: bytes.length,
              receivedBytes: bytes,
              declaredSha256Hex: null),
          isFalse);
      expect(
          open.completionVerified(
              bytesReceived: bytes.length,
              declaredBytes: null,
              receivedBytes: bytes,
              declaredSha256Hex: hash),
          isFalse);
    });
    test('resume only with range + same etag', () {
      expect(
          open.canResume(
              bytesDone: 10,
              rangeSupported: true,
              storedEtag: 'e1',
              currentEtag: 'e1'),
          isTrue);
      expect(
          open.canResume(
              bytesDone: 10,
              rangeSupported: true,
              storedEtag: 'e1',
              currentEtag: 'e2'),
          isFalse);
      expect(
          open.canResume(
              bytesDone: 10,
              rangeSupported: false,
              storedEtag: 'e1',
              currentEtag: 'e1'),
          isFalse);
      expect(
          open.canResume(
              bytesDone: 0,
              rangeSupported: true,
              storedEtag: 'e1',
              currentEtag: 'e1'),
          isFalse);
    });
    test('library: only verified, in-licence, not withdrawn, own profile',
        () {
      final records = [
        rec('ok'),
        rec('nohash', hash: null),
        rec('expired', licenseExpiry: 1000),
        rec('withdrawn', withdrawn: true),
        rec('partial', status: EchoDownloadStatus.downloading),
        rec('other', profile: 'p2'),
      ];
      final lib = open.offlineLibrary(
          records: records, profileId: 'p1', nowMs: 2000);
      expect(lib.map((r) => r.key.trackId), ['ok']);
    });
    test('audit event carries hash only, no track text', () {
      final e = open.auditEvent(key('secret-track-id'), 'ready');
      expect(e.toString(), isNot(contains('secret-track-id')));
      expect(e['outcome'], 'ready');
    });
  });
}
