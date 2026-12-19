/// Penyedia record terpasang Ekstensi Terkelola:
/// penyimpanan device-local yang diisi install
/// manager/index dan dibaca loader record produksi
/// lewat seam [HutatsuInstalledRecordsSource] yang
/// didaftarkan di lapisan DI.
///
/// Batas kepercayaan jujur:
///
/// 1. Kotak Hive ini keadaan lokal perangkat yang
///    tepercaya sebatas preferensi lokal lain; ia
///    TIDAK masuk backup/sync (allowlist backup
///    tidak memuat namanya) dan tidak pernah diisi
///    dari network oleh modul ini. Install
///    manager/index adalah satu-satunya penulis
///    lewat [HutatsuInstalledRecordStore.put];
///    provenance resmi/komunitas + pin
///    `entrySha256` adalah klaim penulis itu
///    (caveat fondasi), bukan klaim store.
/// 2. Store TIDAK menafsirkan byte manifest/entry
///    dan TIDAK menjalankan kode apa pun. Record
///    mentah yang diserahkan tetap wajib lewat
///    loader record produksi: pin diverifikasi
///    sebelum parse, gate Kids/incognito/identitas
///    sebelum sumber dipanggil dan sesudahnya,
///    NSFW tanpa toggle 18+ dibuang, komunitas
///    tanpa pilihan eksplisit dibuang dan yang
///    lolos berlabel belum terverifikasi +
///    karantina, runtime arbitrer ditolak utuh.
/// 3. Opt-in profil, pilihan eksplisit komunitas,
///    dan consent binding disimpan PER KUNCI
///    PROFIL (`owner:profileId`): profil lain —
///    termasuk profil ber-id sama di akun lain —
///    tidak mewarisi persetujuan siapa pun. Kunci
///    profil tidak diketahui/melempar = semua
///    flag mati dan consent kosong (fail-closed);
///    record tetap diserahkan supaya loader/rute
///    hub yang memutuskan gate, bukan store.
/// 4. Entri kotak yang rusak (JSON duplikat kunci,
///    field tak dikenal/kredensial, base64 tidak
///    kanonik, pin rusak, provenance tak dikenal,
///    consent ber-id lain, byte melebihi cap
///    loader) dilewati fail-closed per entri:
///    tidak pernah tampil, dan tidak menggagalkan
///    entri sah lain. Kotak yang gagal dibaca
///    melempar apa adanya ke loader = hub gagal
///    jujur, bukan kosong karangan.
library;

import 'dart:convert';

import 'package:hive/hive.dart';

import '../../hive/safe_box.dart';
import '../executor_host/hutatsu_plugin_declarative_record_loader.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';

/// Cap kunci profil per entri (opt-in/pilihan/
/// consent); profil aplikasi jauh di bawah ini.
const int hutatsuManagedRecordMaxProfileKeys = 64;

/// Cap panjang kunci profil `owner:profileId`.
const int hutatsuManagedRecordMaxProfileKeyLength =
    256;

final RegExp _pluginIdPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$',
);
final RegExp _pinPattern = RegExp(r'^[0-9a-f]{64}$');

bool _isValidProfileKey(String key) {
  if (key.isEmpty ||
      key.length >
          hutatsuManagedRecordMaxProfileKeyLength) {
    return false;
  }
  for (final unit in key.codeUnits) {
    if (unit <= 0x20 || unit == 0x7f) return false;
  }
  return true;
}

bool _isValidBytes(List<int> bytes, int maxBytes) {
  if (bytes.isEmpty || bytes.length > maxBytes) {
    return false;
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) return false;
  }
  return true;
}

/// Satu record terpasang sebagaimana disimpan
/// install manager/index: byte mentah + pin +
/// provenance + persetujuan per kunci profil.
/// Byte/koleksi disalin defensif tak bisa diubah.
class HutatsuManagedInstalledEntry {
  HutatsuManagedInstalledEntry({
    required List<int> manifestBytes,
    required List<int> entryBytes,
    required this.entrySha256Pin,
    required this.provenance,
    Set<String> enabledProfileKeys = const {},
    Set<String> communitySelectedProfileKeys = const {},
    Map<String, HutatsuPluginConsentBinding>
        consentBindingsByProfile = const {},
    this.quarantineUntilWallClockMs,
  })  : manifestBytes =
            List.unmodifiable(manifestBytes),
        entryBytes = List.unmodifiable(entryBytes),
        enabledProfileKeys =
            Set.unmodifiable(enabledProfileKeys),
        communitySelectedProfileKeys = Set.unmodifiable(
          communitySelectedProfileKeys,
        ),
        consentBindingsByProfile = Map.unmodifiable(
          consentBindingsByProfile,
        );

  final List<int> manifestBytes;
  final List<int> entryBytes;

  /// Pin `entrySha256` dari index/manifest
  /// terverifikasi (anti-TOFU).
  final String entrySha256Pin;

  final HutatsuExtensionProvenance provenance;

  /// Kunci profil yang opt-in eksplisit.
  final Set<String> enabledProfileKeys;

  /// Kunci profil yang memilih komunitas ini
  /// secara eksplisit; tanpa kunci profil aktif
  /// di sini record komunitas dibuang loader.
  final Set<String> communitySelectedProfileKeys;

  /// Consent binding per kunci profil yang
  /// menyetujui manifest persis ini.
  final Map<String, HutatsuPluginConsentBinding>
      consentBindingsByProfile;

  /// Akhir karantina komunitas wall-clock ms;
  /// null = host menahan fail-closed.
  final int? quarantineUntilWallClockMs;
}

/// Store record terpasang + sumber loader-nya.
/// Satu instans didaftarkan di DI bersama
/// [source]-nya sebagai
/// [HutatsuInstalledRecordsSource].
class HutatsuInstalledRecordStore {
  HutatsuInstalledRecordStore(
    this._box, {
    required String? Function() profileKeyProvider,
  }) : _profileKeyProvider = profileKeyProvider;

  final Box<String> _box;
  final String? Function() _profileKeyProvider;

  /// Rantai serial mutasi: dua penulis/purge tidak
  /// pernah menyela transaksi satu sama lain.
  Future<void> _mutationTail = Future.value();

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _mutationTail.then((_) => work());
    _mutationTail = result.then(
      (_) {},
      onError: (_) {},
    );
    return result;
  }

  /// Nama kotak device-local; sengaja tidak ada
  /// di allowlist backup/sync mana pun.
  static const String boxName =
      'hutatsu_managed_extensions';

  static const int schemaVersion = 1;

  static Future<HutatsuInstalledRecordStore> open({
    required String? Function() profileKeyProvider,
  }) async {
    return HutatsuInstalledRecordStore(
      await openBoxSafely<String>(boxName),
      profileKeyProvider: profileKeyProvider,
    );
  }

  /// Sumber record untuk loader produksi/DI.
  HutatsuInstalledRecordsSource get source =>
      loadRecords;

  int get storedCount => _box.length;

  /// Record mentah untuk profil aktif saat ini.
  /// Urutan deterministik per id; pindai dibatasi
  /// cap loader. Entri rusak dilewati (lihat doc
  /// library); kegagalan membaca kotak melempar.
  Future<List<HutatsuInstalledExtensionRecord>>
      loadRecords() async {
    String? profileKey;
    try {
      profileKey = _profileKeyProvider();
    } catch (_) {
      // Identitas profil tidak terbaca: semua
      // persetujuan dianggap tidak ada.
      profileKey = null;
    }
    if (profileKey != null &&
        !_isValidProfileKey(profileKey)) {
      profileKey = null;
    }
    final keys = _box.keys
        .whereType<String>()
        .toList()
      ..sort();
    final records =
        <HutatsuInstalledExtensionRecord>[];
    var scanned = 0;
    for (final key in keys) {
      if (scanned >=
          hutatsuDeclarativeLoaderMaxScanned) {
        break;
      }
      scanned++;
      final raw = _box.get(key);
      if (raw == null) continue;
      final entry = _decodeEntry(key, raw);
      if (entry == null) continue;
      records.add(
        HutatsuInstalledExtensionRecord(
          manifestBytes: entry.manifestBytes,
          entryBytes: entry.entryBytes,
          entrySha256Pin: entry.entrySha256Pin,
          provenance: entry.provenance,
          enabledForProfile: profileKey != null &&
              entry.enabledProfileKeys
                  .contains(profileKey),
          consentBinding: profileKey == null
              ? null
              : entry.consentBindingsByProfile[
                  profileKey],
          communityExplicitlySelected:
              profileKey != null &&
                  entry.communitySelectedProfileKeys
                      .contains(profileKey),
          quarantineUntilWallClockMs:
              entry.quarantineUntilWallClockMs,
        ),
      );
    }
    return records;
  }

  /// Tulis/ganti record terpasang. Hanya install
  /// manager/index host yang memanggil ini sesudah
  /// verifikasinya sendiri; bentuk yang tidak sah
  /// ditolak [ArgumentError] dan tidak disimpan.
  /// Byte tidak di-parse di sini — loader yang
  /// memverifikasi pin sebelum parse.
  Future<void> put(
    String pluginId,
    HutatsuManagedInstalledEntry entry,
  ) {
    return _serial(() async {
      _validateEntry(pluginId, entry);
      await _box.put(
        pluginId,
        jsonEncode(_encodeEntry(entry)),
      );
    });
  }

  /// Baca satu entri tersimpan ter-decode ketat;
  /// null = tidak ada/rusak (fail-closed).
  HutatsuManagedInstalledEntry? readEntry(
    String pluginId,
  ) {
    if (!_pluginIdPattern.hasMatch(pluginId)) {
      return null;
    }
    final raw = _box.get(pluginId);
    if (raw == null) return null;
    return _decodeEntry(pluginId, raw);
  }

  /// Tulis record secara atomik setara transaksi:
  /// tulis kunci staging (bukan id plugin sah,
  /// jadi tidak pernah terbaca loader), verifikasi
  /// baca-balik staging persis, periksa
  /// [commitGuard] (gate/profil segar) tepat
  /// sebelum ganti, lalu satu put final + verifikasi
  /// baca-balik + hapus staging. Kegagalan di tahap
  /// mana pun: record lama yang bagus dipulihkan
  /// apa adanya (atau ketiadaan record dipulihkan),
  /// staging dibersihkan, galat diteruskan —
  /// pemanggil tidak pernah boleh mengklaim
  /// terpasang. Guard menolak = false, record lama
  /// utuh, staging bersih.
  Future<bool> putAtomically(
    String pluginId,
    HutatsuManagedInstalledEntry entry, {
    bool Function()? commitGuard,
  }) {
    return _serial(() async {
      _validateEntry(pluginId, entry);
      final encoded = jsonEncode(_encodeEntry(entry));
      final stagingKey = '~staging~$pluginId';
      final oldRaw = _box.get(pluginId);
      var swapped = false;
      try {
        await _box.put(stagingKey, encoded);
        if (_box.get(stagingKey) != encoded) {
          throw StateError(
            'staging record tidak terbaca persis',
          );
        }
        if (commitGuard != null && !commitGuard()) {
          await _box.delete(stagingKey);
          return false;
        }
        await _box.put(pluginId, encoded);
        swapped = true;
        if (_box.get(pluginId) != encoded) {
          throw StateError(
            'record final tidak terbaca persis',
          );
        }
        await _box.delete(stagingKey);
        return true;
      } catch (_) {
        // Pulihkan keadaan lama persis; staging
        // selalu dibersihkan supaya tidak menumpuk
        // dan tidak ikut terpindai loader.
        try {
          if (swapped || _box.get(pluginId) != oldRaw) {
            if (oldRaw == null) {
              await _box.delete(pluginId);
            } else {
              await _box.put(pluginId, oldRaw);
            }
          }
        } catch (_) {
          // Rollback gagal: galat asal tetap yang
          // diteruskan; record hasil tidak diklaim
          // terpasang oleh penulis.
        }
        try {
          await _box.delete(stagingKey);
        } catch (_) {}
        rethrow;
      }
    });
  }

  /// Hapus record terpasang (uninstall). Id tidak
  /// dikenal = tidak ada yang berubah.
  Future<void> remove(String pluginId) {
    if (!_pluginIdPattern.hasMatch(pluginId)) {
      return Future.value();
    }
    return _serial(() => _box.delete(pluginId));
  }

  /// Purge persetujuan satu kunci profil (ganti
  /// profil/logout profil/flip Kids-incognito/
  /// hapus profil): opt-in, pilihan eksplisit
  /// komunitas, dan consent kunci itu dicabut dari
  /// semua entri; persetujuan profil lain utuh.
  Future<void> purgeProfileApprovals(
    String profileKey,
  ) =>
      forgetProfile(profileKey);

  /// Purge seluruh persetujuan semua profil
  /// (logout akun): tidak ada opt-in/pilihan/
  /// consent yang diwarisi akun/profil berikut;
  /// masuk lagi wajib opt-in ulang. Entri rusak
  /// yang persetujuannya tidak bisa dibuktikan
  /// ikut dihapus fail-closed; byte record sah
  /// tetap tersimpan tanpa persetujuan siapa pun.
  Future<void> purgeAllApprovals() {
    return _serial(() async {
      for (final key
          in _box.keys.whereType<String>().toList()) {
        final raw = _box.get(key);
        if (raw == null) continue;
        final entry = _decodeEntry(key, raw);
        if (entry == null) {
          await _box.delete(key);
          continue;
        }
        if (entry.enabledProfileKeys.isEmpty &&
            entry.communitySelectedProfileKeys.isEmpty &&
            entry.consentBindingsByProfile.isEmpty) {
          continue;
        }
        await _box.put(
          key,
          jsonEncode(
            _encodeEntry(
              HutatsuManagedInstalledEntry(
                manifestBytes: entry.manifestBytes,
                entryBytes: entry.entryBytes,
                entrySha256Pin: entry.entrySha256Pin,
                provenance: entry.provenance,
                quarantineUntilWallClockMs:
                    entry.quarantineUntilWallClockMs,
              ),
            ),
          ),
        );
      }
    });
  }

  /// Profil dihapus: cabut opt-in/pilihan/consent
  /// kunci itu dari semua entri supaya id profil
  /// yang dipakai ulang tidak mewarisi
  /// persetujuan. Record terpasang tetap ada
  /// untuk profil lain. Entri rusak dibiarkan
  /// apa adanya (tetap dilewati saat dibaca).
  Future<void> forgetProfile(String profileKey) {
    if (!_isValidProfileKey(profileKey)) {
      return Future.value();
    }
    return _serial(() async {
      for (final key
          in _box.keys.whereType<String>().toList()) {
      final raw = _box.get(key);
      if (raw == null) continue;
      final entry = _decodeEntry(key, raw);
      if (entry == null) continue;
      final enabled = {...entry.enabledProfileKeys}
        ..remove(profileKey);
      final selected = {
        ...entry.communitySelectedProfileKeys,
      }..remove(profileKey);
      final consent = {
        ...entry.consentBindingsByProfile,
      }..remove(profileKey);
      if (enabled.length ==
              entry.enabledProfileKeys.length &&
          selected.length ==
              entry
                  .communitySelectedProfileKeys.length &&
          consent.length ==
              entry.consentBindingsByProfile.length) {
        continue;
      }
      await _box.put(
        key,
        jsonEncode(
          _encodeEntry(
            HutatsuManagedInstalledEntry(
              manifestBytes: entry.manifestBytes,
              entryBytes: entry.entryBytes,
              entrySha256Pin: entry.entrySha256Pin,
              provenance: entry.provenance,
              enabledProfileKeys: enabled,
              communitySelectedProfileKeys: selected,
              consentBindingsByProfile: consent,
              quarantineUntilWallClockMs:
                  entry.quarantineUntilWallClockMs,
            ),
          ),
        ),
      );
      }
    });
  }

  /// Cabut consent satu plugin untuk satu kunci
  /// profil: consent binding + opt-in kunci itu
  /// dihapus (kemampuan sensitif langsung
  /// nonaktif untuk profil itu), pilihan
  /// eksplisit komunitas dan persetujuan profil
  /// lain utuh. Entri tidak ada/rusak atau tidak
  /// ada yang berubah = false.
  Future<bool> revokeProfileConsent(
    String pluginId,
    String profileKey,
  ) {
    if (!_pluginIdPattern.hasMatch(pluginId) ||
        !_isValidProfileKey(profileKey)) {
      return Future.value(false);
    }
    return _serial(() async {
      final raw = _box.get(pluginId);
      if (raw == null) return false;
      final entry = _decodeEntry(pluginId, raw);
      if (entry == null) return false;
      final enabled = {...entry.enabledProfileKeys}
        ..remove(profileKey);
      final consent = {
        ...entry.consentBindingsByProfile,
      }..remove(profileKey);
      if (enabled.length ==
              entry.enabledProfileKeys.length &&
          consent.length ==
              entry.consentBindingsByProfile.length) {
        return false;
      }
      await _box.put(
        pluginId,
        jsonEncode(
          _encodeEntry(
            HutatsuManagedInstalledEntry(
              manifestBytes: entry.manifestBytes,
              entryBytes: entry.entryBytes,
              entrySha256Pin: entry.entrySha256Pin,
              provenance: entry.provenance,
              enabledProfileKeys: enabled,
              communitySelectedProfileKeys:
                  entry.communitySelectedProfileKeys,
              consentBindingsByProfile: consent,
              quarantineUntilWallClockMs:
                  entry.quarantineUntilWallClockMs,
            ),
          ),
        ),
      );
      return true;
    });
  }

  void _validateEntry(
    String pluginId,
    HutatsuManagedInstalledEntry entry,
  ) {
    ArgumentError bad(String what) =>
        ArgumentError.value(pluginId, 'pluginId', what);
    if (!_pluginIdPattern.hasMatch(pluginId)) {
      throw bad('id plugin tidak sah');
    }
    if (!_isValidBytes(
      entry.manifestBytes,
      hutatsuPluginManifestMaxBytes,
    )) {
      throw bad('byte manifest di luar cap');
    }
    if (!_isValidBytes(
      entry.entryBytes,
      hutatsuDeclarativeLoaderMaxEntryBytes,
    )) {
      throw bad('byte entry di luar cap');
    }
    if (!_pinPattern.hasMatch(entry.entrySha256Pin)) {
      throw bad('pin entrySha256 tidak sah');
    }
    final quarantine =
        entry.quarantineUntilWallClockMs;
    if (quarantine != null && quarantine < 0) {
      throw bad('karantina negatif');
    }
    for (final keys in [
      entry.enabledProfileKeys,
      entry.communitySelectedProfileKeys,
      entry.consentBindingsByProfile.keys.toSet(),
    ]) {
      if (keys.length >
          hutatsuManagedRecordMaxProfileKeys) {
        throw bad('terlalu banyak kunci profil');
      }
      for (final key in keys) {
        if (!_isValidProfileKey(key)) {
          throw bad('kunci profil tidak sah');
        }
      }
    }
    for (final binding
        in entry.consentBindingsByProfile.values) {
      if (binding.pluginId != pluginId) {
        throw bad(
          'consent binding ber-id plugin lain',
        );
      }
    }
  }

  Map<String, Object?> _encodeEntry(
    HutatsuManagedInstalledEntry entry,
  ) {
    return {
      'schemaVersion': schemaVersion,
      'manifestBase64': base64Encode(
        entry.manifestBytes,
      ),
      'entryBase64': base64Encode(entry.entryBytes),
      // Nama field tanpa token "pin": scan
      // kredensial fondasi menolaknya.
      'entrySha256': entry.entrySha256Pin,
      'provenance': entry.provenance.name,
      'enabledProfileKeys': [
        ...entry.enabledProfileKeys,
      ]..sort(),
      'communitySelectedProfileKeys': [
        ...entry.communitySelectedProfileKeys,
      ]..sort(),
      'consentBindingsByProfile': {
        for (final e
            in entry.consentBindingsByProfile.entries)
          e.key: _encodeBinding(e.value),
      },
      'quarantineUntilWallClockMs':
          entry.quarantineUntilWallClockMs,
    };
  }

  Map<String, Object?> _encodeBinding(
    HutatsuPluginConsentBinding binding,
  ) {
    return {
      'pluginId': binding.pluginId,
      'name': binding.name,
      'author': binding.author,
      'version': binding.version,
      'minAppVersion': binding.minAppVersion,
      'sha256': binding.sha256,
      'entrySha256': binding.entrySha256,
      'kind': binding.kind.name,
      'capabilities': [
        for (final c in binding.capabilities)
          c.wireName,
      ],
      'entryUrl': binding.entryUrl,
      'artifactUrl': binding.artifactUrl,
      'homepageUrl': binding.homepageUrl,
      'nsfw': binding.nsfw,
    };
  }

  HutatsuManagedInstalledEntry? _decodeEntry(
    String pluginId,
    String raw,
  ) {
    if (!_pluginIdPattern.hasMatch(pluginId)) {
      return null;
    }
    // Cap kasar teks tersimpan: base64 manifest
    // 64 KiB + entry 256 KiB + metadata.
    if (raw.length > 512 * 1024) return null;
    if (hutatsuPluginScanJsonKeys(raw) !=
        HutatsuPluginJsonKeyScan.ok) {
      return null;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (hutatsuPluginHasCredentialField(decoded)) {
      return null;
    }
    const fields = {
      'schemaVersion',
      'manifestBase64',
      'entryBase64',
      'entrySha256',
      'provenance',
      'enabledProfileKeys',
      'communitySelectedProfileKeys',
      'consentBindingsByProfile',
      'quarantineUntilWallClockMs',
    };
    if (decoded.length != fields.length ||
        !decoded.keys.every(fields.contains)) {
      return null;
    }
    if (decoded['schemaVersion'] is! int ||
        decoded['schemaVersion'] != schemaVersion) {
      return null;
    }
    final manifestBytes = _decodeBase64(
      decoded['manifestBase64'],
      hutatsuPluginManifestMaxBytes,
    );
    final entryBytes = _decodeBase64(
      decoded['entryBase64'],
      hutatsuDeclarativeLoaderMaxEntryBytes,
    );
    if (manifestBytes == null || entryBytes == null) {
      return null;
    }
    final pin = decoded['entrySha256'];
    if (pin is! String || !_pinPattern.hasMatch(pin)) {
      return null;
    }
    final provenance = switch (decoded['provenance']) {
      'official' => HutatsuExtensionProvenance.official,
      'communityUnverified' =>
        HutatsuExtensionProvenance.communityUnverified,
      _ => null,
    };
    if (provenance == null) return null;
    final enabled = _decodeProfileKeys(
      decoded['enabledProfileKeys'],
    );
    final selected = _decodeProfileKeys(
      decoded['communitySelectedProfileKeys'],
    );
    if (enabled == null || selected == null) {
      return null;
    }
    final consentRaw =
        decoded['consentBindingsByProfile'];
    if (consentRaw is! Map<String, dynamic> ||
        consentRaw.length >
            hutatsuManagedRecordMaxProfileKeys) {
      return null;
    }
    final consent =
        <String, HutatsuPluginConsentBinding>{};
    for (final e in consentRaw.entries) {
      if (!_isValidProfileKey(e.key)) return null;
      final binding = _decodeBinding(e.value);
      if (binding == null ||
          binding.pluginId != pluginId) {
        return null;
      }
      consent[e.key] = binding;
    }
    final quarantine =
        decoded['quarantineUntilWallClockMs'];
    if (quarantine != null &&
        (quarantine is! int || quarantine < 0)) {
      return null;
    }
    return HutatsuManagedInstalledEntry(
      manifestBytes: manifestBytes,
      entryBytes: entryBytes,
      entrySha256Pin: pin,
      provenance: provenance,
      enabledProfileKeys: enabled,
      communitySelectedProfileKeys: selected,
      consentBindingsByProfile: consent,
      quarantineUntilWallClockMs: quarantine as int?,
    );
  }

  List<int>? _decodeBase64(Object? value, int max) {
    if (value is! String || value.isEmpty) return null;
    List<int> bytes;
    try {
      bytes = base64Decode(value);
    } catch (_) {
      return null;
    }
    // Kanonik persis: whitespace/padding longgar
    // yang diterima decoder tetap ditolak.
    if (base64Encode(bytes) != value) return null;
    if (!_isValidBytes(bytes, max)) return null;
    return bytes;
  }

  Set<String>? _decodeProfileKeys(Object? value) {
    if (value is! List ||
        value.length >
            hutatsuManagedRecordMaxProfileKeys) {
      return null;
    }
    final keys = <String>{};
    for (final item in value) {
      if (item is! String ||
          !_isValidProfileKey(item) ||
          !keys.add(item)) {
        return null;
      }
    }
    return keys;
  }

  HutatsuPluginConsentBinding? _decodeBinding(
    Object? value,
  ) {
    if (value is! Map<String, dynamic>) return null;
    const fields = {
      'pluginId',
      'name',
      'author',
      'version',
      'minAppVersion',
      'sha256',
      'entrySha256',
      'kind',
      'capabilities',
      'entryUrl',
      'artifactUrl',
      'homepageUrl',
      'nsfw',
    };
    if (value.length != fields.length ||
        !value.keys.every(fields.contains)) {
      return null;
    }
    String? text(String field, int max) {
      final v = value[field];
      return (v is String &&
              v.isNotEmpty &&
              v.length <= max)
          ? v
          : null;
    }

    String? optionalText(String field, int max) {
      final v = value[field];
      if (v == null) return null;
      return (v is String &&
              v.isNotEmpty &&
              v.length <= max)
          ? v
          : '';
    }

    final pluginId = text('pluginId', 64);
    final name = text('name', 512);
    final author = optionalText('author', 512);
    final version = text('version', 128);
    final minAppVersion = text('minAppVersion', 128);
    final sha256 = text('sha256', 64);
    final entrySha256 = text('entrySha256', 64);
    final entryUrl = text('entryUrl', 2048);
    final artifactUrl = text('artifactUrl', 2048);
    final homepageUrl = optionalText(
      'homepageUrl',
      2048,
    );
    final nsfw = value['nsfw'];
    if (pluginId == null ||
        !_pluginIdPattern.hasMatch(pluginId) ||
        name == null ||
        author == '' ||
        version == null ||
        minAppVersion == null ||
        sha256 == null ||
        !_pinPattern.hasMatch(sha256) ||
        entrySha256 == null ||
        !_pinPattern.hasMatch(entrySha256) ||
        entryUrl == null ||
        artifactUrl == null ||
        homepageUrl == '' ||
        nsfw is! bool) {
      return null;
    }
    HutatsuPluginKind? kind;
    for (final candidate in HutatsuPluginKind.values) {
      if (candidate.name == value['kind']) {
        kind = candidate;
      }
    }
    if (kind == null) return null;
    final capsRaw = value['capabilities'];
    if (capsRaw is! List ||
        capsRaw.length > hutatsuPluginMaxCapabilities) {
      return null;
    }
    final capabilities = <HutatsuPluginCapability>[];
    for (final item in capsRaw) {
      HutatsuPluginCapability? capability;
      for (final candidate
          in HutatsuPluginCapability.values) {
        if (candidate.wireName == item) {
          capability = candidate;
        }
      }
      if (capability == null ||
          capabilities.contains(capability)) {
        return null;
      }
      capabilities.add(capability);
    }
    return HutatsuPluginConsentBinding(
      pluginId: pluginId,
      name: name,
      author: author,
      version: version,
      minAppVersion: minAppVersion,
      sha256: sha256,
      entrySha256: entrySha256,
      kind: kind,
      capabilities: capabilities,
      entryUrl: entryUrl,
      artifactUrl: artifactUrl,
      homepageUrl: homepageUrl,
      nsfw: nsfw,
    );
  }
}
