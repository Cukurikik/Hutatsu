import 'dart:convert';

/// Decodes backup [bytes] to text. UTF-8 is the norm, but a
/// backup re-saved by a Windows editor (Notepad's "Unicode")
/// or a foreign exporter can be UTF-16LE/BE with a BOM:
/// [File.readAsString]/[utf8.decode] throw on those, so a
/// perfectly good backup reported as unreadable/not valid.
/// BOM-less UTF-16 is not guessed (ambiguous with binary);
/// undecodable bytes throw the same honest [FormatException]
/// as invalid JSON.
String decodeBackupBytes(List<int> bytes) {
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
          (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
    final littleEndian = bytes[0] == 0xFF;
    final body = bytes.sublist(2);
    if (body.length.isOdd) {
      throw const FormatException('Backup file is not valid JSON');
    }
    final units = <int>[];
    for (var i = 0; i < body.length; i += 2) {
      units.add(
        littleEndian
            ? body[i] | (body[i + 1] << 8)
            : (body[i] << 8) | body[i + 1],
      );
    }
    return String.fromCharCodes(units);
  }
  try {
    return utf8.decode(bytes);
  } catch (_) {
    throw const FormatException('Backup file is not valid JSON');
  }
}

enum BackupBundle { sources, library, settings, notifications }

class BackupFormatException implements Exception {
  const BackupFormatException(this.message, {this.code});
  final String message;

  /// Stable machine code so the UI can localize without matching
  /// on the English [message] (kept for logs).
  final String? code;
  static const notHutatsu = 'not_hutatsu_backup';
  static const newerVersion = 'newer_hutatsu_version';
  static const addonUnsupported = 'addon_backup_unsupported';
  @override
  String toString() => 'BackupFormatException: $message';
}

const _kApp = 'hutatsu';
const _kVersion = 1;

Map<String, dynamic> wrapPayload(
  Map<BackupBundle, Map<String, dynamic>> bundles, {
  required String createdAtIso,
}) => {
      'app': _kApp,
      'version': _kVersion,
      'createdAt': createdAtIso,
      'bundles': {for (final e in bundles.entries) e.key.name: e.value},
    };

Map<BackupBundle, Map<String, dynamic>> unwrapPayload(Map<String, dynamic> raw) {
  if (raw['app'] != _kApp) {
    throw const BackupFormatException(
      "This isn't a Hutatsu backup.",
      code: BackupFormatException.notHutatsu,
    );
  }
  if ((raw['version'] as num? ?? 0) > _kVersion) {
    throw const BackupFormatException(
      'Made by a newer version of Hutatsu.',
      code: BackupFormatException.newerVersion,
    );
  }
  final bundles = (raw['bundles'] as Map?) ?? const {};
  final out = <BackupBundle, Map<String, dynamic>>{};
  for (final b in BackupBundle.values) {
    final v = bundles[b.name];
    if (v is Map) out[b] = Map<String, dynamic>.from(v);
  }
  return out;
}
