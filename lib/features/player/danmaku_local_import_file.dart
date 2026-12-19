/// Pembaca berkas danmaku lokal dari disk — cap sebelum baca penuh.
///
/// Berkas dipilih user sendiri (file picker di seam UI); modul ini
/// hanya membaca path yang diberikan, memeriksa ekstensi + ukuran
/// sebelum membaca isi, lalu menyerahkan byte ke parser murni.
/// Tidak ada unggahan, tidak ada jaringan, isi tidak di-log.
library;

import 'dart:io';

import 'danmaku_local_import.dart';

const Set<String> danmakuLocalAllowedExtensions = <String>{'xml', 'json'};

/// Baca + impor berkas di [path] ke [store] untuk [episodeKey].
/// Gate tertutup berarti berkas tidak disentuh sama sekali.
Future<DanmakuLocalImportResult> importDanmakuLocalFile({
  required String path,
  required String episodeKey,
  required DanmakuImportGateContext gate,
  required DanmakuLocalImportStore store,
  List<String> keywordBlocklist = const <String>[],
}) async {
  if (!gate.canImport) {
    throw StateError('danmaku import gate closed');
  }
  final dot = path.lastIndexOf('.');
  final extension =
      dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
  if (!danmakuLocalAllowedExtensions.contains(extension)) {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.unsupportedFormat,
    );
  }
  final file = File(path);
  final length = await file.length();
  if (length > danmakuLocalMaxBytes) {
    throw const DanmakuLocalImportException(
      DanmakuLocalImportError.tooLarge,
    );
  }
  final bytes = await file.readAsBytes();
  return store.importBytes(
    episodeKey: episodeKey,
    bytes: bytes,
    gate: gate,
    keywordBlocklist: keywordBlocklist,
  );
}
