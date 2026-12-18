/// Index bawaan aplikasi (asset) untuk Ekstensi
/// Terkelola: pilihan terakhir rantai ketahanan offline
/// sesudah origin publik dan cache terakhir bagus.
///
/// Asset dikirim di dalam paket aplikasi bertanda tangan,
/// jadi kepercayaannya berasal dari tanda tangan paket,
/// bukan jaringan. Byte asset tetap melewati parser index
/// ketat yang sama di fetcher (field kredensial,
/// blacklist, manifest, masa depan, kosong ditolak);
/// hanya umur maksimumnya lebih panjang
/// (`hutatsuPluginIndexBundledMaxAge`) karena asset hanya
/// segar saat aplikasi diperbarui.
///
/// Asset yang dikirim saat ini masih benih kosong
/// (`plugins: []`) sampai snapshot index resmi distempel
/// ke asset saat rilis. Benih kosong ditolak parser
/// secara jujur — tidak ada katalog karangan, tidak ada
/// entri contoh yang bisa terpasang. Snapshot rilis wajib
/// berasal dari index resmi yang sama dengan yang
/// diterbitkan ke origin publik, bukan daftar manual.
///
/// Gate Kids/incognito/identitas belum termuat tetap di
/// fetcher sebelum pembaca ini dipanggil sama sekali.
library;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'hutatsu_plugin_index.dart';
import 'hutatsu_plugin_index_fetch.dart'
    show HutatsuPluginIndexBundledRead;

/// Path asset index bawaan, dideklarasikan di pubspec.
const String hutatsuPluginIndexBundledAssetPath =
    'assets/hutatsu_plugin_index.json';

/// Pembaca asset index bawaan: satu muatan per instance,
/// hasil sukses di-cache di memori (asset tidak berubah
/// selama umur instalasi), kegagalan tidak di-cache agar
/// pemanggilan berikutnya bisa mencoba lagi, dan muatan
/// konkuren berbagi satu future.
class HutatsuPluginIndexBundledAsset {
  HutatsuPluginIndexBundledAsset({
    AssetBundle? bundle,
    this.assetPath = hutatsuPluginIndexBundledAssetPath,
  }) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final String assetPath;

  List<int>? _cached;
  Future<List<int>?>? _inFlight;

  /// Byte asset persis, atau lempar bila asset hilang /
  /// melebihi cap parser. Fetcher menangkap lemparan ini
  /// sebagai "tidak ada index bawaan" dan melanjutkan
  /// rantai dengan status jujur.
  Future<List<int>?> read() {
    final cached = _cached;
    if (cached != null) return Future.value(cached);
    final running = _inFlight;
    if (running != null) return running;
    final future = _load().then((bytes) {
      _cached = bytes;
      return bytes;
    });
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<List<int>> _load() async {
    final data = await _bundle.load(assetPath);
    // Cap parser ditegakkan sebelum menyalin byte: asset
    // raksasa (rusak / salah stempel) tidak masuk memori
    // dua kali dan tidak pernah dipercaya.
    if (data.lengthInBytes > hutatsuPluginIndexMaxBytes) {
      throw StateError(
        'bundled plugin index asset exceeds '
        '$hutatsuPluginIndexMaxBytes bytes',
      );
    }
    return List<int>.unmodifiable(
      data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      ),
    );
  }
}

/// Pembaca bawaan siap suntik ke fetcher/hub produksi.
HutatsuPluginIndexBundledRead hutatsuPluginIndexBundledRead({
  AssetBundle? bundle,
}) {
  return HutatsuPluginIndexBundledAsset(bundle: bundle).read;
}
