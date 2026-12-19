/// Scheduler persisten OS untuk retry index Ekstensi
/// Terkelola + kontrak background yang jujur (B4).
///
/// Sebelum ronde ini retry index hanya timer dalam
/// proses (`hutatsu_plugin_index_retry.dart`): aplikasi
/// dibunuh = attempt, cooldown 429, dan jadwal hilang;
/// buka lagi bisa menghantam origin yang baru menjawab
/// 429 dan retry yang dijanjikan tidak pernah datang.
/// Modul ini menutup celah itu dengan tiga lapis:
///
/// 1. **Record persisten** ([IndexRetryDurableRecord]):
///    attempt berikutnya + `retryAt` + status exhausted,
///    disimpan atomik di cache perangkat. Nol URL, nol
///    judul, nol identitas profil di record — cooldown
///    adalah fakta origin, bukan data pengguna, jadi ia
///    sengaja bertahan melewati purge/ganti profil
///    (sama seperti cooldown dalam proses sebelumnya).
/// 2. **Planner kontrak OS** ([planIndexRetryOs]):
///    keputusan murni kapan memakai WorkManager
///    (Android), BGTask (iOS), atau timer dalam proses
///    saja, lengkap dengan constraint dan delay paling
///    awal. Gate Kids/incognito/identitas belum termuat
///    = batalkan kerja OS, record cooldown tetap.
/// 3. **Bridge** ([IndexRetryOsBridge]): saluran native
///    tipis schedule/cancel/takeDue. Kegagalan bridge
///    (platform tanpa handler, OS menolak) bukan error
///    fatal: jatuh ke timer dalam proses + record
///    persisten, dan keadaan itu dilaporkan jujur lewat
///    `osScheduled == false`, bukan diklaim terjadwal.
///
/// Kontrak jujur (tidak boleh dilanggar UI/pemasaran):
/// - `retryAt` adalah waktu **paling awal**, bukan janji
///   tepat waktu. WorkManager/BGTask bersifat
///   oportunistik: Doze, hemat baterai, Background App
///   Refresh mati, Low Power Mode, atau aplikasi
///   di-force-quit dapat menunda atau membatalkan.
/// - Worker OS Android hanya menstempel tanda "due"
///   (attempt + waktu) di penyimpanan lokal. Ia tidak
///   mengambil index, tidak memasang apa pun, tidak
///   menjalankan kode arbitrer, dan tidak menyentuh
///   jaringan — fetch nyata selalu lewat fetcher Dart
///   yang memeriksa gate profil segar + tanda tangan
///   index, saat aplikasi berikutnya hidup/resume atau
///   timer dalam proses menyala.
/// - Komunitas tidak masuk jalur ini dan tidak pernah
///   dipasang otomatis; retry hanya index resmi.
/// - Index yang diambil tetap index yang diterbitkan
///   server apa adanya; scheduler tidak mengklaim versi
///   index tertentu sudah live.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:path_provider/path_provider.dart';

import '../platform/platform_info.dart';

/// Nama unik kerja OS: satu retry index per perangkat,
/// enqueue baru menggantikan yang lama (dedupe), bukan
/// menumpuk worker per kegagalan.
const String indexRetryOsUniqueName = 'hutatsu-index-retry';

/// Delay minimum kerja OS. Retry yang sudah lewat waktu
/// (aplikasi dibunuh melewati `retryAt`) tetap menunggu
/// semenit: cooldown memang sudah terpenuhi, tetapi
/// stampede seketika saat boot tidak perlu.
const Duration indexRetryOsMinDelay = Duration(minutes: 1);

/// Delay maksimum kerja OS, sama dengan cap
/// `Retry-After` fetcher (7 hari). Nilai raksasa dari
/// record rusak dijepit, bukan dijadwalkan apa adanya.
const Duration indexRetryOsMaxDelay = Duration(days: 7);

/// Attempt retry maksimum yang boleh ada di record
/// persisten (sama dengan batas scheduler dalam
/// proses). Di luar itu record dianggap rusak.
const int indexRetryOsMaxAttempt = 12;

/// Teks kontrak untuk UI status retry. Satu sumber
/// supaya layar tidak mengarang janji sendiri.
const String indexRetryOsContractTextId =
    'Retry index dijadwalkan ke sistem operasi sebagai '
    'waktu paling awal, bukan janji tepat waktu: hemat '
    'baterai atau aplikasi yang ditutup paksa dapat '
    'menundanya. Pemeriksaan nyata berjalan saat '
    'aplikasi berikutnya dibuka.';

/// Kemampuan penjadwal OS perangkat ini.
enum IndexRetryOsCapability {
  /// Android: WorkManager one-time unique work.
  androidWorkManager,

  /// iOS: BGTaskScheduler (identifier refresh yang
  /// sudah terdaftar). Bridge native iOS untuk retry
  /// index belum ter-wire; sampai itu ada, schedule
  /// menjawab false dan fallback persisten+timer yang
  /// berlaku — planner tetap menyebut kemampuannya
  /// supaya wiring berikutnya tidak mengubah kontrak.
  iosBgTask,

  /// Desktop/tvOS/lainnya: timer dalam proses + record
  /// persisten saja.
  inProcessOnly,
}

/// Kemampuan dari fakta OS proses. tvOS membaca sebagai
/// iOS di [PlatformInfo]; pemanggil yang tahu form
/// factor TV wajib menurunkan ke [inProcessOnly] lewat
/// [isTv] supaya tidak menjanjikan BGTask di Apple TV.
IndexRetryOsCapability indexRetryOsCapabilityFor(
  PlatformInfo platform, {
  bool isTv = false,
}) {
  if (platform.isAndroid) {
    return IndexRetryOsCapability.androidWorkManager;
  }
  if (platform.isIos && !isTv) {
    return IndexRetryOsCapability.iosBgTask;
  }
  return IndexRetryOsCapability.inProcessOnly;
}

/// Snapshot gate profil saat keputusan diambil. Semua
/// fail-closed: identitas belum termuat, Kids, atau
/// incognito = nol kerja OS.
class IndexRetryOsGate {
  const IndexRetryOsGate({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
  });

  const IndexRetryOsGate.blocked()
    : identityLoaded = false,
      isKids = true,
      isIncognito = false;

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  bool get allowsOsWork =>
      identityLoaded && !isKids && !isIncognito;
}

/// Record retry yang bertahan melewati aplikasi
/// dibunuh. Sengaja minimal: tanpa URL origin, tanpa
/// judul entri, tanpa identitas profil.
class IndexRetryDurableRecord {
  const IndexRetryDurableRecord({
    required this.nextAttempt,
    required this.retryAt,
    required this.exhausted,
  });

  static const int currentVersion = 1;

  /// Attempt retry berikutnya (1..[indexRetryOsMaxAttempt]),
  /// atau 0 saat [exhausted].
  final int nextAttempt;

  /// Kapan retry berikutnya paling awal boleh
  /// menyentuh jaringan (cooldown).
  final DateTime retryAt;

  /// Batas retry habis: cooldown tetap ditegakkan
  /// sesudah restart, muat manual sesudah cooldown
  /// memulai attempt dari awal.
  final bool exhausted;

  String encode() => jsonEncode({
    'v': currentVersion,
    'attempt': nextAttempt,
    'retryAtMs': retryAt.millisecondsSinceEpoch,
    'exhausted': exhausted,
  });

  /// Decode ketat: tipe salah, versi asing, attempt di
  /// luar batas, atau `retryAt` bukan angka waras =
  /// null (record rusak dibuang, bukan ditebak).
  /// `retryAt` jauh di masa depan dijepit ke cap 7 hari
  /// dari [now] supaya jam perangkat/record rusak tidak
  /// mengunci retry selamanya; masa lalu dibiarkan
  /// (cooldown terpenuhi, planner memberi delay min).
  static IndexRetryDurableRecord? tryDecode(
    String? raw, {
    required DateTime now,
  }) {
    if (raw == null || raw.isEmpty || raw.length > 512) {
      return null;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map) return null;
    if (decoded['v'] != currentVersion) return null;
    final attempt = decoded['attempt'];
    final retryAtMs = decoded['retryAtMs'];
    final exhausted = decoded['exhausted'];
    if (attempt is! int || retryAtMs is! int) return null;
    if (exhausted is! bool) return null;
    if (exhausted) {
      if (attempt != 0) return null;
    } else if (attempt < 1 || attempt > indexRetryOsMaxAttempt) {
      return null;
    }
    // Epoch waras: sesudah 2020, sebelum 2100.
    if (retryAtMs < 1577836800000 || retryAtMs > 4102444800000) {
      return null;
    }
    var retryAt = DateTime.fromMillisecondsSinceEpoch(retryAtMs, isUtc: true);
    final cap = now.add(indexRetryOsMaxDelay);
    if (retryAt.isAfter(cap)) retryAt = cap;
    return IndexRetryDurableRecord(
      nextAttempt: attempt,
      retryAt: retryAt,
      exhausted: exhausted,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is IndexRetryDurableRecord &&
      other.nextAttempt == nextAttempt &&
      other.retryAt == retryAt &&
      other.exhausted == exhausted;

  @override
  int get hashCode => Object.hash(nextAttempt, retryAt, exhausted);
}

/// Keputusan planner untuk satu keadaan retry.
enum IndexRetryOsDecision {
  /// Jadwalkan kerja OS unik sesudah delay paling awal.
  scheduleOs,

  /// Platform tanpa penjadwal OS: timer dalam proses +
  /// record persisten saja.
  inProcessOnly,

  /// Gate profil memblokir: batalkan kerja OS, record
  /// cooldown tetap disimpan.
  holdGateCancelOs,

  /// Batas retry habis: batalkan kerja OS, record
  /// exhausted tetap menegakkan cooldown.
  exhaustedKeepCooldown,

  /// Tidak ada retry menunggu (sukses segar/belum
  /// gagal): hapus record + batalkan kerja OS.
  clearAll,
}

class IndexRetryOsPlan {
  const IndexRetryOsPlan({
    required this.decision,
    required this.uniqueName,
    this.earliestDelay,
    this.attempt = 0,
    this.requiresNetwork = true,
    this.requiresBatteryNotLow = true,
  });

  final IndexRetryOsDecision decision;
  final String uniqueName;

  /// Delay paling awal dari sekarang (terjepit
  /// [indexRetryOsMinDelay]..[indexRetryOsMaxDelay]);
  /// hanya untuk [IndexRetryOsDecision.scheduleOs].
  /// OS boleh menjalankan lebih lambat, tidak lebih
  /// cepat dari cooldown.
  final Duration? earliestDelay;

  final int attempt;

  /// Constraint kerja OS: index kecil, tetapi tetap
  /// jangan bangun di jaringan mati / baterai kritis.
  final bool requiresNetwork;
  final bool requiresBatteryNotLow;
}

/// Planner murni. [record] null = tidak ada retry
/// menunggu. Urutan: clear → exhausted → gate →
/// kemampuan platform.
IndexRetryOsPlan planIndexRetryOs({
  required IndexRetryDurableRecord? record,
  required IndexRetryOsCapability capability,
  required IndexRetryOsGate gate,
  required DateTime now,
}) {
  if (record == null) {
    return const IndexRetryOsPlan(
      decision: IndexRetryOsDecision.clearAll,
      uniqueName: indexRetryOsUniqueName,
    );
  }
  if (record.exhausted) {
    return const IndexRetryOsPlan(
      decision: IndexRetryOsDecision.exhaustedKeepCooldown,
      uniqueName: indexRetryOsUniqueName,
    );
  }
  if (!gate.allowsOsWork) {
    return IndexRetryOsPlan(
      decision: IndexRetryOsDecision.holdGateCancelOs,
      uniqueName: indexRetryOsUniqueName,
      attempt: record.nextAttempt,
    );
  }
  if (capability == IndexRetryOsCapability.inProcessOnly) {
    return IndexRetryOsPlan(
      decision: IndexRetryOsDecision.inProcessOnly,
      uniqueName: indexRetryOsUniqueName,
      attempt: record.nextAttempt,
    );
  }
  var delay = record.retryAt.difference(now);
  if (delay < indexRetryOsMinDelay) delay = indexRetryOsMinDelay;
  if (delay > indexRetryOsMaxDelay) delay = indexRetryOsMaxDelay;
  return IndexRetryOsPlan(
    decision: IndexRetryOsDecision.scheduleOs,
    uniqueName: indexRetryOsUniqueName,
    earliestDelay: delay,
    attempt: record.nextAttempt,
  );
}

/// Tanda "due" yang ditinggalkan worker OS. Membacanya
/// menghabiskannya (take), supaya satu tanda tidak
/// memicu fetch berulang.
class IndexRetryOsDue {
  const IndexRetryOsDue({required this.attempt, required this.at});

  final int attempt;
  final DateTime at;
}

/// Saluran native penjadwal OS. Semua metode menjawab
/// jujur false/null saat platform tidak mendukung atau
/// OS menolak; tidak pernah melempar ke pemanggil.
abstract interface class IndexRetryOsBridge {
  Future<bool> schedule(IndexRetryOsPlan plan);
  Future<bool> cancel();
  Future<IndexRetryOsDue?> takeDue();
}

/// Bridge MethodChannel produksi. Android ter-wire di
/// MainActivity (WorkManager); platform lain tanpa
/// handler menjawab false (fallback persisten+timer).
class MethodChannelIndexRetryOsBridge implements IndexRetryOsBridge {
  MethodChannelIndexRetryOsBridge({MethodChannel? channel})
    : _channel =
          channel ??
          const MethodChannel('hutatsu/index_retry_scheduler');

  final MethodChannel _channel;

  @override
  Future<bool> schedule(IndexRetryOsPlan plan) async {
    if (plan.decision != IndexRetryOsDecision.scheduleOs) {
      return false;
    }
    try {
      final ok = await _channel
          .invokeMethod<bool>('schedule', {
            'uniqueName': plan.uniqueName,
            'delayMs': plan.earliestDelay!.inMilliseconds,
            'attempt': plan.attempt,
            'requiresNetwork': plan.requiresNetwork,
            'requiresBatteryNotLow': plan.requiresBatteryNotLow,
          })
          .timeout(const Duration(seconds: 5));
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> cancel() async {
    try {
      final ok = await _channel
          .invokeMethod<bool>('cancel', {
            'uniqueName': indexRetryOsUniqueName,
          })
          .timeout(const Duration(seconds: 5));
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<IndexRetryOsDue?> takeDue() async {
    try {
      final raw = await _channel
          .invokeMapMethod<String, Object?>('takeDue')
          .timeout(const Duration(seconds: 5));
      if (raw == null) return null;
      final attempt = raw['attempt'];
      final atMs = raw['atMs'];
      if (attempt is! int || atMs is! int) return null;
      if (attempt < 1 || attempt > indexRetryOsMaxAttempt) {
        return null;
      }
      return IndexRetryOsDue(
        attempt: attempt,
        at: DateTime.fromMillisecondsSinceEpoch(atMs),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Penyimpanan record persisten. Implementasi wajib
/// tidak melempar: kegagalan simpan berarti fallback
/// timer dalam proses, bukan crash boot.
abstract interface class IndexRetryDurableStore {
  Future<IndexRetryDurableRecord?> read({required DateTime now});
  Future<void> write(IndexRetryDurableRecord record);
  Future<void> clear();
}

/// Store berkas atomik (tulis temp + rename) di
/// direktori support aplikasi (bukan cache yang bisa
/// dibersihkan OS saat storage kritis), pola sama dengan
/// cache index. Nol path dari masukan pengguna.
class FileIndexRetryDurableStore implements IndexRetryDurableStore {
  FileIndexRetryDurableStore({
    required Future<Directory> Function() directoryProvider,
  }) : _directoryProvider = directoryProvider;

  factory FileIndexRetryDurableStore.production() {
    return FileIndexRetryDurableStore(
      directoryProvider: () async {
        final cache = await getApplicationSupportDirectory();
        return Directory('${cache.path}/hutatsu_plugin_index');
      },
    );
  }

  final Future<Directory> Function() _directoryProvider;
  static int _tempCounter = 0;

  Future<File> _file() async {
    final dir = await _directoryProvider();
    return File('${dir.path}/index_retry_record.json');
  }

  @override
  Future<IndexRetryDurableRecord?> read({
    required DateTime now,
  }) async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      if (await file.length() > 512) return null;
      return IndexRetryDurableRecord.tryDecode(
        await file.readAsString(),
        now: now,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(IndexRetryDurableRecord record) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final temp = File(
        '${file.path}.tmp${_tempCounter++}',
      );
      await temp.writeAsString(record.encode(), flush: true);
      await temp.rename(file.path);
    } catch (_) {
      // Fallback timer dalam proses; bukan fatal.
    }
  }

  @override
  Future<void> clear() async {
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

/// Store dalam memori untuk test/seam.
class MemoryIndexRetryDurableStore implements IndexRetryDurableStore {
  IndexRetryDurableRecord? record;
  int writes = 0;
  int clears = 0;

  @override
  Future<IndexRetryDurableRecord?> read({
    required DateTime now,
  }) async => record;

  @override
  Future<void> write(IndexRetryDurableRecord value) async {
    writes++;
    record = value;
  }

  @override
  Future<void> clear() async {
    clears++;
    record = null;
  }
}
