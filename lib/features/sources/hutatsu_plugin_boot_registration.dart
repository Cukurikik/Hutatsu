import '../../core/hutatsu_plugin/community/hutatsu_plugin_community_bytes_fetcher.dart';
import '../../core/hutatsu_plugin/community/hutatsu_plugin_community_hub_seam.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import 'hutatsu_plugin_index_hub.dart';

/// Registrasi fetcher byte komunitas produksi saat boot.
///
/// Dipanggil sinkron sekali dari jalur boot sesudah
/// profil termuat, dengan hub bersama aplikasi.
/// Non-blocking dan nol jaringan/disk: konstruksi hub
/// bersama malas (direktori cache hanya disentuh saat
/// fetch index pertama) dan registrasi hanya memasang
/// fetcher ke wiring komunitas — byte paket hanya
/// diambil sesudah ketukan eksplisit user + pengakuan
/// label belum terverifikasi + rencana seam siap, di
/// belakang gate fail-closed
/// Kids/incognito/identitas belum termuat/purge.
/// Komunitas tidak pernah terpasang otomatis dari boot
/// dan kode unduhan tidak dijalankan. Splash
/// Retry/Lanjutkan tidak berubah dan tidak ada timeout
/// auto-Continue baru: fungsi ini tidak menunggu apa
/// pun dan tidak pernah melempar.
///
/// Idempoten pertama-menang: boot ulang atau fetcher
/// yang sudah didaftarkan wilayah lain membuat panggilan
/// berikutnya mengembalikan false tanpa menukar fetcher.
/// Gagal registrasi mengembalikan false dan pemasangan
/// tetap jujur belum terhubung, bukan katalog/
/// pemasangan karangan. Katalog komunitas tetap belum
/// terhubung sampai sumber per ekosistem didaftarkan
/// wilayah loader record-nya; registrasi ini hanya
/// menyambungkan fetcher byte-nya. [transport] suntikan
/// test; produksi memakai klien HTTP umur aplikasi
/// milik hub.
bool registerHutatsuPluginProductionFetcherAtBoot(
  HutatsuPluginIndexHub hub, {
  HutatsuCommunityBytesTransport? transport,
}) {
  try {
    return hub.registerProductionCommunityBytesFetcher(
      transport: transport,
    );
  } catch (_) {
    return false;
  }
}

/// Registrasi sumber katalog komunitas produksi saat
/// boot: satu sumber per ekosistem (Aniyomi/Mihon,
/// CloudStream, LNReader/Shosetsu, Hayase, Shiru, lain)
/// ke hub bersama, pertama-menang per ekosistem.
/// Sinkron, non-blocking, nol jaringan/disk: katalog
/// hanya diambil saat layar hub memuatnya, di belakang
/// gate fail-closed Kids/incognito/identitas belum
/// termuat/purge; memuat tidak pernah memasang, entri
/// selalu berlabel belum terverifikasi, pasang hanya
/// ketukan eksplisit + dialog pengakuan. Ekosistem yang
/// endpoint produksinya belum terkonfigurasi tidak
/// didaftarkan (jujur belum terhubung). Tidak pernah
/// melempar: gagal = daftar kosong dan katalog tetap
/// jujur belum terhubung. [transport]/[endpoints]
/// suntikan test; produksi origin publik aplikasi.
List<HutatsuCommunityEcosystem>
registerHutatsuPluginProductionCatalogAtBoot(
  HutatsuPluginIndexHub hub, {
  HutatsuPluginIndexTransport? transport,
  Map<HutatsuCommunityEcosystem, Uri>? endpoints,
}) {
  try {
    return hub.registerProductionCommunityCatalogSources(
      transport: transport,
      endpoints: endpoints,
    );
  } catch (_) {
    return const [];
  }
}
