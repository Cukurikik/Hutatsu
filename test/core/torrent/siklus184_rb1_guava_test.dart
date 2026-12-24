import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/torrent/torrent_service.dart';

void main() {
  group('pin184 TorrentProgress.fromMap payload korup fail-closed', () {
    test('mistyped/non-finite tidak throw, field korup jadi 0/kosong', () {
      final p = TorrentProgress.fromMap(<dynamic, dynamic>{
        'id': 42,
        'state': 7,
        'bufferPct': double.nan,
        'peers': double.infinity,
        'downSpeedBps': 'cepat',
        'error': 500,
      });
      expect(p.id, '');
      expect(p.state, TorrentState.finding);
      expect(p.bufferPct, 0);
      expect(p.peers, 0);
      expect(p.downSpeedBps, 0);
      expect(p.error, isNull);
    });

    test('negatif dan bufferPct >1 jadi 0, nilai sah persis dipertahankan',
        () {
      final bad = TorrentProgress.fromMap(<dynamic, dynamic>{
        'id': 'abc',
        'state': 'buffering',
        'bufferPct': 1.5,
        'peers': -3,
        'downSpeedBps': -1000,
      });
      expect(bad.bufferPct, 0);
      expect(bad.peers, 0);
      expect(bad.downSpeedBps, 0);

      final neg = TorrentProgress.fromMap(<dynamic, dynamic>{
        'bufferPct': -0.25,
      });
      expect(neg.bufferPct, 0);

      final good = TorrentProgress.fromMap(<dynamic, dynamic>{
        'id': 'abc',
        'state': 'ready',
        'bufferPct': 0.5,
        'peers': 3,
        'downSpeedBps': 1000,
        'error': 'x',
      });
      expect(good.id, 'abc');
      expect(good.state, TorrentState.ready);
      expect(good.bufferPct, 0.5);
      expect(good.peers, 3);
      expect(good.downSpeedBps, 1000);
      expect(good.error, 'x');

      final edge = TorrentProgress.fromMap(<dynamic, dynamic>{
        'bufferPct': 1,
        'peers': 0,
        'downSpeedBps': 0,
      });
      expect(edge.bufferPct, 1);
      expect(edge.peers, 0);
      expect(edge.downSpeedBps, 0);
    });
  });
}
