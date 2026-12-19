/// Local HLS manifest inspector (round A3).
///
/// Parses a master or media playlist that is ALREADY in hand and explains,
/// in plain terms, what it offers and why playback would fail. Everything
/// here is pure and offline: no network, no third-party inspection service,
/// and the diagnostic summary never carries a full URL, query string, or
/// token — a stream link is a credential on many CDNs, so it must not end
/// up in a log line or a support paste.
library;

enum HlsPlaylistKind { master, media, invalid }

enum HlsDiagnosticSeverity { info, warning, error }

enum HlsVerdict { playable, degraded, broken }

/// One finding. [code] is stable for tests/telemetry-free matching;
/// [message] is the human reason, safe to show (never contains a URL).
class HlsDiagnostic {
  const HlsDiagnostic(this.severity, this.code, this.message);
  final HlsDiagnosticSeverity severity;
  final String code;
  final String message;
  @override
  String toString() => '${severity.name}:$code $message';
}

/// Friendly codec family for one CODECS token, e.g. `avc1.640028` -> H.264.
String hlsCodecFamily(String token) {
  final t = token.trim().toLowerCase();
  if (t.startsWith('avc1') || t.startsWith('avc3')) return 'H.264';
  if (t.startsWith('hev1') || t.startsWith('hvc1')) return 'HEVC';
  if (t.startsWith('av01')) return 'AV1';
  if (t.startsWith('vp09') || t.startsWith('vp9')) return 'VP9';
  if (t.startsWith('vp08') || t.startsWith('vp8')) return 'VP8';
  if (t.startsWith('mp4a.40.2') || t.startsWith('mp4a.40.5')) return 'AAC';
  if (t.startsWith('mp4a')) return 'MPEG-audio';
  if (t.startsWith('ac-3')) return 'Dolby Digital';
  if (t.startsWith('ec-3')) return 'Dolby Digital Plus';
  if (t.startsWith('opus')) return 'Opus';
  if (t.startsWith('flac')) {
    return 'FLAC';
  }
  if (t.startsWith('stpp') || t.startsWith('wvtt')) return 'subtitle';
  return 'unknown';
}

bool _isVideoFamily(String f) =>
    const {'H.264', 'HEVC', 'AV1', 'VP9', 'VP8'}.contains(f);
bool _isAudioFamily(String f) => const {
  'AAC',
  'MPEG-audio',
  'Dolby Digital',
  'Dolby Digital Plus',
  'Opus',
  'FLAC',
}.contains(f);

/// One `#EXT-X-STREAM-INF` variant with everything the tag declared.
class HlsVariantInfo {
  const HlsVariantInfo({
    required this.bandwidth,
    this.averageBandwidth,
    this.width,
    this.height,
    this.codecs = const [],
    this.frameRate,
    this.audioGroup,
    this.subtitlesGroup,
    this.hasUri = false,
    this.uriIsRelative = false,
    this.uriScheme,
  });
  final int bandwidth;
  final int? averageBandwidth;
  final int? width;
  final int? height;
  final List<String> codecs;
  final double? frameRate;
  final String? audioGroup;
  final String? subtitlesGroup;
  final bool hasUri;
  final bool uriIsRelative;

  /// Scheme only (`https`/`http`/other) — never the URI itself.
  final String? uriScheme;

  List<String> get codecFamilies => codecs.map(hlsCodecFamily).toList();
  String? get videoCodec =>
      codecFamilies.where(_isVideoFamily).firstOrNull;
  String? get audioCodec =>
      codecFamilies.where(_isAudioFamily).firstOrNull;
  String get label {
    final res = height != null ? '${height}p' : 'audio/other';
    final kbps = bandwidth > 0 ? '${bandwidth ~/ 1000}kbps' : 'bandwidth?';
    final codec = videoCodec ?? audioCodec ?? 'codec?';
    return '$res $kbps $codec';
  }
}

class HlsRenditionInfo {
  const HlsRenditionInfo({
    required this.type,
    this.groupId,
    this.name,
    this.language,
    this.isDefault = false,
    this.hasUri = false,
    this.channels,
  });
  final String type; // AUDIO / SUBTITLES / VIDEO / CLOSED-CAPTIONS
  final String? groupId;
  final String? name;
  final String? language;
  final bool isDefault;
  final bool hasUri;
  final String? channels;
}

class HlsInspection {
  const HlsInspection({
    required this.kind,
    required this.verdict,
    required this.diagnostics,
    this.version,
    this.variants = const [],
    this.renditions = const [],
    this.targetDurationSeconds,
    this.mediaSequence,
    this.segmentCount = 0,
    this.totalDurationSeconds = 0,
    this.isLive = false,
    this.encryptionMethod,
    this.discontinuityCount = 0,
    this.hasInitMap = false,
    this.truncated = false,
  });
  final HlsPlaylistKind kind;
  final HlsVerdict verdict;
  final List<HlsDiagnostic> diagnostics;
  final int? version;
  final List<HlsVariantInfo> variants;
  final List<HlsRenditionInfo> renditions;
  final int? targetDurationSeconds;
  final int? mediaSequence;
  final int segmentCount;
  final double totalDurationSeconds;
  final bool isLive;

  /// e.g. AES-128 / SAMPLE-AES; null when unencrypted or undeclared.
  final String? encryptionMethod;
  final int discontinuityCount;
  final bool hasInitMap;

  /// Input exceeded the safety cap and was only partly inspected.
  final bool truncated;

  List<HlsDiagnostic> get errors => diagnostics
      .where((d) => d.severity == HlsDiagnosticSeverity.error)
      .toList();

  /// First error, else first warning — the one-line "why it failed".
  String? get primaryReason {
    for (final sev in [
      HlsDiagnosticSeverity.error,
      HlsDiagnosticSeverity.warning,
    ]) {
      for (final d in diagnostics) {
        if (d.severity == sev) return d.message;
      }
    }
    return null;
  }

  /// Log/support-safe summary: counts, codecs, verdict, diagnostic codes.
  /// Contains no URL, host, path, query, or token by construction.
  String get safeSummary {
    final codes = diagnostics.map((d) => d.code).join(',');
    final codecs = <String>{
      for (final v in variants) ...v.codecFamilies,
    }.join('+');
    return 'hls kind=${kind.name} verdict=${verdict.name} '
        'variants=${variants.length} renditions=${renditions.length} '
        'segments=$segmentCount live=$isLive '
        'dur=${totalDurationSeconds.toStringAsFixed(1)}s '
        'codecs=${codecs.isEmpty ? '-' : codecs} '
        'enc=${encryptionMethod ?? 'none'} '
        'diag=${codes.isEmpty ? '-' : codes}';
  }
}

/// Attribute list parser that respects quoted values containing commas
/// (CODECS="avc1...,mp4a..." is the classic trap for naive splitting).
Map<String, String> parseHlsAttributeList(String text) {
  final out = <String, String>{};
  var i = 0;
  while (i < text.length) {
    final eq = text.indexOf('=', i);
    if (eq < 0) break;
    final key = text.substring(i, eq).trim().toUpperCase();
    var j = eq + 1;
    String value;
    if (j < text.length && text[j] == '"') {
      final end = text.indexOf('"', j + 1);
      if (end < 0) {
        value = text.substring(j + 1);
        j = text.length;
      } else {
        value = text.substring(j + 1, end);
        j = end + 1;
      }
    } else {
      final comma = text.indexOf(',', j);
      if (comma < 0) {
        value = text.substring(j).trim();
        j = text.length;
      } else {
        value = text.substring(j, comma).trim();
        j = comma;
      }
    }
    if (key.isNotEmpty) out[key] = value;
    // Skip separators.
    while (j < text.length && (text[j] == ',' || text[j] == ' ')) {
      j++;
    }
    i = j;
  }
  return out;
}

const int hlsInspectMaxChars = 2 * 1024 * 1024;
const int hlsInspectMaxLines = 20000;

/// Inspect [playlist] locally. [baseScheme] is the scheme of the URL the
/// playlist came from (`https`/`http`), used only to flag mixed content;
/// pass null when unknown. The URL itself is never needed or stored.
HlsInspection inspectHlsManifest(String playlist, {String? baseScheme}) {
  final diags = <HlsDiagnostic>[];
  void err(String c, String m) =>
      diags.add(HlsDiagnostic(HlsDiagnosticSeverity.error, c, m));
  void warn(String c, String m) =>
      diags.add(HlsDiagnostic(HlsDiagnosticSeverity.warning, c, m));
  void info(String c, String m) =>
      diags.add(HlsDiagnostic(HlsDiagnosticSeverity.info, c, m));

  var truncated = false;
  var text = playlist;
  if (text.length > hlsInspectMaxChars) {
    text = text.substring(0, hlsInspectMaxChars);
    truncated = true;
    warn('truncated', 'Manifest sangat besar; hanya sebagian diperiksa.');
  }
  final trimmed = text.trim();
  if (trimmed.isEmpty) {
    err('empty', 'Manifest kosong — server tidak mengirim playlist.');
    return HlsInspection(
      kind: HlsPlaylistKind.invalid,
      verdict: HlsVerdict.broken,
      diagnostics: diags,
      truncated: truncated,
    );
  }
  final lowerHead = trimmed.toLowerCase();
  if (lowerHead.startsWith('<!doctype') ||
      lowerHead.startsWith('<html') ||
      lowerHead.contains('<head')) {
    err(
      'html-not-playlist',
      'Server mengirim halaman HTML, bukan playlist HLS '
          '(biasanya halaman blokir/login atau tautan kedaluwarsa).',
    );
    return HlsInspection(
      kind: HlsPlaylistKind.invalid,
      verdict: HlsVerdict.broken,
      diagnostics: diags,
      truncated: truncated,
    );
  }
  if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
    err(
      'json-not-playlist',
      'Server mengirim JSON, bukan playlist HLS '
          '(biasanya pesan error dari API sumber).',
    );
    return HlsInspection(
      kind: HlsPlaylistKind.invalid,
      verdict: HlsVerdict.broken,
      diagnostics: diags,
      truncated: truncated,
    );
  }

  var lines = text.split(RegExp(r'\r?\n'));
  if (lines.length > hlsInspectMaxLines) {
    lines = lines.sublist(0, hlsInspectMaxLines);
    truncated = true;
    warn('truncated-lines', 'Manifest terlalu panjang; pemeriksaan dibatasi.');
  }
  final firstNonEmpty = lines
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (firstNonEmpty != '#EXTM3U') {
    err(
      'missing-extm3u',
      'Baris pertama bukan #EXTM3U — ini bukan playlist HLS yang valid.',
    );
  }

  int? version;
  int? targetDuration;
  int? mediaSequence;
  var segmentCount = 0;
  var totalDuration = 0.0;
  var maxSegment = 0.0;
  var hasEndList = false;
  var sawExtInf = false;
  var pendingExtInf = false;
  var warnedSegmentWithoutExtInf = false;
  var discontinuities = 0;
  var hasInitMap = false;
  String? encryption;
  var encryptionKeyMissing = false;
  final variants = <HlsVariantInfo>[];
  final renditions = <HlsRenditionInfo>[];
  final seenVariantKeys = <String>{};
  var duplicateVariants = 0;
  var mixedHttp = false;
  var relativeUris = 0;

  String? schemeOf(String uri) {
    final m = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*):').firstMatch(uri);
    return m?.group(1)?.toLowerCase();
  }

  void noteUri(String uri) {
    final s = schemeOf(uri);
    if (s == null) {
      relativeUris++;
    } else if (baseScheme == 'https' && s == 'http') {
      mixedHttp = true;
    }
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    if (!line.startsWith('#')) {
      // Bare URI line: segment (media) — variant URIs are consumed below.
      segmentCount++;
      if (!pendingExtInf && variants.isEmpty && !warnedSegmentWithoutExtInf) {
        warnedSegmentWithoutExtInf = true;
        // Only flag in a media context; master variant URIs never reach here.
        warn(
          'segment-without-extinf',
          'Ada segmen tanpa #EXTINF sebelumnya; durasinya tidak diketahui.',
        );
      }
      pendingExtInf = false;
      noteUri(line);
      continue;
    }
    if (line.startsWith('#EXT-X-VERSION:')) {
      version = int.tryParse(line.split(':').last.trim());
    } else if (line.startsWith('#EXT-X-TARGETDURATION:')) {
      targetDuration = int.tryParse(line.split(':').last.trim());
    } else if (line.startsWith('#EXT-X-MEDIA-SEQUENCE:')) {
      mediaSequence = int.tryParse(line.split(':').last.trim());
    } else if (line.startsWith('#EXT-X-ENDLIST')) {
      hasEndList = true;
    } else if (line.startsWith('#EXT-X-DISCONTINUITY')) {
      discontinuities++;
    } else if (line.startsWith('#EXT-X-MAP:')) {
      hasInitMap = true;
    } else if (line.startsWith('#EXT-X-KEY:')) {
      final attrs = parseHlsAttributeList(line.substring(11));
      final method = (attrs['METHOD'] ?? '').toUpperCase();
      if (method.isNotEmpty && method != 'NONE') {
        encryption = method;
        final uri = attrs['URI'];
        if (uri == null || uri.isEmpty) encryptionKeyMissing = true;
      }
    } else if (line.startsWith('#EXTINF:')) {
      sawExtInf = true;
      pendingExtInf = true;
      final durText = line.substring(8).split(',').first.trim();
      final dur = double.tryParse(durText);
      if (dur == null || dur < 0) {
        err('bad-extinf', 'Durasi segmen (#EXTINF) tidak valid: "$durText".');
      } else {
        totalDuration += dur;
        if (dur > maxSegment) maxSegment = dur;
      }
    } else if (line.startsWith('#EXT-X-STREAM-INF:')) {
      final attrs = parseHlsAttributeList(line.substring(18));
      // Next non-empty, non-tag line is the variant URI.
      String? uri;
      for (var j = i + 1; j < lines.length; j++) {
        final cand = lines[j].trim();
        if (cand.isEmpty) continue;
        if (cand.startsWith('#EXT-X-STREAM-INF:')) break;
        if (cand.startsWith('#')) continue;
        uri = cand;
        i = j; // consume it so it is not counted as a segment
        break;
      }
      final bandwidth = int.tryParse(attrs['BANDWIDTH'] ?? '') ?? 0;
      final res = attrs['RESOLUTION']?.split('x');
      final width = res != null && res.length == 2
          ? int.tryParse(res[0])
          : null;
      final height = res != null && res.length == 2
          ? int.tryParse(res[1])
          : null;
      final codecs = (attrs['CODECS'] ?? '')
          .split(',')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
      final v = HlsVariantInfo(
        bandwidth: bandwidth,
        averageBandwidth: int.tryParse(attrs['AVERAGE-BANDWIDTH'] ?? ''),
        width: width,
        height: height,
        codecs: codecs,
        frameRate: double.tryParse(attrs['FRAME-RATE'] ?? ''),
        audioGroup: attrs['AUDIO'],
        subtitlesGroup: attrs['SUBTITLES'],
        hasUri: uri != null,
        uriIsRelative: uri != null && schemeOf(uri) == null,
        uriScheme: uri == null ? null : schemeOf(uri),
      );
      variants.add(v);
      if (uri != null) noteUri(uri);
      if (uri == null) {
        err(
          'variant-without-uri',
          'Varian ${v.label} tidak punya URI playlist — tidak bisa diputar.',
        );
      }
      if (bandwidth <= 0) {
        warn(
          'variant-no-bandwidth',
          'Varian tanpa BANDWIDTH; pemilihan kualitas otomatis tidak akurat.',
        );
      }
      if (codecs.isEmpty) {
        warn(
          'variant-no-codecs',
          'Varian tanpa CODECS; codec baru diketahui setelah segmen dibuka.',
        );
      } else if (v.codecFamilies.contains('unknown')) {
        warn(
          'variant-unknown-codec',
          'Ada codec tidak dikenal (${codecs.join(', ')}); '
              'perangkat mungkin tidak bisa memutarnya.',
        );
      }
      final key = '${height ?? 0}|$bandwidth|${codecs.join(',')}';
      if (!seenVariantKeys.add(key)) duplicateVariants++;
    } else if (line.startsWith('#EXT-X-MEDIA:')) {
      final attrs = parseHlsAttributeList(line.substring(13));
      final uri = attrs['URI'];
      renditions.add(
        HlsRenditionInfo(
          type: (attrs['TYPE'] ?? '').toUpperCase(),
          groupId: attrs['GROUP-ID'],
          name: attrs['NAME'],
          language: attrs['LANGUAGE'],
          isDefault: (attrs['DEFAULT'] ?? '').toUpperCase() == 'YES',
          hasUri: uri != null && uri.isNotEmpty,
          channels: attrs['CHANNELS'],
        ),
      );
      if (uri != null && uri.isNotEmpty) noteUri(uri);
    }
  }

  final isMaster = variants.isNotEmpty;
  final kind = isMaster
      ? HlsPlaylistKind.master
      : (sawExtInf || segmentCount > 0
            ? HlsPlaylistKind.media
            : HlsPlaylistKind.invalid);

  if (kind == HlsPlaylistKind.invalid &&
      !diags.any((d) => d.code == 'missing-extm3u')) {
    err(
      'no-variants-no-segments',
      'Playlist tidak berisi varian maupun segmen — tidak ada yang diputar.',
    );
  }
  if (isMaster) {
    if (variants.every((v) => !v.hasUri)) {
      err('all-variants-broken', 'Semua varian tidak punya URI yang bisa dibuka.');
    }
    if (duplicateVariants > 0) {
      warn(
        'duplicate-variants',
        '$duplicateVariants varian duplikat (resolusi/bitrate/codec sama).',
      );
    }
    final audioGroups = renditions
        .where((r) => r.type == 'AUDIO')
        .map((r) => r.groupId)
        .toSet();
    for (final v in variants) {
      if (v.audioGroup != null &&
          audioGroups.isNotEmpty &&
          !audioGroups.contains(v.audioGroup)) {
        warn(
          'audio-group-missing',
          'Varian menunjuk grup audio "${v.audioGroup}" yang tidak ada; '
              'suara bisa hilang.',
        );
        break;
      }
    }
    final families = <String>{
      for (final v in variants) ...v.codecFamilies,
    };
    if (families.contains('HEVC') && !families.contains('H.264')) {
      info(
        'hevc-only',
        'Hanya HEVC — perangkat tanpa decoder HEVC akan gagal memutar.',
      );
    }
    if (families.contains('AV1') &&
        !families.contains('H.264') &&
        !families.contains('HEVC')) {
      info('av1-only', 'Hanya AV1 — banyak perangkat belum mendukungnya.');
    }
  }
  if (kind == HlsPlaylistKind.media) {
    if (segmentCount == 0) {
      err('no-segments', 'Playlist media tanpa segmen.');
    }
    if (targetDuration == null) {
      warn(
        'no-target-duration',
        'Tanpa #EXT-X-TARGETDURATION; player sulit mengatur buffer.',
      );
    } else if (maxSegment > targetDuration + 0.5) {
      warn(
        'segment-exceeds-target',
        'Segmen terpanjang ${maxSegment.toStringAsFixed(1)}s melebihi '
            'TARGETDURATION ${targetDuration}s.',
      );
    }
    if (!hasEndList) {
      info('live', 'Tanpa #EXT-X-ENDLIST — diperlakukan sebagai siaran langsung.');
    }
  }
  if (encryption != null) {
    if (encryptionKeyMissing) {
      err(
        'key-uri-missing',
        'Segmen terenkripsi ($encryption) tapi URI kunci tidak ada.',
      );
    } else {
      info('encrypted', 'Segmen terenkripsi $encryption; kunci diambil player.');
    }
    if (encryption == 'SAMPLE-AES') {
      warn(
        'sample-aes',
        'SAMPLE-AES sering hanya didukung player bawaan platform, '
            'bukan semua engine.',
      );
    }
  }
  if (mixedHttp) {
    warn(
      'mixed-content',
      'Playlist HTTPS menunjuk URI HTTP; sebagian player menolaknya.',
    );
  }
  if (relativeUris > 0 && baseScheme == null) {
    info(
      'relative-uris',
      '$relativeUris URI relatif — perlu URL dasar playlist untuk dibuka.',
    );
  }

  final hasError = diags.any((d) => d.severity == HlsDiagnosticSeverity.error);
  final hasWarning = diags.any(
    (d) => d.severity == HlsDiagnosticSeverity.warning,
  );
  return HlsInspection(
    kind: kind,
    verdict: hasError
        ? HlsVerdict.broken
        : (hasWarning ? HlsVerdict.degraded : HlsVerdict.playable),
    diagnostics: diags,
    version: version,
    variants: variants,
    renditions: renditions,
    targetDurationSeconds: targetDuration,
    mediaSequence: mediaSequence,
    segmentCount: segmentCount,
    totalDurationSeconds: totalDuration,
    isLive: kind == HlsPlaylistKind.media && !hasEndList,
    encryptionMethod: encryption,
    discontinuityCount: discontinuities,
    hasInitMap: hasInitMap,
    truncated: truncated,
  );
}
