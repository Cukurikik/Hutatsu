/// Seam produksi impor perpustakaan lokal (EPUB/CBZ/PDF).
///
/// Layar perpustakaan adalah wilayah settings/reader berikutnya;
/// berkas ini membuat kemampuannya terjangkau sekarang tanpa
/// menyentuh god-file settings: picker file_picker yang sama dengan
/// picker subtitle/danmaku, gate identitas segar dari store profil +
/// incognito, dan impor lewat [LocalLibraryStore] yang terdaftar di
/// DI. Nama/path berkas tidak pernah ditampilkan atau di-log di sini;
/// hasil penolakan hanya membawa kode alasan validator.
library;

import 'package:file_picker/file_picker.dart';

import '../../core/local_library/local_book_validator.dart';
import '../../core/local_library/local_library_store.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';

/// Snapshot gate segar; dibaca ulang tiap panggilan.
typedef LocalLibraryGateProvider = LocalLibraryGate Function();

/// Pemilih path berkas; null berarti user membatalkan. Di-inject di
/// test supaya picker platform tidak pernah dibuka.
typedef LocalBookPathPicker = Future<String?> Function();

/// Gate produksi dari profil aktif: identitas hanya dianggap termuat
/// bila store profil sudah termuat untuk user saat ini, bucket data
/// memakai `dataProfileId` (tamu terisolasi dari akun), Anak dan
/// incognito dibaca segar.
LocalLibraryGate localLibraryGateFrom(ViewerProfileStore profiles) {
  return LocalLibraryGate(
    identityLoaded: profiles.isLoadedForCurrentUser,
    ownerKey: profiles.ownerKey,
    profileId: profiles.dataProfileId.value,
    isKidsProfile: profiles.activeProfile.isKids,
    incognito: IncognitoMode.on,
  );
}

/// Picker produksi: hanya `.epub`/`.cbz`/`.pdf`. Ekstensi bukan
/// bukti — validator tetap memeriksa magic bytes + struktur.
Future<String?> pickLocalBookPath() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const <String>['epub', 'cbz', 'pdf'],
  );
  return file?.path;
}

/// Alur impor lengkap dengan gate dicek tiga kali: sebelum picker
/// dibuka, sesudah picker kembali (berkas belum dibaca), dan tepat
/// sebelum commit di store (identitas harus sama persis). Gate yang
/// menutup di tengah jalan membuang impor tanpa sisa.
Future<LocalBookImportResult> importPickedLocalBook({
  required LocalLibraryStore store,
  required LocalLibraryGateProvider gateProvider,
  LocalBookPathPicker picker = pickLocalBookPath,
}) async {
  final before = gateProvider();
  if (!before.canImport) {
    return const LocalBookImportResult.rejected(
      LocalBookRejectReason.gateClosed,
    );
  }
  final path = await picker();
  if (path == null) {
    return const LocalBookImportResult.rejected(
      LocalBookRejectReason.unreadableSource,
    );
  }
  final afterPick = gateProvider();
  if (!afterPick.canImport || !afterPick.sameIdentity(before)) {
    return const LocalBookImportResult.rejected(
      LocalBookRejectReason.gateClosed,
    );
  }
  return store.importFile(
    path,
    afterPick,
    gateStillOpen: () {
      final now = gateProvider();
      return now.canImport && now.sameIdentity(afterPick);
    },
  );
}
