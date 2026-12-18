/// Seam file picker sideload plugin: memilih satu
/// berkas bundle offline dan membaca byte-nya dengan
/// batas ukuran SEBELUM dibaca penuh.
///
/// Berkas dipilih sebagai tipe apa pun (pola backup:
/// picker dokumen Android mengabu-abukan .json di
/// banyak perangkat); isi bundle divalidasi ketat oleh
/// `hutatsu_plugin_sideload.dart`, ekstensi tidak
/// pernah dipercaya. Modul ini tidak memasang dan
/// tidak menjalankan apa pun.
library;

import 'package:file_picker/file_picker.dart';

import 'hutatsu_plugin_sideload.dart';

/// Berkas terpilih mentah dari picker platform.
class HutatsuPluginSideloadPickedFile {
  HutatsuPluginSideloadPickedFile({
    required this.name,
    required this.length,
    required this.readBytes,
  });

  final String name;

  /// Ukuran terdeklarasi picker; dicek sebelum baca.
  final Future<int> Function() length;
  final Future<List<int>> Function() readBytes;
}

typedef HutatsuPluginSideloadPicker =
    Future<HutatsuPluginSideloadPickedFile?> Function();

enum HutatsuPluginSideloadPickReject {
  tooLarge,
  readFailed,
}

class HutatsuPluginSideloadPickResult {
  const HutatsuPluginSideloadPickResult.picked({
    required this.fileName,
    required this.bundleBytes,
  })  : cancelled = false,
        reject = null;
  const HutatsuPluginSideloadPickResult.cancelled()
      : fileName = null,
        bundleBytes = null,
        cancelled = true,
        reject = null;
  const HutatsuPluginSideloadPickResult.rejected(this.reject)
      : fileName = null,
        bundleBytes = null,
        cancelled = false;

  final String? fileName;
  final List<int>? bundleBytes;
  final bool cancelled;
  final HutatsuPluginSideloadPickReject? reject;
  bool get isPicked => bundleBytes != null;
}

Future<HutatsuPluginSideloadPickedFile?> _platformPick() async {
  final file = await FilePicker.pickFile();
  if (file == null) return null;
  return HutatsuPluginSideloadPickedFile(
    name: file.name,
    length: file.length,
    readBytes: file.readAsBytes,
  );
}

/// Pilih + baca bundle sideload dengan batas
/// [hutatsuPluginSideloadBundleMaxBytes]: ukuran
/// terdeklarasi di atas batas ditolak tanpa membaca,
/// dan hasil baca diukur ulang (berkas bisa tumbuh
/// di antara cek dan baca). [picker] dapat disuntik
/// untuk test tanpa platform channel.
Future<HutatsuPluginSideloadPickResult>
    hutatsuPluginSideloadPickBundle({
  HutatsuPluginSideloadPicker picker = _platformPick,
}) async {
  final HutatsuPluginSideloadPickedFile? picked;
  try {
    picked = await picker();
  } catch (_) {
    return const HutatsuPluginSideloadPickResult.rejected(
      HutatsuPluginSideloadPickReject.readFailed,
    );
  }
  if (picked == null) {
    return const HutatsuPluginSideloadPickResult.cancelled();
  }
  try {
    final declaredLength = await picked.length();
    if (declaredLength < 0 ||
        declaredLength > hutatsuPluginSideloadBundleMaxBytes) {
      return const HutatsuPluginSideloadPickResult.rejected(
        HutatsuPluginSideloadPickReject.tooLarge,
      );
    }
    final bytes = await picked.readBytes();
    if (bytes.length > hutatsuPluginSideloadBundleMaxBytes) {
      return const HutatsuPluginSideloadPickResult.rejected(
        HutatsuPluginSideloadPickReject.tooLarge,
      );
    }
    return HutatsuPluginSideloadPickResult.picked(
      fileName: picked.name,
      bundleBytes: List.unmodifiable(bytes),
    );
  } catch (_) {
    return const HutatsuPluginSideloadPickResult.rejected(
      HutatsuPluginSideloadPickReject.readFailed,
    );
  }
}
