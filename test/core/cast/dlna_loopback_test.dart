import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/dlna_loopback.dart';

void main() {
  group('loopback host', () {
    test('menerima 127/8, ::1, localhost', () {
      for (final host in [
        '127.0.0.1',
        '127.9.8.7',
        '::1',
        '[::1]',
        'localhost',
        'LOCALHOST.',
      ]) {
        expect(isDlnaLoopbackHost(host), isTrue, reason: host);
      }
    });
    test('menolak LAN, publik, alias numerik', () {
      for (final host in [
        '192.168.1.5',
        '10.0.0.1',
        '8.8.8.8',
        '0x7f000001',
        '2130706433',
        '0177.0.0.1',
        '127.0.0.256',
        '127.0.0',
        'example.com',
        '',
      ]) {
        expect(isDlnaLoopbackHost(host), isFalse, reason: host);
      }
    });
  });

  group('SSDP', () {
    test('M-SEARCH bentuk benar', () {
      final search = buildDlnaMSearch();
      expect(search, startsWith('M-SEARCH * HTTP/1.1\r\n'));
      expect(search, contains('ST: $dlnaMediaRendererDeviceType'));
    });
    test('parse respons loopback', () {
      final parsed = parseDlnaSsdpResponse(
        buildDlnaSsdpResponse(
          location: Uri.parse('http://127.0.0.1:49152/description.xml'),
          usn: 'uuid:abc::urn:schemas-upnp-org:device:MediaRenderer:1',
        ),
      );
      expect(parsed.location.port, 49152);
      expect(parsed.searchTarget, dlnaMediaRendererDeviceType);
    });
    test('LOCATION non-loopback ditolak', () {
      expect(
        () => parseDlnaSsdpResponse(
          'HTTP/1.1 200 OK\r\n'
          'LOCATION: http://192.168.1.5/description.xml\r\n'
          'ST: $dlnaMediaRendererDeviceType\r\n'
          'USN: uuid:abc\r\n\r\n',
        ),
        throwsA(isA<DlnaException>()),
      );
    });
    test('status bukan 200, ST asing, LOCATION ganda ditolak', () {
      expect(
        () => parseDlnaSsdpResponse('HTTP/1.1 404 Nope\r\n\r\n'),
        throwsA(isA<DlnaException>()),
      );
      expect(
        () => parseDlnaSsdpResponse(
          'HTTP/1.1 200 OK\r\nLOCATION: http://127.0.0.1/d.xml\r\n'
          'ST: urn:asing\r\nUSN: uuid:abc\r\n\r\n',
        ),
        throwsA(isA<DlnaException>()),
      );
      expect(
        () => parseDlnaSsdpResponse(
          'HTTP/1.1 200 OK\r\nLOCATION: http://127.0.0.1/a.xml\r\n'
          'LOCATION: http://127.0.0.1/b.xml\r\n'
          'ST: $dlnaMediaRendererDeviceType\r\nUSN: uuid:abc\r\n\r\n',
        ),
        throwsA(isA<DlnaException>()),
      );
    });
    test('respons kegedean ditolak', () {
      expect(
        () => parseDlnaSsdpResponse('HTTP/1.1 200 OK\r\n${'x' * 9000}'),
        throwsA(isA<DlnaException>()),
      );
    });
  });

  group('deskripsi perangkat', () {
    const xml = '<?xml version="1.0"?><root><device>'
        '<friendlyName>TV &amp; Ruang&#33;</friendlyName>'
        '<serviceList>'
        '<service><serviceType>urn:schemas-upnp-org:service:RenderingControl:1</serviceType>'
        '<controlURL>/rendering</controlURL></service>'
        '<service><serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>'
        '<controlURL>/avtransport</controlURL>'
        '<eventSubURL>/avtransport/events</eventSubURL></service>'
        '</serviceList></device></root>';
    test('menemukan AVTransport, bukan layanan pertama', () {
      final description = parseDlnaDeviceDescription(
        xml,
        Uri.parse('http://127.0.0.1:8080/description.xml'),
      );
      expect(description.friendlyName, 'TV & Ruang!');
      expect(description.controlUrl.path, '/avtransport');
      expect(description.eventSubUrl?.path, '/avtransport/events');
    });
    test('XXE/DTD ditolak', () {
      expect(
        () => parseDlnaDeviceDescription(
          '<!DOCTYPE root [<!ENTITY xxe SYSTEM "file:///etc/passwd">]>$xml',
          Uri.parse('http://127.0.0.1/description.xml'),
        ),
        throwsA(isA<DlnaException>()),
      );
    });
    test('controlURL absolut non-loopback ditolak', () {
      expect(
        () => parseDlnaDeviceDescription(
          xml.replaceAll('/avtransport', 'http://192.168.1.5/avtransport'),
          Uri.parse('http://127.0.0.1/description.xml'),
        ),
        throwsA(isA<DlnaException>()),
      );
    });
    test('tanpa AVTransport ditolak', () {
      expect(
        () => parseDlnaDeviceDescription(
          '<root><device><friendlyName>TV</friendlyName></device></root>',
          Uri.parse('http://127.0.0.1/description.xml'),
        ),
        throwsA(isA<DlnaException>()),
      );
    });
  });

  group('SOAP + waktu', () {
    test('format/parse waktu DLNA', () {
      expect(formatDlnaTime(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
      expect(parseDlnaTime('1:02:03'), const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(() => parseDlnaTime('-1:00:00'), throwsA(isA<DlnaException>()));
      expect(() => parseDlnaTime('0:99:00'), throwsA(isA<DlnaException>()));
      expect(
        () => formatDlnaTime(const Duration(seconds: -1)),
        throwsA(isA<DlnaException>()),
      );
    });
    test('SetURI meng-escape judul dan menolak media non-loopback', () {
      final soap = buildDlnaSetUriSoap(
        uri: Uri.parse('http://127.0.0.1:9000/video.mp4'),
        title: 'A <B> & "C"',
      );
      expect(soap, contains('SetAVTransportURI'));
      expect(soap, isNot(contains('<B>')));
      expect(soap, contains('&amp;lt;B&amp;gt;'));
      expect(
        () => buildDlnaSetUriSoap(
          uri: Uri.parse('http://192.168.1.5/video.mp4'),
        ),
        throwsA(isA<DlnaException>()),
      );
    });
    test('judul null tidak masuk metadata', () {
      final soap = buildDlnaSetUriSoap(
        uri: Uri.parse('http://127.0.0.1/video.mp4'),
      );
      expect(soap, isNot(contains('dc:title')));
    });
    test('parse posisi + status transport', () {
      final position = parseDlnaPositionInfo(
        '<GetPositionInfoResponse><TrackDuration>0:24:00</TrackDuration>'
        '<RelTime>0:05:30</RelTime>'
        '<TrackURI>http://127.0.0.1/v.mp4</TrackURI></GetPositionInfoResponse>',
      );
      expect(position.relTime, const Duration(minutes: 5, seconds: 30));
      expect(position.trackDuration, const Duration(minutes: 24));
      expect(
        parseDlnaTransportState(
          '<CurrentTransportState>PLAYING</CurrentTransportState>',
        ),
        'PLAYING',
      );
      expect(
        () => parseDlnaTransportState(
          '<CurrentTransportState>NGACO</CurrentTransportState>',
        ),
        throwsA(isA<DlnaException>()),
      );
    });
    test('SOAP fault jadi DlnaException berkode', () {
      expect(
        () => parseDlnaPositionInfo(
          '<s:Fault><faultstring>UPnPError</faultstring>'
          '<errorCode>701</errorCode></s:Fault>',
        ),
        throwsA(
          isA<DlnaException>().having((e) => e.code, 'code', 'soapFault'),
        ),
      );
    });
    test('klien menolak controlURL non-loopback di konstruktor', () {
      expect(
        () => DlnaLoopbackClient(Uri.parse('http://192.168.1.5/avtransport')),
        throwsA(isA<DlnaException>()),
      );
    });
  });

  group('harness loopback ujung-ke-ujung', () {
    test('discovery UDP + deskripsi + transport SOAP', () async {
      final renderer = await DlnaLoopbackRenderer.start();
      addTearDown(renderer.close);

      final found = await discoverDlnaLoopback(ssdpPort: renderer.ssdpPort);
      expect(found.location, renderer.descriptionUrl);

      final description = await fetchDlnaLoopbackDescription(found.location);
      expect(description.friendlyName, 'Hutatsu Loopback Renderer');
      expect(description.controlUrl, renderer.controlUrl);

      final client = DlnaLoopbackClient(description.controlUrl);
      addTearDown(client.close);
      expect(await client.transportState(), 'NO_MEDIA_PRESENT');

      await client.setUri(
        uri: Uri.parse('http://127.0.0.1:9000/video.mp4'),
        title: 'Episode Uji',
      );
      expect(renderer.currentTitle, 'Episode Uji');
      await client.play();
      expect(await client.transportState(), 'PLAYING');
      await client.seek(const Duration(minutes: 5, seconds: 30));
      final position = await client.positionInfo();
      expect(position.relTime, const Duration(minutes: 5, seconds: 30));
      expect(position.trackDuration, const Duration(minutes: 24));
      await client.pause();
      expect(await client.transportState(), 'PAUSED_PLAYBACK');
      await client.stop();
      expect(renderer.position, Duration.zero);
      expect(
        renderer.actions,
        containsAllInOrder(<String>[
          'SetAVTransportURI',
          'Play',
          'Seek',
          'GetPositionInfo',
          'Pause',
          'Stop',
        ]),
      );
    });
    test('renderer menolak bind non-loopback', () async {
      await expectLater(
        DlnaLoopbackRenderer.start(
          bindAddress: InternetAddress('192.168.1.5'),
        ),
        throwsA(isA<DlnaException>()),
      );
    });
    test('discovery menolak target non-loopback', () async {
      await expectLater(
        discoverDlnaLoopback(
          ssdpPort: 1900,
          address: InternetAddress('192.168.1.5'),
        ),
        throwsA(isA<DlnaException>()),
      );
    });
  });
}
