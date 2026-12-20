/// Pusat Unduhan sejati (UX6) — model murni di atas seam existing.
///
/// Audit 19 Des 2026 pada branch ini: tab Unduhan sudah ada
/// (Episode/Manga/Novel), perpustakaan poster sudah mengelompokkan
/// per judul, ringkasan selesai + byte sudah ada, dan retry per
/// item sudah ada di layar detail judul. Yang belum ada adalah
/// permukaan antrean itu sendiri: urutan tunggu yang bisa diseret
/// prioritasnya, perkiraan ruang yang masih akan dipakai antrean,
/// dan alasan gagal + retry per item tanpa membuka detail.
///
/// Modul ini hanya model murni: tidak memulai/menghentikan unduhan,
/// tidak menyentuh kebijakan metered/Wi-Fi B8, dan tidak menduplikat
/// DownloadManager. Mesin tetap pemilik antrean; di sini hanya
/// urutan tampil, pengelompokan, estimasi, dan gate.
///
/// Gate fail-closed urutan sama dengan permukaan lain: identitas
/// belum termuat, lalu profil Kids, lalu incognito. Saat terblokir
/// pusat unduhan tidak menampilkan judul apa pun. Record smart
/// milik profil lain tidak pernah tampil di profil ini; record
/// manual/legacy tanpa profil adalah tingkat perangkat (pola B8).
library;

import '../../core/download/download_record.dart';

/// Konteks gate pusat unduhan. Semua wajib eksplisit dari
/// pemanggil; tidak ada default longgar.
class DownloadCenterGateContext {
  const DownloadCenterGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.activeProfileId,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// Profil aktif untuk penyaringan record smart milik profil
  /// lain. Null hanya sah saat identitas belum termuat (terblokir).
  final String? activeProfileId;
}

/// Alasan pusat unduhan terblokir.
enum DownloadCenterBlock { none, identityNotLoaded, kidsProfile, incognito }

/// Evaluasi gate fail-closed: identitas, lalu Kids, lalu incognito.
DownloadCenterBlock downloadCenterBlock(DownloadCenterGateContext context) {
  if (!context.identityLoaded) {
    return DownloadCenterBlock.identityNotLoaded;
  }
  if (context.isKids) return DownloadCenterBlock.kidsProfile;
  if (context.incognito) return DownloadCenterBlock.incognito;
  return DownloadCenterBlock.none;
}

/// Pesan blokir jujur, tanpa menyebut judul/count apa pun.
String downloadCenterBlockMessage(DownloadCenterBlock block) =>
    switch (block) {
      DownloadCenterBlock.none => '',
      DownloadCenterBlock.identityNotLoaded =>
        'Download queue is unavailable until your profile has loaded.',
      DownloadCenterBlock.kidsProfile =>
        'Download queue is not available on a Kids profile.',
      DownloadCenterBlock.incognito =>
        'Download queue is not available while incognito mode is on.',
    };

/// Record yang boleh tampil di pusat unduhan profil ini.
/// Terblokir = kosong. Record smart profil lain disaring; record
/// manual/legacy (profileId null) tingkat perangkat tetap tampil.
List<DownloadRecord> visibleDownloadCenterRecords(
  List<DownloadRecord> records,
  DownloadCenterGateContext context,
) {
  if (downloadCenterBlock(context) != DownloadCenterBlock.none) {
    return const [];
  }
  return [
    for (final rec in records)
      if (rec.profileId == null || rec.profileId == context.activeProfileId)
        rec,
  ];
}

/// Item yang sedang menunggu slot: hanya ini yang prioritasnya
/// bisa diseret. Yang sedang berjalan tidak pernah diinterupsi
/// reorder; pause pengguna juga tidak (tidak auto-resume).
bool downloadCenterCanReorder(DownloadRecord rec) =>
    rec.status == DownloadStatus.queued;

/// Item gagal yang bisa di-retry manual per item. Cermin aturan
/// manualRetryRecord di DownloadManager: torrent tidak di-retry
/// dari sini (dipasang ulang dari detail), selesai/aktif tidak.
bool downloadCenterCanRetry(DownloadRecord rec) =>
    !rec.isTorrent &&
    (rec.status == DownloadStatus.failed ||
        rec.status == DownloadStatus.unsupported ||
        rec.status == DownloadStatus.canceled);

/// Urutan antrean tunggu: prioritas tersimpan lebih dulu (kecil =
/// lebih awal), legacy tanpa prioritas sesudahnya menurut waktu
/// dibuat, id sebagai penentu akhir yang stabil.
List<DownloadRecord> downloadCenterQueueOrder(List<DownloadRecord> records) {
  final waiting = records.where(downloadCenterCanReorder).toList();
  waiting.sort((a, b) {
    final pa = a.queuePriority;
    final pb = b.queuePriority;
    if (pa != null && pb != null && pa != pb) return pa.compareTo(pb);
    if (pa != null && pb == null) return -1;
    if (pa == null && pb != null) return 1;
    final created = a.createdAt.compareTo(b.createdAt);
    return created != 0 ? created : a.id.compareTo(b.id);
  });
  return waiting;
}

/// Hasil seret prioritas: daftar id urutan baru, atau null bila
/// indeks tidak sah. [newIndex] adalah indeks tujuan sesudah item
/// diangkat (konvensi onReorderItem ReorderableListView).
List<String>? downloadCenterReorderedIds(
  List<String> ids,
  int oldIndex,
  int newIndex,
) {
  if (oldIndex < 0 || oldIndex >= ids.length) return null;
  final target = newIndex;
  if (target < 0 || target >= ids.length) return null;
  if (target == oldIndex) return List.of(ids);
  final out = List.of(ids);
  final moved = out.removeAt(oldIndex);
  out.insert(target, moved);
  return out;
}

/// Satu grup judul di pusat unduhan.
class DownloadCenterGroup {
  const DownloadCenterGroup({
    required this.showId,
    required this.showTitle,
    required this.items,
  });

  final String showId;
  final String showTitle;

  /// Item belum selesai grup ini, urutan antrean lalu status.
  final List<DownloadRecord> items;
}

/// Perkiraan ruang pusat unduhan. Ukuran tak diketahui tidak
/// pernah dihitung nol: dihitung terpisah sebagai count.
class DownloadCenterSpace {
  const DownloadCenterSpace({
    required this.doneBytesKnown,
    required this.doneUnknownSizeCount,
    required this.pendingBytesKnown,
    required this.pendingUnknownSizeCount,
  });

  /// Byte berkas selesai yang ukurannya diketahui.
  final int doneBytesKnown;
  final int doneUnknownSizeCount;

  /// Sisa byte yang diperkirakan masih akan dipakai item belum
  /// selesai (bytesTotal dikurangi progres yang sudah turun).
  final int pendingBytesKnown;
  final int pendingUnknownSizeCount;
}

/// Model pusat unduhan siap tampil.
class DownloadCenterModel {
  const DownloadCenterModel({
    required this.block,
    required this.queue,
    required this.groups,
    required this.failed,
    required this.space,
  });

  final DownloadCenterBlock block;

  /// Antrean tunggu urutan prioritas (bisa diseret).
  final List<DownloadRecord> queue;

  /// Item belum selesai (aktif + tunggu + pause + gagal)
  /// dikelompokkan per judul.
  final List<DownloadCenterGroup> groups;

  /// Item gagal/tidak didukung/dibatalkan, terbaru dulu.
  final List<DownloadRecord> failed;

  final DownloadCenterSpace space;

  bool get isBlocked => block != DownloadCenterBlock.none;
}

int _statusRank(DownloadStatus status) => switch (status) {
  DownloadStatus.downloading => 0,
  DownloadStatus.finalizing => 1,
  DownloadStatus.resolving => 2,
  DownloadStatus.queued => 3,
  DownloadStatus.paused => 4,
  DownloadStatus.failed => 5,
  DownloadStatus.unsupported => 6,
  DownloadStatus.canceled => 7,
  DownloadStatus.done => 8,
};

/// Bangun model dari record mentah + konteks gate. Terblokir =
/// model kosong total (nol judul, nol hitungan bocor).
DownloadCenterModel buildDownloadCenterModel(
  List<DownloadRecord> records,
  DownloadCenterGateContext context,
) {
  final block = downloadCenterBlock(context);
  const emptySpace = DownloadCenterSpace(
    doneBytesKnown: 0,
    doneUnknownSizeCount: 0,
    pendingBytesKnown: 0,
    pendingUnknownSizeCount: 0,
  );
  if (block != DownloadCenterBlock.none) {
    return DownloadCenterModel(
      block: block,
      queue: const [],
      groups: const [],
      failed: const [],
      space: emptySpace,
    );
  }
  final visible = visibleDownloadCenterRecords(records, context);
  final queue = downloadCenterQueueOrder(visible);
  final queueIndex = {for (var i = 0; i < queue.length; i++) queue[i].id: i};

  var doneBytes = 0;
  var doneUnknown = 0;
  var pendingBytes = 0;
  var pendingUnknown = 0;
  for (final rec in visible) {
    if (rec.status == DownloadStatus.done) {
      if (rec.bytesTotal > 0) {
        doneBytes += rec.bytesTotal;
      } else {
        doneUnknown++;
      }
    } else if (rec.status != DownloadStatus.failed &&
        rec.status != DownloadStatus.unsupported &&
        rec.status != DownloadStatus.canceled) {
      if (rec.bytesTotal > 0) {
        final progress = rec.progress.clamp(0.0, 1.0);
        pendingBytes += (rec.bytesTotal * (1 - progress)).round();
      } else {
        pendingUnknown++;
      }
    }
  }

  final byShow = <String, List<DownloadRecord>>{};
  for (final rec in visible) {
    if (rec.status == DownloadStatus.done) continue;
    (byShow[rec.showId] ??= []).add(rec);
  }
  final groups = <DownloadCenterGroup>[];
  for (final entry in byShow.entries) {
    final items = List.of(entry.value)
      ..sort((a, b) {
        final qa = queueIndex[a.id];
        final qb = queueIndex[b.id];
        if (qa != null && qb != null) return qa.compareTo(qb);
        final rank = _statusRank(a.status).compareTo(_statusRank(b.status));
        if (rank != 0) return rank;
        final created = a.createdAt.compareTo(b.createdAt);
        return created != 0 ? created : a.id.compareTo(b.id);
      });
    groups.add(
      DownloadCenterGroup(
        showId: entry.key,
        showTitle: items.first.showTitle,
        items: List.unmodifiable(items),
      ),
    );
  }
  groups.sort((a, b) {
    // Grup dengan item berjalan/tunggu terdepan tampil dulu.
    final ra = _statusRank(a.items.first.status);
    final rb = _statusRank(b.items.first.status);
    if (ra != rb) return ra.compareTo(rb);
    return a.showTitle.toLowerCase().compareTo(b.showTitle.toLowerCase());
  });

  final failed =
      visible
          .where(
            (r) =>
                r.status == DownloadStatus.failed ||
                r.status == DownloadStatus.unsupported ||
                r.status == DownloadStatus.canceled,
          )
          .toList()
        ..sort((a, b) {
          final created = b.createdAt.compareTo(a.createdAt);
          return created != 0 ? created : a.id.compareTo(b.id);
        });

  return DownloadCenterModel(
    block: block,
    queue: List.unmodifiable(queue),
    groups: List.unmodifiable(groups),
    failed: List.unmodifiable(failed),
    space: DownloadCenterSpace(
      doneBytesKnown: doneBytes,
      doneUnknownSizeCount: doneUnknown,
      pendingBytesKnown: pendingBytes,
      pendingUnknownSizeCount: pendingUnknown,
    ),
  );
}

/// Alasan gagal aman tampil: URL (bisa memuat token sumber) dan
/// spasi berlebih dibuang, dipotong jujur. Null = tidak ada alasan
/// tercatat, pemanggil menampilkan label generik.
String? downloadCenterFailureReason(DownloadRecord rec) {
  final raw = rec.error?.trim();
  if (raw == null || raw.isEmpty) return null;
  var cleaned = raw.replaceAll(RegExp(r'https?://\S+'), '[link]');
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (cleaned.isEmpty) return null;
  const maxLength = 160;
  if (cleaned.length > maxLength) {
    cleaned = '${cleaned.substring(0, maxLength - 1)}…';
  }
  return cleaned;
}
