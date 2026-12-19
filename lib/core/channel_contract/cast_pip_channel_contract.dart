/// Fondasi kontrak platform-channel Cast/PiP (PubDev ronde 17).
///
/// Hari ini tiga channel stringly-typed di dua arah:
/// `hutatsu/cast` + event `hutatsu/cast/events` (Dart ↔ Kotlin),
/// `hutatsu/pip` (Dart ↔ Kotlin, tombol jendela PiP balik ke Dart),
/// dan `hutatsu/ios_pip` (Dart ↔ Swift, kontrol balik ke Dart).
/// Pigeon (pin kandidat exact 30.0.5, sama persis ronde 16) akan
/// men-generate API bertipe, tetapi paket itu belum terbukti resolve
/// offline di baseline Flutter 3.44.7 dan codegen tiga sisi
/// (Dart/Kotlin/Swift) belum ditinjau — jadi ronde ini TIDAK menambah
/// dependency dan TIDAK mengubah channel/native/UI yang berjalan.
/// Yang dibangun hanya kebijakan murni yang wajib dipenuhi kontrak
/// hasil generate nanti, fail-closed:
///
/// - metode tertutup persis yang ada di tiap channel dan tiap arah;
///   nama wire lain ditolak, bukan diteruskan;
/// - handshake versi protokol: peer lebih tua dari minimum atau
///   lebih baru dari yang dikenal ditolak;
/// - argumen `loadMedia` tervalidasi sebelum menyeberang ke receiver:
///   URL http/https tanpa kredensial tertanam, MIME dari daftar
///   tertutup, header berbentuk token tanpa CR/LF, subtitle hanya
///   VTT, posisi/durasi dalam batas, format segmen HLS tertutup;
/// - judul/poster hanya boleh menyeberang bila gate presentasi
///   terbuka; gate tertutup = keduanya wajib absen/kosong, supaya
///   metadata tidak bocor ke receiver/log;
/// - event cast dan kontrol PiP yang balik ke Dart tervalidasi
///   bentuknya; nilai di luar rentang ditolak, bukan dijepit diam-diam;
/// - kode error tertutup, pesan error tidak boleh memuat URL atau
///   nilai sensitif (native hari ini meneruskan `e.message` mentah);
/// - gerbang adopsi pigeon tertutup bawaan sampai pin exact sama di
///   tiga sisi, resolve terbukti, dan diff codegen ditinjau.
library;

enum CastChannelMethod {
  init('init'),
  loadMedia('loadMedia'),
  play('play'),
  pause('pause'),
  seek('seek'),
  stop('stop'),
  pickDevice('pickDevice'),
  startDiscovery('startDiscovery'),
  stopDiscovery('stopDiscovery');

  const CastChannelMethod(this.wireName);
  final String wireName;

  static CastChannelMethod? fromWire(Object? value) {
    for (final method in values) {
      if (method.wireName == value) return method;
    }
    return null;
  }
}

/// Dart → Kotlin di `hutatsu/pip`.
enum PipAndroidMethod {
  setAutoPip('setAutoPip'),
  setState('setState'),
  enter('enter');

  const PipAndroidMethod(this.wireName);
  final String wireName;

  static PipAndroidMethod? fromWire(Object? value) {
    for (final method in values) {
      if (method.wireName == value) return method;
    }
    return null;
  }
}

/// Kotlin → Dart di `hutatsu/pip` (tombol jendela PiP).
enum PipAndroidControl {
  playPause('play_pause'),
  rewind('rewind'),
  forward('forward'),
  dismissed('dismissed');

  const PipAndroidControl(this.wireName);
  final String wireName;

  static PipAndroidControl? fromWire(Object? value) {
    for (final control in values) {
      if (control.wireName == value) return control;
    }
    return null;
  }
}

/// Dart → Swift di `hutatsu/ios_pip`.
enum IosPipMethod {
  supported('supported'),
  start('start'),
  playing('playing'),
  stop('stop');

  const IosPipMethod(this.wireName);
  final String wireName;

  static IosPipMethod? fromWire(Object? value) {
    for (final method in values) {
      if (method.wireName == value) return method;
    }
    return null;
  }
}

/// Swift → Dart di `hutatsu/ios_pip`.
enum IosPipControl {
  setPlaying('setPlaying'),
  skip('skip'),
  stopped('stopped');

  const IosPipControl(this.wireName);
  final String wireName;

  static IosPipControl? fromWire(Object? value) {
    for (final control in values) {
      if (control.wireName == value) return control;
    }
    return null;
  }
}

enum CastEventState {
  available('available'),
  connecting('connecting'),
  connected('connected'),
  unavailable('unavailable');

  const CastEventState(this.wireName);
  final String wireName;

  static CastEventState? fromWire(Object? value) {
    for (final state in values) {
      if (state.wireName == value) return state;
    }
    return null;
  }
}

enum CastPipChannelErrorCode {
  castError('cast_error'),
  notImplemented('not_implemented');

  const CastPipChannelErrorCode(this.wireName);
  final String wireName;

  static CastPipChannelErrorCode? fromWire(Object? value) {
    for (final code in values) {
      if (code.wireName == value) return code;
    }
    return null;
  }
}

enum CastPipChannelReject {
  unknownMethod,
  protocolTooOld,
  protocolTooNew,
  unexpectedArgument,
  badUrl,
  badMime,
  badHeaders,
  metadataWhenGateClosed,
  badSubtitle,
  badPosition,
  badArgumentShape,
  badEvent,
  errorMessageLeaks,
  pigeonGateClosed,
}

/// Versi protokol kontrak. Naik hanya bersama perubahan bentuk
/// argumen/hasil; peer wajib menyatakan versinya saat handshake.
abstract final class CastPipChannelProtocol {
  static const int current = 1;
  static const int minimumPeer = 1;

  /// Batas posisi/durasi yang masuk akal untuk satu item media.
  static const int maxPositionMs = 7 * 24 * 60 * 60 * 1000;

  /// Null = boleh bicara; selain itu alasan penolakan tertutup.
  static CastPipChannelReject? negotiate(int peerVersion) {
    if (peerVersion < minimumPeer) {
      return CastPipChannelReject.protocolTooOld;
    }
    if (peerVersion > current) return CastPipChannelReject.protocolTooNew;
    return null;
  }
}

const Set<String> _allowedMime = {
  'application/x-mpegURL',
  'application/dash+xml',
  'video/mp4',
  'video/webm',
  'audio/mpeg',
  'audio/mp4',
};

final RegExp _headerNamePattern = RegExp(r"^[A-Za-z0-9!#$%&'*+\-.^_`|~]+$");
final RegExp _langPattern = RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$');

bool _hasControl(String value) =>
    value.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f);

/// URL yang boleh menyeberang ke receiver: http/https, host ada,
/// tanpa kredensial tertanam (userinfo bocor ke log receiver).
bool _isReceiverUrl(Object? value) {
  if (value is! String || value.isEmpty || value.length > 8192) return false;
  if (_hasControl(value) || value.contains(' ')) return false;
  final uri = Uri.tryParse(value);
  if (uri == null) return false;
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
  return true;
}

bool _isPositionMs(Object? value) =>
    value is int && value >= 0 && value <= CastPipChannelProtocol.maxPositionMs;

/// Validasi satu panggilan `hutatsu/cast` sebelum menyeberang.
/// [presentationGateOpen] menyatakan gate presentasi pemanggil
/// terbuka; tertutup berarti judul/poster wajib absen/kosong.
/// Argumen tak dikenal ditolak, bukan diabaikan.
CastPipChannelReject? validateCastChannelCall({
  required Object? methodWire,
  required Map<String, Object?> arguments,
  required bool presentationGateOpen,
}) {
  final method = CastChannelMethod.fromWire(methodWire);
  if (method == null) return CastPipChannelReject.unknownMethod;

  final allowedKeys = switch (method) {
    CastChannelMethod.loadMedia => const {
      'url',
      'mime',
      'headers',
      'title',
      'poster',
      'subtitles',
      'startMs',
      'durationMs',
      'hlsSegmentFormat',
      'hlsVideoSegmentFormat',
    },
    CastChannelMethod.seek => const {'ms'},
    _ => const <String>{},
  };
  for (final key in arguments.keys) {
    if (!allowedKeys.contains(key)) {
      return CastPipChannelReject.unexpectedArgument;
    }
  }

  if (method == CastChannelMethod.seek) {
    return _isPositionMs(arguments['ms'])
        ? null
        : CastPipChannelReject.badPosition;
  }
  if (method != CastChannelMethod.loadMedia) return null;

  if (!_isReceiverUrl(arguments['url'])) {
    return CastPipChannelReject.badUrl;
  }
  final mime = arguments['mime'];
  if (mime is! String || !_allowedMime.contains(mime)) {
    return CastPipChannelReject.badMime;
  }

  final headers = arguments['headers'];
  if (headers != null) {
    if (headers is! Map || headers.length > 16) {
      return CastPipChannelReject.badHeaders;
    }
    for (final entry in headers.entries) {
      final name = entry.key;
      final value = entry.value;
      if (name is! String ||
          name.length > 128 ||
          !_headerNamePattern.hasMatch(name) ||
          value is! String ||
          value.length > 1024 ||
          _hasControl(value)) {
        return CastPipChannelReject.badHeaders;
      }
    }
  }

  final title = arguments['title'];
  final poster = arguments['poster'];
  final hasTitle = title is String && title.trim().isNotEmpty;
  final hasPoster = poster is String && poster.isNotEmpty;
  if (!presentationGateOpen && (hasTitle || hasPoster)) {
    return CastPipChannelReject.metadataWhenGateClosed;
  }
  if (title != null &&
      (title is! String || title.length > 300 || _hasControl(title))) {
    return CastPipChannelReject.badArgumentShape;
  }
  if (poster != null && !_isReceiverUrl(poster)) {
    return CastPipChannelReject.badUrl;
  }

  final subtitles = arguments['subtitles'];
  if (subtitles != null) {
    if (subtitles is! List || subtitles.length > 32) {
      return CastPipChannelReject.badSubtitle;
    }
    for (final subtitle in subtitles) {
      if (subtitle is! Map) return CastPipChannelReject.badSubtitle;
      final keys = subtitle.keys.toSet();
      if (keys.length != 4 ||
          !keys.containsAll(const {'url', 'lang', 'label', 'format'})) {
        return CastPipChannelReject.badSubtitle;
      }
      final lang = subtitle['lang'];
      final label = subtitle['label'];
      // Receiver hanya memuat VTT; ASS/SSA ditolak native hari ini.
      if (subtitle['format'] != 'vtt' ||
          !_isReceiverUrl(subtitle['url']) ||
          lang is! String ||
          !_langPattern.hasMatch(lang) ||
          label is! String ||
          label.isEmpty ||
          label.length > 128 ||
          _hasControl(label)) {
        return CastPipChannelReject.badSubtitle;
      }
    }
  }

  final startMs = arguments['startMs'];
  if (!_isPositionMs(startMs)) return CastPipChannelReject.badPosition;
  final durationMs = arguments['durationMs'];
  if (durationMs != null) {
    if (!_isPositionMs(durationMs) || durationMs == 0) {
      return CastPipChannelReject.badPosition;
    }
    if ((startMs as int) > (durationMs as int)) {
      return CastPipChannelReject.badPosition;
    }
  }

  final segment = arguments['hlsSegmentFormat'];
  if (segment != null && segment != 'ts' && segment != 'fmp4') {
    return CastPipChannelReject.badArgumentShape;
  }
  final videoSegment = arguments['hlsVideoSegmentFormat'];
  if (videoSegment != null &&
      videoSegment != 'mpeg2_ts' &&
      videoSegment != 'fmp4') {
    return CastPipChannelReject.badArgumentShape;
  }
  return null;
}

/// Validasi panggilan Dart → Kotlin `hutatsu/pip`.
CastPipChannelReject? validatePipAndroidCall({
  required Object? methodWire,
  required Object? arguments,
}) {
  final method = PipAndroidMethod.fromWire(methodWire);
  if (method == null) return CastPipChannelReject.unknownMethod;
  return switch (method) {
    PipAndroidMethod.setAutoPip =>
      arguments is bool ? null : CastPipChannelReject.badArgumentShape,
    PipAndroidMethod.enter =>
      arguments == null ? null : CastPipChannelReject.unexpectedArgument,
    PipAndroidMethod.setState => _validatePipState(arguments),
  };
}

CastPipChannelReject? _validatePipState(Object? arguments) {
  if (arguments is! Map) return CastPipChannelReject.badArgumentShape;
  final keys = arguments.keys.toSet();
  if (keys.length != 3 ||
      !keys.containsAll(const {'playing', 'width', 'height'})) {
    return CastPipChannelReject.unexpectedArgument;
  }
  final width = arguments['width'];
  final height = arguments['height'];
  bool dimension(Object? value) => value is int && value >= 0 && value <= 16384;
  if (arguments['playing'] is! bool ||
      !dimension(width) ||
      !dimension(height)) {
    return CastPipChannelReject.badArgumentShape;
  }
  // 0x0 = ukuran belum diketahui; setengah diketahui tidak sah.
  if ((width == 0) != (height == 0)) {
    return CastPipChannelReject.badArgumentShape;
  }
  return null;
}

/// Validasi kontrol Kotlin → Dart `hutatsu/pip`: tanpa argumen.
CastPipChannelReject? validatePipAndroidControl({
  required Object? methodWire,
  required Object? arguments,
}) {
  if (PipAndroidControl.fromWire(methodWire) == null) {
    return CastPipChannelReject.unknownMethod;
  }
  return arguments == null
      ? null
      : CastPipChannelReject.unexpectedArgument;
}

/// Validasi panggilan Dart → Swift `hutatsu/ios_pip`.
CastPipChannelReject? validateIosPipCall({
  required Object? methodWire,
  required Object? arguments,
}) {
  final method = IosPipMethod.fromWire(methodWire);
  if (method == null) return CastPipChannelReject.unknownMethod;
  return switch (method) {
    IosPipMethod.supported || IosPipMethod.stop =>
      arguments == null ? null : CastPipChannelReject.unexpectedArgument,
    IosPipMethod.playing =>
      arguments is bool ? null : CastPipChannelReject.badArgumentShape,
    IosPipMethod.start => _validateIosPipStart(arguments),
  };
}

CastPipChannelReject? _validateIosPipStart(Object? arguments) {
  if (arguments is! Map) return CastPipChannelReject.badArgumentShape;
  final keys = arguments.keys.toSet();
  if (keys.length != 2 || !keys.containsAll(const {'textureId', 'playing'})) {
    return CastPipChannelReject.unexpectedArgument;
  }
  final textureId = arguments['textureId'];
  if (textureId is! int || textureId < 0 || arguments['playing'] is! bool) {
    return CastPipChannelReject.badArgumentShape;
  }
  return null;
}

/// Validasi kontrol Swift → Dart `hutatsu/ios_pip`.
CastPipChannelReject? validateIosPipControl({
  required Object? methodWire,
  required Object? arguments,
}) {
  final control = IosPipControl.fromWire(methodWire);
  if (control == null) return CastPipChannelReject.unknownMethod;
  return switch (control) {
    IosPipControl.setPlaying =>
      arguments is bool ? null : CastPipChannelReject.badArgumentShape,
    IosPipControl.stopped =>
      arguments == null ? null : CastPipChannelReject.unexpectedArgument,
    IosPipControl.skip =>
      arguments is num &&
              arguments.isFinite &&
              arguments.abs() <= 3600
          ? null
          : CastPipChannelReject.badPosition,
  };
}

/// Validasi satu event `hutatsu/cast/events` yang balik ke Dart.
/// Kunci tak dikenal dan nilai di luar rentang ditolak fail-closed,
/// bukan dijepit jadi default diam-diam.
CastPipChannelReject? validateCastEvent(Map<String, Object?> event) {
  const allowedKeys = {
    'state',
    'device',
    'positionMs',
    'durationMs',
    'playing',
    'playerState',
    'idleReason',
    'error',
  };
  for (final key in event.keys) {
    if (!allowedKeys.contains(key)) return CastPipChannelReject.badEvent;
  }
  if (CastEventState.fromWire(event['state']) == null) {
    return CastPipChannelReject.badEvent;
  }
  final device = event['device'];
  if (device != null &&
      (device is! String || device.length > 128 || _hasControl(device))) {
    return CastPipChannelReject.badEvent;
  }
  for (final key in const ['positionMs', 'durationMs']) {
    final value = event[key];
    if (value != null && !_isPositionMs(value)) {
      return CastPipChannelReject.badEvent;
    }
  }
  final playing = event['playing'];
  if (playing != null && playing is! bool) {
    return CastPipChannelReject.badEvent;
  }
  for (final key in const ['playerState', 'idleReason']) {
    final value = event[key];
    if (value != null && (value is! int || value < 0 || value > 100)) {
      return CastPipChannelReject.badEvent;
    }
  }
  final error = event['error'];
  if (error != null &&
      (error is! String || error.length > 512 || error.contains('://'))) {
    return CastPipChannelReject.errorMessageLeaks;
  }
  return null;
}

/// Pesan error native tidak boleh membawa URL atau nilai sensitif
/// menyeberang balik (native hari ini meneruskan `e.message` mentah).
CastPipChannelReject? validateCastPipErrorMessage({
  required Object? codeWire,
  required String message,
  required Iterable<String> sensitiveValues,
}) {
  if (CastPipChannelErrorCode.fromWire(codeWire) == null) {
    return CastPipChannelReject.unknownMethod;
  }
  if (message.contains('://')) {
    return CastPipChannelReject.errorMessageLeaks;
  }
  for (final value in sensitiveValues) {
    if (value.isNotEmpty && message.contains(value)) {
      return CastPipChannelReject.errorMessageLeaks;
    }
  }
  return null;
}

/// Gerbang adopsi pigeon Cast/PiP: tertutup bawaan. Terbuka hanya
/// bila pin exact sama persis ronde 16 di tiga sisi (Dart, Kotlin,
/// Swift), resolve di baseline terbukti, codegen ditinjau, dan hasil
/// generate tidak diekspos sebagai API publik plugin/ekstensi.
class CastPipPigeonGate {
  const CastPipPigeonGate({
    this.dartPin,
    this.kotlinPin,
    this.swiftPin,
    this.resolveProvenOnBaseline = false,
    this.codegenDiffReviewed = false,
    this.generatedExposedAsPluginApi = false,
  });

  static const String candidatePin = '30.0.5';

  final String? dartPin;
  final String? kotlinPin;
  final String? swiftPin;
  final bool resolveProvenOnBaseline;
  final bool codegenDiffReviewed;
  final bool generatedExposedAsPluginApi;

  CastPipChannelReject? get verdict {
    if (dartPin != candidatePin ||
        kotlinPin != candidatePin ||
        swiftPin != candidatePin) {
      return CastPipChannelReject.pigeonGateClosed;
    }
    if (!resolveProvenOnBaseline || !codegenDiffReviewed) {
      return CastPipChannelReject.pigeonGateClosed;
    }
    if (generatedExposedAsPluginApi) {
      return CastPipChannelReject.pigeonGateClosed;
    }
    return null;
  }

  bool get isOpen => verdict == null;
}
