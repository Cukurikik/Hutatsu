// AY71: torrent network controls — explicit transport
// categories, fail-closed required-VPN gate, rate caps,
// DHT/LSD switches, versioned consent, upload speed shown.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_network_policy.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/torrent/torrent_service.dart';

void main() {
  group('required-VPN gate is fail-closed', () {
    test('off means every transport may run', () {
      for (final t in TorrentTransport.values) {
        expect(torrentVpnGate(requireVpn: false, transport: t).allowed,
            isTrue, reason: '$t');
      }
    });
    test('on means only a proven VPN may run', () {
      expect(
          torrentVpnGate(requireVpn: true, transport: TorrentTransport.vpn)
              .allowed,
          isTrue);
      for (final t in [
        TorrentTransport.unknown,
        TorrentTransport.direct,
        TorrentTransport.proxy,
        TorrentTransport.tor,
      ]) {
        final d = torrentVpnGate(requireVpn: true, transport: t);
        expect(d.allowed, isFalse, reason: '$t');
        expect(d.reason, isNotEmpty);
      }
    });
    test('Tor is a named category but no daemon is built', () {
      expect(TorrentTransport.values, contains(TorrentTransport.tor));
      expect(torrentTorDaemonBuilt, isFalse);
    });
  });

  group('rate caps', () {
    test('0 is unlimited, values clamp to the sane range', () {
      expect(clampTorrentLimitKbps(0), 0);
      expect(clampTorrentLimitKbps(-5), 0);
      expect(clampTorrentLimitKbps(512), 512);
      expect(clampTorrentLimitKbps(999999999), torrentLimitMaxKbps);
    });
  });

  group('prefs + versioned consent', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp();
      Hive.init(dir.path);
      await Hive.openBox(TorrentPrefs.boxName);
      await Hive.openBox(TorrentPrivacy.boxName);
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test('caps and switches default safe and round-trip', () async {
      final p = TorrentPrefs();
      expect(p.downloadLimitKbps, 0);
      expect(p.uploadLimitKbps, 0);
      expect(p.dhtEnabled, isTrue);
      expect(p.lsdEnabled, isFalse);
      expect(p.requireVpn, isFalse);
      await p.setDownloadLimitKbps(2048);
      await p.setUploadLimitKbps(-1);
      await p.setDhtEnabled(false);
      await p.setLsdEnabled(true);
      await p.setRequireVpn(true);
      expect(p.downloadLimitKbps, 2048);
      expect(p.uploadLimitKbps, 0);
      expect(p.dhtEnabled, isFalse);
      expect(p.lsdEnabled, isTrue);
      expect(p.requireVpn, isTrue);
    });

    test('consent records its version; other versions do not count',
        () async {
      final privacy = TorrentPrivacy(profileId: () => 'owner:p1');
      expect(privacy.consented, isFalse);
      await privacy.setConsented(true);
      expect(privacy.consented, isTrue);
      expect(
        Hive.box(TorrentPrivacy.boxName).get('p2pConsent:owner:p1'),
        TorrentPrivacy.currentConsentVersion,
      );
      // A future warning version must be re-accepted, and a
      // stale/foreign value never reads as consent.
      await Hive.box(TorrentPrivacy.boxName)
          .put('p2pConsent:owner:p1', TorrentPrivacy.currentConsentVersion + 1);
      expect(privacy.consented, isFalse);
      await Hive.box(TorrentPrivacy.boxName).put('p2pConsent:owner:p1', 'yes');
      expect(privacy.consented, isFalse);
      // Legacy bool consent was version 1, which is current.
      await Hive.box(TorrentPrivacy.boxName).put('p2pConsent:owner:p1', true);
      expect(privacy.consented, isTrue);
      await privacy.setConsented(false);
      expect(privacy.consented, isFalse);
    });
  });

  test('upload speed parses on both progress types, defaults 0', () {
    final s = TorrentProgress.fromMap({
      'id': 'x', 'state': 'ready', 'downSpeedBps': 1000, 'upSpeedBps': 250,
    });
    expect(s.upSpeedBps, 250);
    final d = TorrentDownloadProgress.fromMap({
      'id': 'y', 'status': 'downloading', 'downSpeedBps': 5,
    });
    expect(d.upSpeedBps, 0);
  });
}
