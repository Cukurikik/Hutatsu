/// Harness DLNA/UPnP loopback: discovery SSDP + transport AVTransport
/// yang hanya bicara ke 127.0.0.0/8 / ::1 / localhost.
///
/// Tujuan ronde ini bukan cast DLNA produksi (jalur itu milik adapter
/// cast yang sudah PASS di branch lain), melainkan harness teruji:
/// parser SSDP/deskripsi perangkat/SOAP yang fail-closed (XXE, ukuran,
/// alamat non-loopback ditolak) plus renderer palsu loopback supaya
/// discovery + transport bisa dibuktikan ujung-ke-ujung di test tanpa
/// jaringan keluar nyata. Klien di sini menolak host non-loopback di
/// konstruktor — tidak ada jalur harness ini menyentuh LAN/internet.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

const int dlnaMaxSsdpBytes = 8192;
const int dlnaMaxDescriptionBytes = 256 * 1024;
const int dlnaMaxSoapBytes = 256 * 1024;
const String dlnaAvTransportServiceType =
    'urn:schemas-upnp-org:service:AVTransport:1';
const String dlnaMediaRendererDeviceType =
    'urn:schemas-upnp-org:device:MediaRenderer:1';

class DlnaException implements Exception {
  const DlnaException(this.code, [this.detail = '']);
  final String code;
  final String detail;
  @override
  String toString() => 'DlnaException($code${detail.isEmpty ? '' : ': $detail'})';
}

/// Hanya loopback: 127.0.0.0/8, ::1, localhost (dengan titik akhir).
bool isDlnaLoopbackHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('[') && h.endsWith(']')) h = h.substring(1, h.length - 1);
  if (h.endsWith('.')) h = h.substring(0, h.length - 1);
  if (h == 'localhost' || h == '::1') return true;
  final parts = h.split('.');
  if (parts.length != 4) return false;
  final octets = <int>[];
  for (final part in parts) {
    // Tolak leading-zero/hex/integer-alias: hanya desimal polos.
    if (part.isEmpty || part.length > 3) return false;
    if (part.length > 1 && part.startsWith('0')) return false;
    final value = int.tryParse(part);
    if (value == null || value < 0 || value > 255) return false;
    if (value.toString() != part) return false;
    octets.add(value);
  }
  return octets.first == 127;
}

void requireDlnaLoopbackUri(Uri uri, String what) {
  if (uri.scheme != 'http') {
    throw DlnaException('scheme', '$what must be http loopback');
  }
  if (!isDlnaLoopbackHost(uri.host)) {
    throw DlnaException('nonLoopback', '$what host is not loopback');
  }
  if (uri.userInfo.isNotEmpty) {
    throw DlnaException('userInfo', '$what must not carry credentials');
  }
}

// ---------------------------------------------------------------------------
// SSDP
// ---------------------------------------------------------------------------

/// M-SEARCH unicast untuk harness (multicast produksi bukan cakupan).
String buildDlnaMSearch({String target = dlnaMediaRendererDeviceType}) {
  return 'M-SEARCH * HTTP/1.1\r\n'
      'HOST: 127.0.0.1:1900\r\n'
      'MAN: "ssdp:discover"\r\n'
      'MX: 1\r\n'
      'ST: $target\r\n'
      '\r\n';
}

class DlnaSsdpResponse {
  const DlnaSsdpResponse({
    required this.location,
    required this.usn,
    required this.searchTarget,
  });
  final Uri location;
  final String usn;
  final String searchTarget;
}

/// Parse respons SSDP. Fail-closed: ukuran, status 200, LOCATION http
/// loopback (harness), ST MediaRenderer/AVTransport, tanpa header
/// duplikat LOCATION.
DlnaSsdpResponse parseDlnaSsdpResponse(String raw) {
  if (raw.length > dlnaMaxSsdpBytes) {
    throw const DlnaException('oversized', 'ssdp response too large');
  }
  final lines = raw.split(RegExp(r'\r\n|\n'));
  if (lines.isEmpty || !lines.first.startsWith('HTTP/1.1 200')) {
    throw const DlnaException('status', 'not a 200 ssdp response');
  }
  final headers = <String, String>{};
  for (final line in lines.skip(1)) {
    if (line.isEmpty) break;
    final colon = line.indexOf(':');
    if (colon <= 0) throw const DlnaException('header', 'malformed header');
    final name = line.substring(0, colon).trim().toLowerCase();
    final value = line.substring(colon + 1).trim();
    if (name == 'location' && headers.containsKey(name)) {
      throw const DlnaException('header', 'duplicate LOCATION');
    }
    headers[name] = value;
  }
  final locationRaw = headers['location'];
  if (locationRaw == null || locationRaw.isEmpty) {
    throw const DlnaException('location', 'missing LOCATION');
  }
  final location = Uri.tryParse(locationRaw);
  if (location == null) {
    throw const DlnaException('location', 'unparseable LOCATION');
  }
  requireDlnaLoopbackUri(location, 'LOCATION');
  final st = headers['st'] ?? '';
  if (st != dlnaMediaRendererDeviceType &&
      st != dlnaAvTransportServiceType &&
      st != 'upnp:rootdevice') {
    throw const DlnaException('searchTarget', 'unexpected ST');
  }
  final usn = headers['usn'] ?? '';
  if (usn.isEmpty || usn.length > 256) {
    throw const DlnaException('usn', 'missing/oversized USN');
  }
  return DlnaSsdpResponse(location: location, usn: usn, searchTarget: st);
}

String buildDlnaSsdpResponse({
  required Uri location,
  required String usn,
  String searchTarget = dlnaMediaRendererDeviceType,
}) {
  requireDlnaLoopbackUri(location, 'LOCATION');
  return 'HTTP/1.1 200 OK\r\n'
      'CACHE-CONTROL: max-age=1800\r\n'
      'LOCATION: $location\r\n'
      'ST: $searchTarget\r\n'
      'USN: $usn\r\n'
      '\r\n';
}

// ---------------------------------------------------------------------------
// Deskripsi perangkat
// ---------------------------------------------------------------------------

class DlnaDeviceDescription {
  const DlnaDeviceDescription({
    required this.friendlyName,
    required this.controlUrl,
    required this.eventSubUrl,
  });
  final String friendlyName;
  final Uri controlUrl;
  final Uri? eventSubUrl;
}

String dlnaXmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String dlnaXmlUnescape(String value) => value
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      if (code == null || code < 0 || code > 0x10FFFF) return '';
      return String.fromCharCode(code);
    })
    .replaceAll('&amp;', '&');

String _cleanLabel(String raw) {
  final unescaped = dlnaXmlUnescape(raw);
  final cleaned = unescaped
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F\u202A-\u202E\u2066-\u2069]'), '')
      .trim();
  return cleaned.length > 80 ? cleaned.substring(0, 80) : cleaned;
}

String? _tagText(String xml, String tag) {
  final match = RegExp(
    '<$tag(?:\\s[^>]*)?>([\\s\\S]*?)</$tag>',
    caseSensitive: false,
  ).firstMatch(xml);
  return match?.group(1)?.trim();
}

/// Parse deskripsi UPnP dan temukan layanan AVTransport.
/// DTD/ENTITY ditolak (XXE), controlURL wajib http loopback sesudah
/// resolve terhadap URLBase/LOCATION.
DlnaDeviceDescription parseDlnaDeviceDescription(String xml, Uri location) {
  requireDlnaLoopbackUri(location, 'description location');
  if (xml.length > dlnaMaxDescriptionBytes) {
    throw const DlnaException('oversized', 'description too large');
  }
  final upper = xml.toUpperCase();
  if (upper.contains('<!DOCTYPE') || upper.contains('<!ENTITY')) {
    throw const DlnaException('dtd', 'DTD/entities are refused');
  }
  final friendly = _cleanLabel(_tagText(xml, 'friendlyName') ?? '');
  if (friendly.isEmpty) {
    throw const DlnaException('friendlyName', 'missing friendlyName');
  }
  final urlBaseRaw = _tagText(xml, 'URLBase');
  final base = (urlBaseRaw == null || urlBaseRaw.isEmpty)
      ? location
      : location.resolve(urlBaseRaw);

  // Cari blok <service> yang serviceType-nya AVTransport.
  String? controlRaw;
  String? eventRaw;
  for (final service in RegExp(
    r'<service(?:\s[^>]*)?>([\s\S]*?)</service>',
    caseSensitive: false,
  ).allMatches(xml)) {
    final block = service.group(1)!;
    final type = _tagText(block, 'serviceType') ?? '';
    if (type == dlnaAvTransportServiceType) {
      controlRaw = _tagText(block, 'controlURL');
      eventRaw = _tagText(block, 'eventSubURL');
      break;
    }
  }
  if (controlRaw == null || controlRaw.isEmpty) {
    throw const DlnaException('avTransport', 'no AVTransport controlURL');
  }
  final controlUrl = base.resolve(controlRaw);
  requireDlnaLoopbackUri(controlUrl, 'controlURL');
  Uri? eventSubUrl;
  if (eventRaw != null && eventRaw.isNotEmpty) {
    eventSubUrl = base.resolve(eventRaw);
    requireDlnaLoopbackUri(eventSubUrl, 'eventSubURL');
  }
  return DlnaDeviceDescription(
    friendlyName: friendly,
    controlUrl: controlUrl,
    eventSubUrl: eventSubUrl,
  );
}

// ---------------------------------------------------------------------------
// AVTransport SOAP
// ---------------------------------------------------------------------------

/// H:MM:SS DLNA. Negatif/overflow ditolak.
String formatDlnaTime(Duration value) {
  if (value < Duration.zero) {
    throw const DlnaException('time', 'negative duration');
  }
  final totalSeconds = value.inSeconds;
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

Duration parseDlnaTime(String raw) {
  final match = RegExp(r'^(\d{1,3}):([0-5]\d):([0-5]\d)$').firstMatch(raw.trim());
  if (match == null) throw DlnaException('time', 'bad DLNA time: $raw');
  return Duration(
    hours: int.parse(match.group(1)!),
    minutes: int.parse(match.group(2)!),
    seconds: int.parse(match.group(3)!),
  );
}

String _soapEnvelope(String action, String inner) {
  return '<?xml version="1.0" encoding="utf-8"?>'
      '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
      's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
      '<s:Body><u:$action xmlns:u="$dlnaAvTransportServiceType">'
      '$inner</u:$action></s:Body></s:Envelope>';
}

/// DIDL-Lite minimal. Judul hanya disertakan bila host mengizinkan
/// (gate metadata) — harness tidak memutuskan sendiri.
String buildDlnaDidlMetadata({required Uri uri, String? title}) {
  final titleTag = (title == null || title.isEmpty)
      ? ''
      : '<dc:title>${dlnaXmlEscape(title)}</dc:title>';
  return '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
      '<item id="0" parentID="-1" restricted="1">$titleTag'
      '<upnp:class>object.item.videoItem</upnp:class>'
      '<res>${dlnaXmlEscape(uri.toString())}</res>'
      '</item></DIDL-Lite>';
}

String buildDlnaSetUriSoap({required Uri uri, String? title}) {
  // URI media untuk renderer loopback harness wajib loopback juga:
  // harness tidak boleh menyuruh renderer mengambil jaringan keluar.
  requireDlnaLoopbackUri(uri, 'media uri');
  final metadata = buildDlnaDidlMetadata(uri: uri, title: title);
  return _soapEnvelope(
    'SetAVTransportURI',
    '<InstanceID>0</InstanceID>'
        '<CurrentURI>${dlnaXmlEscape(uri.toString())}</CurrentURI>'
        '<CurrentURIMetaData>${dlnaXmlEscape(metadata)}</CurrentURIMetaData>',
  );
}

String buildDlnaPlaySoap() =>
    _soapEnvelope('Play', '<InstanceID>0</InstanceID><Speed>1</Speed>');
String buildDlnaPauseSoap() =>
    _soapEnvelope('Pause', '<InstanceID>0</InstanceID>');
String buildDlnaStopSoap() =>
    _soapEnvelope('Stop', '<InstanceID>0</InstanceID>');
String buildDlnaSeekSoap(Duration target) => _soapEnvelope(
  'Seek',
  '<InstanceID>0</InstanceID><Unit>REL_TIME</Unit>'
      '<Target>${formatDlnaTime(target)}</Target>',
);
String buildDlnaGetPositionInfoSoap() =>
    _soapEnvelope('GetPositionInfo', '<InstanceID>0</InstanceID>');
String buildDlnaGetTransportInfoSoap() =>
    _soapEnvelope('GetTransportInfo', '<InstanceID>0</InstanceID>');

class DlnaPositionInfo {
  const DlnaPositionInfo({
    required this.trackDuration,
    required this.relTime,
    required this.trackUri,
  });
  final Duration trackDuration;
  final Duration relTime;
  final String trackUri;
}

void _rejectSoapFault(String xml) {
  if (xml.length > dlnaMaxSoapBytes) {
    throw const DlnaException('oversized', 'soap response too large');
  }
  final upper = xml.toUpperCase();
  if (upper.contains('<!DOCTYPE') || upper.contains('<!ENTITY')) {
    throw const DlnaException('dtd', 'DTD/entities are refused');
  }
  if (xml.contains('Fault') && xml.contains('faultstring')) {
    final code = _tagText(xml, 'errorCode') ?? 'unknown';
    throw DlnaException('soapFault', 'renderer fault $code');
  }
}

DlnaPositionInfo parseDlnaPositionInfo(String xml) {
  _rejectSoapFault(xml);
  final durationRaw = _tagText(xml, 'TrackDuration');
  final relRaw = _tagText(xml, 'RelTime');
  if (durationRaw == null || relRaw == null) {
    throw const DlnaException('position', 'missing TrackDuration/RelTime');
  }
  return DlnaPositionInfo(
    trackDuration: parseDlnaTime(durationRaw),
    relTime: parseDlnaTime(relRaw),
    trackUri: dlnaXmlUnescape(_tagText(xml, 'TrackURI') ?? ''),
  );
}

String parseDlnaTransportState(String xml) {
  _rejectSoapFault(xml);
  final state = _tagText(xml, 'CurrentTransportState') ?? '';
  const known = {
    'PLAYING',
    'PAUSED_PLAYBACK',
    'STOPPED',
    'TRANSITIONING',
    'NO_MEDIA_PRESENT',
  };
  if (!known.contains(state)) {
    throw DlnaException('transportState', 'unknown state: $state');
  }
  return state;
}

// ---------------------------------------------------------------------------
// Klien loopback + renderer harness
// ---------------------------------------------------------------------------

/// Klien AVTransport yang hanya bisa bicara ke loopback.
class DlnaLoopbackClient {
  DlnaLoopbackClient(this.controlUrl, {HttpClient? httpClient})
    : _http = httpClient ?? HttpClient() {
    requireDlnaLoopbackUri(controlUrl, 'controlURL');
  }

  final Uri controlUrl;
  final HttpClient _http;

  Future<String> _post(String action, String body) async {
    final request = await _http
        .postUrl(controlUrl)
        .timeout(const Duration(seconds: 5));
    request.headers.set(HttpHeaders.contentTypeHeader, 'text/xml; charset="utf-8"');
    request.headers.set(
      'SOAPACTION',
      '"$dlnaAvTransportServiceType#$action"',
    );
    request.write(body);
    final response = await request.close().timeout(
      const Duration(seconds: 5),
    );
    final text = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 5));
    if (text.length > dlnaMaxSoapBytes) {
      throw const DlnaException('oversized', 'soap response too large');
    }
    if (response.statusCode != 200) {
      _rejectSoapFault(text);
      throw DlnaException('http', 'status ${response.statusCode}');
    }
    _rejectSoapFault(text);
    return text;
  }

  Future<void> setUri({required Uri uri, String? title}) =>
      _post('SetAVTransportURI', buildDlnaSetUriSoap(uri: uri, title: title));
  Future<void> play() => _post('Play', buildDlnaPlaySoap());
  Future<void> pause() => _post('Pause', buildDlnaPauseSoap());
  Future<void> stop() => _post('Stop', buildDlnaStopSoap());
  Future<void> seek(Duration target) =>
      _post('Seek', buildDlnaSeekSoap(target));
  Future<DlnaPositionInfo> positionInfo() async =>
      parseDlnaPositionInfo(
        await _post('GetPositionInfo', buildDlnaGetPositionInfoSoap()),
      );
  Future<String> transportState() async => parseDlnaTransportState(
    await _post('GetTransportInfo', buildDlnaGetTransportInfoSoap()),
  );

  void close() => _http.close(force: true);
}

/// Renderer DLNA palsu untuk test: HTTP loopback (deskripsi + SOAP)
/// dan UDP loopback unicast (SSDP). Bind non-loopback ditolak.
class DlnaLoopbackRenderer {
  DlnaLoopbackRenderer._(this._server, this._udp, this.friendlyName);

  final HttpServer _server;
  final RawDatagramSocket _udp;
  final String friendlyName;

  /// Aksi SOAP yang diterima, berurutan (bukti test).
  final List<String> actions = <String>[];
  Uri? currentUri;
  String? currentTitle;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = const Duration(minutes: 24);

  Uri get descriptionUrl =>
      Uri.parse('http://127.0.0.1:${_server.port}/description.xml');
  Uri get controlUrl =>
      Uri.parse('http://127.0.0.1:${_server.port}/avtransport');
  int get ssdpPort => _udp.port;
  String get usn => 'uuid:hutatsu-loopback-renderer::'
      '$dlnaMediaRendererDeviceType';

  static Future<DlnaLoopbackRenderer> start({
    String friendlyName = 'Hutatsu Loopback Renderer',
    InternetAddress? bindAddress,
  }) async {
    final address = bindAddress ?? InternetAddress.loopbackIPv4;
    if (!address.isLoopback) {
      throw const DlnaException('nonLoopback', 'renderer bind must loopback');
    }
    final server = await HttpServer.bind(address, 0);
    final udp = await RawDatagramSocket.bind(address, 0);
    final renderer = DlnaLoopbackRenderer._(server, udp, friendlyName);
    server.listen(renderer._handleHttp);
    udp.listen(renderer._handleUdp);
    return renderer;
  }

  void _handleUdp(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final datagram = _udp.receive();
    if (datagram == null) return;
    final text = utf8.decode(datagram.data, allowMalformed: true);
    if (!text.startsWith('M-SEARCH')) return;
    // Hanya jawab pengirim loopback.
    if (!datagram.address.isLoopback) return;
    final response = buildDlnaSsdpResponse(location: descriptionUrl, usn: usn);
    _udp.send(utf8.encode(response), datagram.address, datagram.port);
  }

  Future<void> _handleHttp(HttpRequest request) async {
    try {
      if (request.method == 'GET' && request.uri.path == '/description.xml') {
        request.response.headers.contentType = ContentType(
          'text',
          'xml',
          charset: 'utf-8',
        );
        request.response.write(
          '<?xml version="1.0"?>'
          '<root xmlns="urn:schemas-upnp-org:device-1-0"><device>'
          '<deviceType>$dlnaMediaRendererDeviceType</deviceType>'
          '<friendlyName>${dlnaXmlEscape(friendlyName)}</friendlyName>'
          '<serviceList><service>'
          '<serviceType>$dlnaAvTransportServiceType</serviceType>'
          '<serviceId>urn:upnp-org:serviceId:AVTransport</serviceId>'
          '<controlURL>/avtransport</controlURL>'
          '<eventSubURL>/avtransport/events</eventSubURL>'
          '</service></serviceList></device></root>',
        );
        await request.response.close();
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/avtransport') {
        final body = await utf8.decoder.bind(request).join();
        if (body.length > dlnaMaxSoapBytes) {
          request.response.statusCode = HttpStatus.requestEntityTooLarge;
          await request.response.close();
          return;
        }
        final action = _soapActionOf(body);
        if (action == null) {
          request.response.statusCode = HttpStatus.badRequest;
          await request.response.close();
          return;
        }
        actions.add(action);
        final inner = _applyAction(action, body);
        request.response.headers.contentType = ContentType(
          'text',
          'xml',
          charset: 'utf-8',
        );
        request.response.write(
          '<?xml version="1.0"?>'
          '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">'
          '<s:Body><u:${action}Response '
          'xmlns:u="$dlnaAvTransportServiceType">$inner'
          '</u:${action}Response></s:Body></s:Envelope>',
        );
        await request.response.close();
        return;
      }
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  String? _soapActionOf(String body) {
    for (final action in const [
      'SetAVTransportURI',
      'GetPositionInfo',
      'GetTransportInfo',
      'Play',
      'Pause',
      'Stop',
      'Seek',
    ]) {
      if (body.contains(':$action>') || body.contains('<$action>') ||
          body.contains(':$action ')) {
        return action;
      }
    }
    return null;
  }

  String _applyAction(String action, String body) {
    switch (action) {
      case 'SetAVTransportURI':
        final uriRaw = dlnaXmlUnescape(_tagText(body, 'CurrentURI') ?? '');
        final uri = Uri.tryParse(uriRaw);
        if (uri == null || !isDlnaLoopbackHost(uri.host)) {
          throw const DlnaException('nonLoopback', 'media uri');
        }
        currentUri = uri;
        final metadata = dlnaXmlUnescape(
          _tagText(body, 'CurrentURIMetaData') ?? '',
        );
        final title = _tagText(metadata, 'dc:title');
        currentTitle = title == null ? null : dlnaXmlUnescape(title);
        position = Duration.zero;
        playing = false;
        return '';
      case 'Play':
        playing = true;
        return '';
      case 'Pause':
        playing = false;
        return '';
      case 'Stop':
        playing = false;
        position = Duration.zero;
        return '';
      case 'Seek':
        final target = _tagText(body, 'Target');
        if (target != null) {
          final parsed = parseDlnaTime(target);
          position = parsed > duration ? duration : parsed;
        }
        return '';
      case 'GetPositionInfo':
        return '<Track>1</Track>'
            '<TrackDuration>${formatDlnaTime(duration)}</TrackDuration>'
            '<TrackURI>${dlnaXmlEscape(currentUri?.toString() ?? '')}</TrackURI>'
            '<RelTime>${formatDlnaTime(position)}</RelTime>'
            '<AbsTime>${formatDlnaTime(position)}</AbsTime>';
      case 'GetTransportInfo':
        final state = currentUri == null
            ? 'NO_MEDIA_PRESENT'
            : playing
            ? 'PLAYING'
            : position > Duration.zero
            ? 'PAUSED_PLAYBACK'
            : 'STOPPED';
        return '<CurrentTransportState>$state</CurrentTransportState>'
            '<CurrentTransportStatus>OK</CurrentTransportStatus>'
            '<CurrentSpeed>1</CurrentSpeed>';
      default:
        return '';
    }
  }

  Future<void> close() async {
    _udp.close();
    await _server.close(force: true);
  }
}

/// Discovery unicast loopback: kirim M-SEARCH ke renderer harness dan
/// parse balasannya. Alamat tujuan wajib loopback.
Future<DlnaSsdpResponse> discoverDlnaLoopback({
  required int ssdpPort,
  InternetAddress? address,
  Duration timeout = const Duration(seconds: 3),
}) async {
  final target = address ?? InternetAddress.loopbackIPv4;
  if (!target.isLoopback) {
    throw const DlnaException('nonLoopback', 'discovery target');
  }
  final socket = await RawDatagramSocket.bind(
    InternetAddress.loopbackIPv4,
    0,
  );
  try {
    socket.send(
      utf8.encode(buildDlnaMSearch()),
      target,
      ssdpPort,
    );
    final completer = Completer<DlnaSsdpResponse>();
    final sub = socket.listen((event) {
      if (event != RawSocketEvent.read || completer.isCompleted) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      if (!datagram.address.isLoopback) return;
      try {
        completer.complete(
          parseDlnaSsdpResponse(
            utf8.decode(datagram.data, allowMalformed: true),
          ),
        );
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    try {
      return await completer.future.timeout(timeout);
    } finally {
      await sub.cancel();
    }
  } finally {
    socket.close();
  }
}

/// Ambil + parse deskripsi dari LOCATION loopback.
Future<DlnaDeviceDescription> fetchDlnaLoopbackDescription(
  Uri location,
) async {
  requireDlnaLoopbackUri(location, 'description location');
  final http = HttpClient();
  try {
    final request = await http.getUrl(location).timeout(
      const Duration(seconds: 5),
    );
    final response = await request.close().timeout(
      const Duration(seconds: 5),
    );
    final text = await response.transform(utf8.decoder).join().timeout(
      const Duration(seconds: 5),
    );
    if (response.statusCode != 200) {
      throw DlnaException('http', 'description status ${response.statusCode}');
    }
    return parseDlnaDeviceDescription(text, location);
  } finally {
    http.close(force: true);
  }
}
