import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';

void main() {
  test('siklus185 mistyped native payload fails closed per field', () {
    final p = TorrentDownloadProgress.fromMap({
      'id': 42,
      'status': true,
      'progress': 'half',
      'peers': 'many',
      'downSpeedBps': null,
      'filePath': 7,
      'error': ['boom'],
    });
    expect(p.id, '');
    expect(p.status, 'queued');
    expect(p.progress, 0);
    expect(p.peers, 0);
    expect(p.downSpeedBps, 0);
    expect(p.filePath, isNull);
    expect(p.error, isNull);
  });

  test('siklus185 non-finite negative and over-range fail closed', () {
    final p = TorrentDownloadProgress.fromMap({
      'id': 'x',
      'status': 'downloading',
      'progress': 1.5,
      'peers': double.infinity,
      'downSpeedBps': -5,
      'filePath': 'content://x',
      'error': 'e',
    });
    expect(p.progress, 0);
    expect(p.peers, 0);
    expect(p.downSpeedBps, 0);
    final q = TorrentDownloadProgress.fromMap({
      'progress': double.nan,
      'peers': -1,
      'downSpeedBps': double.negativeInfinity,
    });
    expect(q.progress, 0);
    expect(q.peers, 0);
    expect(q.downSpeedBps, 0);
  });

  test('siklus185 valid values preserved exactly', () {
    for (final v in [0.0, 0.5, 1.0]) {
      final p = TorrentDownloadProgress.fromMap({
        'id': 'y',
        'status': 'copying',
        'progress': v,
        'peers': 12,
        'downSpeedBps': 999,
        'filePath': 'content://y',
        'error': null,
      });
      expect(p.id, 'y');
      expect(p.status, 'copying');
      expect(p.progress, v);
      expect(p.peers, 12);
      expect(p.downSpeedBps, 999);
      expect(p.filePath, 'content://y');
      expect(p.error, isNull);
    }
  });
}
