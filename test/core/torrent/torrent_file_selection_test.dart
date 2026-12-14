import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/public_https_url.dart';
import 'package:hutatsu/core/torrent/torrent_util.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _hash = '0123456789abcdef0123456789abcdef01234567';

void main() {
  test('valid info hash becomes an xt magnet', () {
    expect(buildTorrentMagnet(infoHash: _hash), 'magnet:?xt=urn:btih:$_hash');
    expect(
      buildTorrentMagnet(infoHash: _hash.toUpperCase()),
      'magnet:?xt=urn:btih:$_hash',
    );
  });

  test('file index is preserved, including zero', () {
    expect(buildTorrentMagnet(infoHash: _hash, fileIndex: 0), contains('so=0'));
    expect(buildTorrentMagnet(infoHash: _hash, fileIndex: 3), contains('so=3'));
    expect(buildTorrentMagnet(infoHash: _hash), isNot(contains('so=')));
  });

  test('only valid trackers are forwarded', () {
    final magnet = buildTorrentMagnet(
      infoHash: _hash,
      trackers: [
        'udp://tracker.example:1337/announce',
        'https://tracker.example/a',
        'ftp://bad.example/x',
        'not a url',
      ],
    )!;
    expect(
      magnet,
      contains(
        'tr=${Uri.encodeQueryComponent('udp://tracker.example:1337/announce')}',
      ),
    );
    expect(
      magnet,
      contains('tr=${Uri.encodeQueryComponent('https://tracker.example/a')}'),
    );
    expect(magnet, isNot(contains('ftp')));
  });

  test('malformed hashes and negative indexes are rejected', () {
    expect(buildTorrentMagnet(infoHash: 'nope'), isNull);
    expect(buildTorrentMagnet(infoHash: _hash, fileIndex: -1), isNull);
  });

  test('existing torrent detection is unchanged', () {
    expect(isTorrentUrl(WebUrl(buildTorrentMagnet(infoHash: _hash)!)), isTrue);
    expect(isTorrentUrl(WebUrl('https://x/a.torrent')), isTrue);
    expect(isTorrentUrl(WebUrl('https://x/a.m3u8')), isFalse);
  });

  test('LAN/loopback trackers are never forwarded (MEDIUM 5)', () {
    final magnet = buildTorrentMagnet(
      infoHash: _hash,
      trackers: [
        'udp://127.0.0.1:6969/announce',
        'udp://192.168.1.9/announce',
        'http://10.0.0.5/announce',
        'udp://localhost/announce',
        'udp://box.local/announce',
        'udp://[::1]/announce',
        'udp://user@tracker.example/announce',
        'udp://tracker.example:1337/announce',
      ],
    )!;
    expect(magnet, isNot(contains('127.0.0.1')));
    expect(magnet, isNot(contains('192.168')));
    expect(magnet, isNot(contains('10.0.0.5')));
    expect(magnet, isNot(contains('localhost')));
    expect(magnet, isNot(contains('box.local')));
    expect(magnet, isNot(contains('%3A%3A1'))); // [::1] encoded
    expect(magnet, isNot(contains('user%40')));
    expect(
      magnet,
      contains(
        'tr=${Uri.encodeQueryComponent('udp://tracker.example:1337/announce')}',
      ),
    );
    expect(isPublicTrackerUrl('udp://8.8.8.8:6969/announce'), isTrue);
    expect(isPublicTrackerUrl('udp://172.16.0.1/announce'), isFalse);
  });

  test('non-literal LAN hosts are never public (MEDIUM 5 re-review)', () {
    for (final tracker in [
      'udp://router/announce',
      'udp://nas/announce',
      'udp://nas.lan/announce',
      'https://files.home/announce',
      'udp://tracker.corp/announce',
      'udp://tracker.intranet/announce',
      'udp://nas.localdomain/announce',
      'https://files.private/announce',
      'udp://[64:ff9b::a9fe:a9fe]/announce',
      'udp://[64:ff9b::7f00:1]/announce',
      'udp://[64:ff9b:1::1]/announce',
      'udp://[::ffff:0:7f00:1]/announce',
    ]) {
      expect(isPublicTrackerUrl(tracker), isFalse, reason: tracker);
    }
    expect(
      isPublicTrackerUrl('udp://tracker.example.test:1337/announce'),
      isTrue,
    );
    // NAT64 embedding a public IPv4 stays public.
    expect(isPublicTrackerUrl('udp://[64:ff9b::808:808]/announce'), isTrue);
    // The metadata/.torrent boundary shares the same host rule.
    expect(isPublicHttpsUrl(Uri.parse('https://nas/a.torrent')), isFalse);
    expect(isPublicHttpsUrl(Uri.parse('https://a.lan/a.torrent')), isFalse);
    expect(
      isPublicHttpsUrl(Uri.parse('https://a.localdomain/a.torrent')),
      isFalse,
    );
    expect(isPublicHttpsUrl(Uri.parse('https://a.private/a.torrent')), isFalse);
    expect(
      isPublicHttpsUrl(Uri.parse('https://[64:ff9b::a9fe:a9fe]/a.torrent')),
      isFalse,
    );
    expect(
      isPublicHttpsUrl(Uri.parse('https://example.test/a.torrent')),
      isTrue,
    );
  });

  test('tracker cap applies after LAN filtering, not before', () {
    final magnet = buildTorrentMagnet(
      infoHash: _hash,
      trackers: [
        for (var i = 0; i < 25; i++) 'udp://192.168.1.$i/announce',
        'udp://tracker.example.test/announce',
      ],
    )!;
    expect(
      magnet,
      contains(
        'tr=${Uri.encodeQueryComponent('udp://tracker.example.test/announce')}',
      ),
    );
    expect(magnet, isNot(contains('192.168')));
  });
}
