/// Impor berkas danmaku lokal milik user — lokal saja, fail-closed.
///
/// Jalur bersyarat dari audit sumber danmaku (DANMAKU-SOURCE-AUDIT.md):
/// berkas milik user sendiri, tidak pernah diunggah, tidak ada panggilan
/// jaringan, tidak ada identitas user/profil yang dikirim ke mana pun,
/// dan tidak ada komentar sintetis bila berkas gagal/kosong.
///
/// Yang dikunci modul ini:
/// - Gate sebelum impor DAN sebelum tampil: identitas termuat, bukan
///   profil Anak, incognito mati, opt-in eksplisit menyala, user
///   mengakui hak atas berkasnya; tampil juga butuh konten terbukti
///   aman atau toggle 18+. Default semua tertutup (fail-closed).
/// - Berkas tak tepercaya dibatasi: cap byte sebelum parse, cap entri
///   yang dipindai, cap item hasil, cap panjang teks, sanitasi teks
///   (kontrol/bidi/zero-width dibuang) sebelum disimpan, dedupe, sort.
/// - XML menolak DOCTYPE/ENTITY (XXE / entity expansion) mentah-mentah;
///   mode lanjutan/skrip (reverse/advanced/code) dilewati, bukan
///   dieksekusi atau ditampilkan.
/// - Hasil impor hanya hidup di memori sesi per episode: tidak
///   dipersist, tidak diunggah, dibuang saat gate menutup atau episode
///   berganti. Teks dan isi berkas tidak pernah di-log.
/// - Registry provider produksi tetap kosong: modul ini bukan provider
///   jaringan dan tidak mendaftarkan apa pun ke registry mana pun.
///   Wiring overlay/provider ada di seam box1; modul ini ramah-merge
///   ke sana sebagai sumber item lokal.
library;

import 'dart:convert';

/// Cap ukuran berkas impor (8 MiB) — diperiksa sebelum parse.
const int danmakuLocalMaxBytes = 8 * 1024 * 1024;

/// Cap entri mentah yang dipindai dari satu berkas.
const int danmakuLocalMaxScanned = 20000;

/// Cap item hasil sesudah sanitasi/dedupe.
const int danmakuLocalMaxItems = 5000;

/// Cap panjang teks satu item (rune) sesudah sanitasi.
const int danmakuLocalMaxTextRunes = 200;

/// Offset maksimum yang diterima (12 jam); di luar itu entri dilewati.
const double danmakuLocalMaxOffsetSeconds = 12 * 60 * 60;

enum DanmakuLocalMode { scroll, top, bottom }

class DanmakuLocalItem {
  const DanmakuLocalItem({
    required this.offset,
    required this.text,
    this.mode = DanmakuLocalMode.scroll,
    this.colorArgb,
  });

  final Duration offset;

  /// Teks yang sudah tersanitasi dan ter-cap; hanya ini yang disimpan.
  final String text;
  final DanmakuLocalMode mode;

  /// Warna ARGB dari berkas bila valid, selain itu null (default overlay).
  final int? colorArgb;
}

enum DanmakuLocalImportError {
  tooLarge,
  notUtf8,
  unsupportedFormat,
  unsafeXml,
  malformed,
}

/// Kegagalan impor tanpa membawa isi berkas/teks apa pun di pesan.
class DanmakuLocalImportException implements Exception {
  const DanmakuLocalImportException(this.error);

  final DanmakuLocalImportError error;

  @override
  String toString() => 'DanmakuLocalImportException($error)';
}

class DanmakuLocalImportResult {
  const DanmakuLocalImportResult({
    required this.items,
    required this.scanned,
    required this.skipped,
    required this.truncated,
  });

  final List<DanmakuLocalItem> items;
  final int scanned;
  final int skipped;

  /// True bila cap pindai/item memotong isi berkas.
  final bool truncated;
}

/// Snapshot gate impor/tampil. Default fail-closed: identitas belum
/// termuat, dianggap Anak + incognito, opt-in mati, hak belum diakui.
class DanmakuImportGateContext {
  const DanmakuImportGateContext({
    this.identityLoaded = false,
    this.isKidsProfile = true,
    this.incognito = true,
    this.optInEnabled = false,
    this.rightsAcknowledged = false,
    this.contentProvenSafe = false,
    this.adultToggleEnabled = false,
  });

  final bool identityLoaded;
  final bool isKidsProfile;
  final bool incognito;
  final bool optInEnabled;

  /// User mengakui berkas ini miliknya / ia berhak memakainya.
  final bool rightsAcknowledged;
  final bool contentProvenSafe;
  final bool adultToggleEnabled;

  bool get _identityGateOpen =>
      identityLoaded && !isKidsProfile && !incognito;

  /// Impor hanya bila gate identitas terbuka + opt-in + pengakuan hak.
  bool get canImport =>
      _identityGateOpen && optInEnabled && rightsAcknowledged;

  /// Tampil juga butuh konten terbukti aman atau toggle 18+.
  bool get canShow =>
      canImport && (contentProvenSafe || adultToggleEnabled);
}

/// Store sesi saja: satu episode, di memori, tidak dipersist/diunggah.
class DanmakuLocalImportStore {
  String? _episodeKey;
  List<DanmakuLocalItem> _items = const <DanmakuLocalItem>[];

  bool get hasImport => _episodeKey != null;

  /// Parse + simpan untuk [episodeKey]. Melempar [StateError] bila gate
  /// impor tertutup — berkas tidak dibaca/diparse sama sekali.
  DanmakuLocalImportResult importBytes({
    required String episodeKey,
    required List<int> bytes,
    required DanmakuImportGateContext gate,
    List<String> keywordBlocklist = const <String>[],
  }) {
    if (!gate.canImport) {
      throw StateError('danmaku import gate closed');
    }
    final result = parseDanmakuLocalBytes(
      bytes,
      keywordBlocklist: keywordBlocklist,
    );
    _episodeKey = episodeKey;
    _items = result.items;
    return result;
  }

  /// Item untuk ditampilkan; kosong bila gate tampil tertutup atau
  /// episode tidak cocok. Gate tertutup juga membuang impor (tidak
  /// menghidupkan lagi feed lama saat gate membuka kembali).
  List<DanmakuLocalItem> itemsFor({
    required String episodeKey,
    required DanmakuImportGateContext gate,
  }) {
    if (!gate.canShow) {
      clear();
      return const <DanmakuLocalItem>[];
    }
    if (_episodeKey != episodeKey) return const <DanmakuLocalItem>[];
    return _items;
  }

  void clear() {
    _episodeKey = null;
    _items = const <DanmakuLocalItem>[];
  }
}

/// Parse byte berkas danmaku lokal (XML gaya `<d p="...">teks</d>` atau
/// JSON array/objek). Murni: tanpa IO, tanpa jaringan, tanpa log teks.
DanmakuLocalImportResult parseDanmakuLocalBytes(
  List<int> bytes, {
  List<String> keywordBlocklist = const <String>[],
}) {
  if (bytes.length > danmakuLocalMaxBytes) {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.tooLarge,
    );
  }
  final String content;
  try {
    content = utf8.decode(bytes);
  } on FormatException {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.notUtf8,
    );
  }
  final trimmed = content.replaceFirst('\uFEFF', '').trimLeft();
  if (trimmed.isEmpty) {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.unsupportedFormat,
    );
  }
  final blocklist = <String>[
    for (final word in keywordBlocklist)
      if (word.trim().isNotEmpty) word.trim().toLowerCase(),
  ];
  final raw = switch (trimmed[0]) {
    '<' => _parseXmlEntries(trimmed),
    '[' || '{' => _parseJsonEntries(trimmed),
    _ => throw const DanmakuLocalImportException(
        DanmakuLocalImportError.unsupportedFormat,
      ),
  };
  return _normalize(raw, blocklist);
}

class _RawEntry {
  const _RawEntry(this.offsetSeconds, this.mode, this.colorArgb, this.text);

  final double? offsetSeconds;
  final DanmakuLocalMode? mode;
  final int? colorArgb;
  final String text;
}

List<_RawEntry> _parseXmlEntries(String content) {
  final upper = content.toUpperCase();
  if (upper.contains('<!DOCTYPE') || upper.contains('<!ENTITY')) {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.unsafeXml,
    );
  }
  final pattern = RegExp(
    r'<d\s+p="([^"]*)"[^>]*>(.*?)</d>',
    dotAll: true,
  );
  final entries = <_RawEntry>[];
  for (final match in pattern.allMatches(content)) {
    if (entries.length > danmakuLocalMaxScanned) break;
    final fields = match.group(1)!.split(',');
    final offset = fields.isEmpty ? null : double.tryParse(fields[0]);
    final modeCode = fields.length > 1 ? int.tryParse(fields[1]) : null;
    final color = fields.length > 3 ? int.tryParse(fields[3]) : null;
    entries.add(
      _RawEntry(
        offset,
        _modeFromCode(modeCode),
        _colorFromRgbInt(color),
        _decodeXmlText(match.group(2)!),
      ),
    );
  }
  if (entries.isEmpty) {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.malformed,
    );
  }
  return entries;
}

List<_RawEntry> _parseJsonEntries(String content) {
  final Object? decoded;
  try {
    decoded = jsonDecode(content);
  } on FormatException {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.malformed,
    );
  }
  final List<Object?> list;
  if (decoded is List) {
    list = decoded;
  } else if (decoded is Map) {
    final nested = decoded['comments'] ?? decoded['data'];
    if (nested is! List) {
      throw const DanmakuLocalImportException(
        DanmakuLocalImportError.malformed,
      );
    }
    list = nested;
  } else {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.malformed,
    );
  }
  final entries = <_RawEntry>[];
  for (final entry in list) {
    if (entries.length > danmakuLocalMaxScanned) break;
    if (entry is! Map) {
      entries.add(const _RawEntry(null, null, null, ''));
      continue;
    }
    final offsetRaw = entry['time'] ?? entry['offsetSeconds'];
    final offset = offsetRaw is num
        ? offsetRaw.toDouble()
        : double.tryParse('${offsetRaw ?? ''}');
    final modeRaw = entry['mode'];
    final mode = switch (modeRaw) {
      'top' => DanmakuLocalMode.top,
      'bottom' => DanmakuLocalMode.bottom,
      'scroll' => DanmakuLocalMode.scroll,
      int code => _modeFromCode(code),
      _ => DanmakuLocalMode.scroll,
    };
    final textRaw = entry['text'] ?? entry['content'];
    entries.add(
      _RawEntry(
        offset,
        mode,
        _colorFromJson(entry['color']),
        textRaw is String ? textRaw : '',
      ),
    );
  }
  if (entries.isEmpty) {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.malformed,
    );
  }
  return entries;
}

/// Mode berkas: 1-3 scroll, 4 bottom, 5 top. Reverse/advanced/code
/// (6/7/8) dan kode tak dikenal dilewati — tidak pernah dieksekusi.
DanmakuLocalMode? _modeFromCode(int? code) => switch (code) {
      1 || 2 || 3 => DanmakuLocalMode.scroll,
      4 => DanmakuLocalMode.bottom,
      5 => DanmakuLocalMode.top,
      _ => null,
    };

int? _colorFromRgbInt(int? rgb) {
  if (rgb == null || rgb < 0 || rgb > 0xFFFFFF) return null;
  return 0xFF000000 | rgb;
}

int? _colorFromJson(Object? raw) {
  if (raw is int) return _colorFromRgbInt(raw);
  if (raw is String) {
    final hex = raw.trim().replaceFirst('#', '');
    if (hex.length == 6) return _colorFromRgbInt(int.tryParse(hex, radix: 16));
    if (hex.length == 8) {
      final value = int.tryParse(hex, radix: 16);
      if (value != null) return value | 0xFF000000;
    }
  }
  return null;
}

String _decodeXmlText(String raw) {
  var text = raw.replaceAll(RegExp(r'<[^>]*>'), '');
  text = text.replaceAllMapped(
    RegExp(r'&#(x[0-9a-fA-F]+|\d+);'),
    (match) {
      final body = match.group(1)!;
      final code = body.startsWith('x')
          ? int.tryParse(body.substring(1), radix: 16)
          : int.tryParse(body);
      if (code == null || code < 0 || code > 0x10FFFF) return '';
      return String.fromCharCode(code);
    },
  );
  return text
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}

/// Sanitasi teks tak tepercaya: buang kontrol, override bidi, dan
/// zero-width; rapatkan whitespace; cap rune. Hanya hasil ini disimpan.
String sanitizeDanmakuLocalText(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    if (rune < 0x20 || rune == 0x7F) {
      buffer.write(' ');
      continue;
    }
    if ((rune >= 0x202A && rune <= 0x202E) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        (rune >= 0x200B && rune <= 0x200F) ||
        rune == 0xFEFF) {
      continue;
    }
    buffer.writeCharCode(rune);
  }
  final collapsed = buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  final runes = collapsed.runes;
  if (runes.length <= danmakuLocalMaxTextRunes) return collapsed;
  return String.fromCharCodes(runes.take(danmakuLocalMaxTextRunes)).trim();
}

DanmakuLocalImportResult _normalize(
  List<_RawEntry> raw,
  List<String> blocklist,
) {
  final seen = <String>{};
  final items = <DanmakuLocalItem>[];
  var skipped = 0;
  var truncated = raw.length > danmakuLocalMaxScanned;
  for (final entry in raw.take(danmakuLocalMaxScanned)) {
    final offset = entry.offsetSeconds;
    final mode = entry.mode;
    if (offset == null ||
        !offset.isFinite ||
        offset < 0 ||
        offset > danmakuLocalMaxOffsetSeconds ||
        mode == null) {
      skipped++;
      continue;
    }
    // Batasi teks mentah sebelum sanitasi agar entri raksasa murah.
    final bounded = entry.text.length > 4096
        ? entry.text.substring(0, 4096)
        : entry.text;
    final text = sanitizeDanmakuLocalText(bounded);
    if (text.isEmpty) {
      skipped++;
      continue;
    }
    final lower = text.toLowerCase();
    if (blocklist.any(lower.contains)) {
      skipped++;
      continue;
    }
    final offsetMs = (offset * 1000).round();
    if (!seen.add('$offsetMs|${mode.name}|$text')) {
      skipped++;
      continue;
    }
    if (items.length >= danmakuLocalMaxItems) {
      truncated = true;
      skipped++;
      continue;
    }
    items.add(
      DanmakuLocalItem(
        offset: Duration(milliseconds: offsetMs),
        text: text,
        mode: mode,
        colorArgb: entry.colorArgb,
      ),
    );
  }
  items.sort((a, b) {
    final byOffset = a.offset.compareTo(b.offset);
    return byOffset != 0 ? byOffset : a.text.compareTo(b.text);
  });
  return DanmakuLocalImportResult(
    items: List<DanmakuLocalItem>.unmodifiable(items),
    scanned: raw.length > danmakuLocalMaxScanned
        ? danmakuLocalMaxScanned
        : raw.length,
    skipped: skipped,
    truncated: truncated,
  );
}
