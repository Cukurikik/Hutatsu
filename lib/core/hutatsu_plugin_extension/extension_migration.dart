/// Perencana migrasi koleksi paket APK ke R2 (R2.4).
///
/// Koleksi bisa ±10 GB, jadi migrasi dipecah batch berbatas byte +
/// jumlah, bisa dilanjutkan dari checkpoint kunci selesai, dan
/// setiap item diverifikasi hash+ukuran terhadap yang sudah ada
/// di R2: kunci sama + hash sama = lewati, kunci sama + hash beda
/// = konflik (tidak pernah ditimpa diam-diam), item di luar
/// allowlist/blacklist = ditolak terhitung. Paket resmi apa adanya
/// ke prefix ext-packages; komunitas ke ext-quarantine (tidak
/// disajikan Worker, user memilih sendiri sesudah promosi).
/// Modul perencana murni: unggahan sungguhan server/CI saja,
/// kredensial Cloudflare tidak pernah masuk aplikasi/modul ini.
library;

import 'extension_package_resolver.dart';

class HutatsuExtMigrationItem {
  const HutatsuExtMigrationItem({
    required this.channel,
    required this.siteId,
    required this.version,
    required this.fileName,
    required this.sha256,
    required this.size,
  });

  final HutatsuExtPackageChannel channel;
  final String siteId;
  final String version;
  final String fileName;
  final String sha256;
  final int size;

  String get key {
    final prefix = channel == HutatsuExtPackageChannel.official
        ? 'ext-packages'
        : 'ext-quarantine';
    return '$prefix/${channel.name}/$siteId/$version/$fileName';
  }
}

class HutatsuExtExistingObject {
  const HutatsuExtExistingObject({
    required this.key,
    required this.sha256,
    required this.size,
  });

  final String key;
  final String sha256;
  final int size;
}

enum HutatsuExtMigrationAction { upload, skipPresent, conflict, reject }

class HutatsuExtMigrationDecision {
  const HutatsuExtMigrationDecision({
    required this.item,
    required this.action,
    required this.reason,
  });

  final HutatsuExtMigrationItem item;
  final HutatsuExtMigrationAction action;
  final String reason;
}

class HutatsuExtMigrationPlan {
  const HutatsuExtMigrationPlan({
    required this.decisions,
    required this.batches,
    required this.uploadBytes,
    required this.totalBytes,
  });

  final List<HutatsuExtMigrationDecision> decisions;

  /// Batch item unggah saja, urutan masukan dipertahankan.
  final List<List<HutatsuExtMigrationItem>> batches;
  final int uploadBytes;
  final int totalBytes;

  int countOf(HutatsuExtMigrationAction action) =>
      decisions.where((d) => d.action == action).length;
}

final RegExp _siteRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');
final RegExp _versionRe =
    RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$');
final RegExp _fileRe = RegExp(r'^[a-z0-9][a-z0-9._-]*\.apk$');
final RegExp _shaRe = RegExp(r'^[0-9a-f]{64}$');
const Set<String> _blacklistSites = {
  'animeindo',
  'animeindo-cloud',
  'myanimeku',
};
const int hutatsuExtMigrationMaxItemBytes = 512 * 1024 * 1024;

String? _rejectReason(HutatsuExtMigrationItem item) {
  if (!_siteRe.hasMatch(item.siteId)) return 'siteId di luar allowlist';
  if (_blacklistSites.contains(item.siteId)) return 'siteId blacklist';
  if (!_versionRe.hasMatch(item.version)) return 'version tidak sah';
  if (!_fileRe.hasMatch(item.fileName) || item.fileName.contains('..')) {
    return 'fileName di luar allowlist';
  }
  if (!_shaRe.hasMatch(item.sha256)) return 'sha256 tidak sah';
  if (item.size <= 0 || item.size > hutatsuExtMigrationMaxItemBytes) {
    return 'size di luar batas';
  }
  return null;
}

/// Susun rencana migrasi. [completedKeys] adalah checkpoint run
/// sebelumnya: item unggah yang kuncinya sudah selesai dilewati
/// hanya bila objek R2-nya terbukti hash+ukuran sama; checkpoint
/// tanpa bukti objek tidak dipercaya (tetap unggah/verifikasi).
HutatsuExtMigrationPlan planHutatsuExtMigration(
  List<HutatsuExtMigrationItem> items,
  List<HutatsuExtExistingObject> existing, {
  Set<String> completedKeys = const {},
  int maxBatchBytes = 512 * 1024 * 1024,
  int maxBatchItems = 50,
}) {
  if (maxBatchBytes <= 0 || maxBatchItems <= 0) {
    throw ArgumentError('batas batch harus positif');
  }
  final existingByKey = <String, HutatsuExtExistingObject>{};
  final ambiguousKeys = <String>{};
  for (final object in existing) {
    final prior = existingByKey[object.key];
    if (prior == null) {
      existingByKey[object.key] = object;
    } else if (prior.sha256 != object.sha256 || prior.size != object.size) {
      ambiguousKeys.add(object.key);
    }
  }
  final decisions = <HutatsuExtMigrationDecision>[];
  final seenKeys = <String>{};
  final uploads = <HutatsuExtMigrationItem>[];
  var uploadBytes = 0;
  var totalBytes = 0;
  for (final item in items) {
    final reject = _rejectReason(item);
    if (reject != null) {
      decisions.add(HutatsuExtMigrationDecision(
        item: item,
        action: HutatsuExtMigrationAction.reject,
        reason: reject,
      ));
      continue;
    }
    totalBytes += item.size;
    if (!seenKeys.add(item.key)) {
      decisions.add(HutatsuExtMigrationDecision(
        item: item,
        action: HutatsuExtMigrationAction.reject,
        reason: 'kunci duplikat di manifest migrasi',
      ));
      continue;
    }
    if (ambiguousKeys.contains(item.key)) {
      decisions.add(HutatsuExtMigrationDecision(
        item: item,
        action: HutatsuExtMigrationAction.conflict,
        reason: 'objek R2 duplikat beda hash/ukuran; verifikasi manual',
      ));
      continue;
    }
    final present = existingByKey[item.key];
    if (present != null &&
        present.sha256 == item.sha256 &&
        present.size == item.size) {
      decisions.add(HutatsuExtMigrationDecision(
        item: item,
        action: HutatsuExtMigrationAction.skipPresent,
        reason: completedKeys.contains(item.key)
            ? 'checkpoint + hash R2 cocok'
            : 'sudah ada di R2, hash cocok',
      ));
      continue;
    }
    if (present != null) {
      decisions.add(HutatsuExtMigrationDecision(
        item: item,
        action: HutatsuExtMigrationAction.conflict,
        reason: 'kunci ada di R2 tetapi hash/ukuran beda; '
            'tidak ditimpa, butuh keputusan manual',
      ));
      continue;
    }
    decisions.add(HutatsuExtMigrationDecision(
      item: item,
      action: HutatsuExtMigrationAction.upload,
      reason: completedKeys.contains(item.key)
          ? 'checkpoint tanpa bukti objek R2; unggah ulang'
          : 'belum ada di R2',
    ));
    uploads.add(item);
    uploadBytes += item.size;
  }

  final batches = <List<HutatsuExtMigrationItem>>[];
  var current = <HutatsuExtMigrationItem>[];
  var currentBytes = 0;
  for (final item in uploads) {
    final wouldOverflow = current.isNotEmpty &&
        (current.length >= maxBatchItems ||
            currentBytes + item.size > maxBatchBytes);
    if (wouldOverflow) {
      batches.add(List.unmodifiable(current));
      current = <HutatsuExtMigrationItem>[];
      currentBytes = 0;
    }
    current.add(item);
    currentBytes += item.size;
  }
  if (current.isNotEmpty) batches.add(List.unmodifiable(current));

  return HutatsuExtMigrationPlan(
    decisions: List.unmodifiable(decisions),
    batches: List.unmodifiable(batches),
    uploadBytes: uploadBytes,
    totalBytes: totalBytes,
  );
}
