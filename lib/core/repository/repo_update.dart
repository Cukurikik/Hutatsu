/// AY25 — update repo & hitungan kepala, murni bersama semua ekosistem DEX.
///
/// Empat keadaan cek dinyatakan apa adanya: mutakhir hanya bila cek
/// segar membuktikan nol update; ada hanya bila cek segar menemukan
/// update; unknown bila yang tersaji stale (daftar lama tak diklaim
/// segar); gagal bila cek melempar (beda dari unknown). Update-all
/// dari unknown/gagal tidak boleh instal diam-diam — cek ulang dulu.
library;

enum UpdateCheckState { upToDate, updatesAvailable, unknown, failed }

/// Derivasi jujur: gagal > unknown(stale) > ada > mutakhir.
UpdateCheckState deriveUpdateCheckState({
  required bool stale,
  required bool errored,
  required int updateCount,
}) {
  if (errored) return UpdateCheckState.failed;
  if (stale) return UpdateCheckState.unknown;
  if (updateCount > 0) return UpdateCheckState.updatesAvailable;
  return UpdateCheckState.upToDate;
}

/// Update-all hanya dari cek segar yang menemukan update. Repo
/// removed/critical maupun daftar stale/gagal tak pernah terinstal
/// diam-diam lewat jalur ini.
bool updateAllAllowed(UpdateCheckState state) =>
    state == UpdateCheckState.updatesAvailable;

enum UpdateItemOutcome { updated, failed, refused, skippedOptOut }

class UpdateReceiptItem {
  const UpdateReceiptItem({
    required this.pkg,
    required this.name,
    required this.outcome,
  });

  final String pkg;
  final String name;
  final UpdateItemOutcome outcome;
}

/// Tanda terima update-all per item: nama tiap hasil, bukan hanya
/// hitungan berhasil yang menyenyapkan kegagalan.
class UpdateAllReceipt {
  const UpdateAllReceipt(this.items);

  final List<UpdateReceiptItem> items;

  int countOf(UpdateItemOutcome outcome) =>
      items.where((i) => i.outcome == outcome).length;

  int get updatedCount => countOf(UpdateItemOutcome.updated);

  bool get hasFailures =>
      countOf(UpdateItemOutcome.failed) > 0 ||
      countOf(UpdateItemOutcome.refused) > 0;

  List<String> namesOf(UpdateItemOutcome outcome) => [
    for (final i in items)
      if (i.outcome == outcome) i.name,
  ];
}

enum RepoHeaderAction { refresh, check, updateAll, remove }

/// Keadaan sibuk kepala (cek/update berjalan) menonaktifkan tetangga
/// konfliknya: refresh/check/update-all/remove semua menunggu,
/// bukan guard senyap yang terlihat bisa diketuk.
bool repoHeaderActionEnabled({
  required RepoHeaderAction action,
  required bool checking,
  required bool updating,
}) => !checking && !updating;

/// Hitungan kepala = baris tersaring yang benar-benar tampil
/// (search/bahasa/filter lain), bukan total indeks repo.
int headerRowCount({required int totalRows, required int filteredRows}) =>
    filteredRows;
