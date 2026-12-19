/// Threat model formal Ekstensi Terkelola + plugin 16 + Supabase
/// (audit A2). Dokumen manusia: SECURITY-THREAT-MODEL.md.
/// Struktur di kode ini dipin gate test: setiap ancaman wajib punya
/// mitigasi, risiko sisa, dan invariant; invariant inti tidak boleh
/// hilang diam-diam.
class Threat {
  const Threat({
    required this.id,
    required this.boundary,
    required this.threat,
    required this.mitigation,
    required this.residualRisk,
    required this.invariantIds,
  });

  final String id;

  /// Batas kepercayaan: device/supabase/cloudflare-index/
  /// extension-package/plugin/tracker/network.
  final String boundary;
  final String threat;
  final String mitigation;
  final String residualRisk;
  final List<String> invariantIds;
}

class SecurityInvariant {
  const SecurityInvariant(this.id, this.statement);
  final String id;
  final String statement;
}

const List<SecurityInvariant> kSecurityInvariants = [
  SecurityInvariant(
    'I1',
    'Komunitas tidak pernah pasang otomatis; pengguna memilih sendiri '
        'dan label belum terverifikasi tampil.',
  ),
  SecurityInvariant(
    'I2',
    'Paket resmi terkelola hanya dimuat sesudah hash dan tanda '
        'tangan cocok; gagal = tidak dimuat, rollback ke cache baik.',
  ),
  SecurityInvariant(
    'I3',
    'Gate Kids, incognito, dan identitas belum termuat fail-closed '
        'untuk ekstensi, plugin, sync, dan aksi akun.',
  ),
  SecurityInvariant(
    'I4',
    'Login Google dilarang total: tanpa provider, tombol, ikon, '
        'teks, atau test yang mengaktifkannya.',
  ),
  SecurityInvariant(
    'I5',
    'Secret server (service-role, provider secret, token '
        'Cloudflare, kunci penandatangan) tidak pernah masuk '
        'aplikasi; gate test memindai lib/.',
  ),
  SecurityInvariant(
    'I6',
    'Plugin dan ekstensi tidak menerima kredensial pengguna; '
        'akses data lewat seam berkemampuan terbatas.',
  ),
  SecurityInvariant(
    'I7',
    'RLS Supabase deny-by-default; publishable key publik dan '
        'bukan penjaga data.',
  ),
  SecurityInvariant(
    'I8',
    'Logout membersihkan sesi dan cache akun; kegagalan sebagian '
        'dilaporkan apa adanya, tidak diklaim bersih.',
  ),
  SecurityInvariant(
    'I9',
    'Kode pihak ketiga tidak dijalankan di luar gerbang resmi '
        'terverifikasi; iOS tanpa dynamic loading dinyatakan jujur.',
  ),
  SecurityInvariant(
    'I10',
    'Akun terhapus tidak bangkit: tombstone menolak sync dan '
        'identitas cache tidak diadopsi.',
  ),
];

const List<Threat> kThreatModel = [
  Threat(
    id: 'T1',
    boundary: 'extension-package',
    threat: 'Paket ekstensi resmi dipalsukan/ditukar di perjalanan '
        'atau di penyimpanan paket.',
    mitigation: 'Hash + tanda tangan index diverifikasi sebelum '
        'muat; ketidakcocokan menolak paket dan memakai cache '
        'terakhir yang baik.',
    residualRisk: 'Kunci penandatangan bocor = paket palsu lolos '
        'sampai rotasi dan rilis aplikasi baru.',
    invariantIds: ['I2', 'I5'],
  ),
  Threat(
    id: 'T2',
    boundary: 'cloudflare-index',
    threat: 'Index publik diserang: enumerasi, spam, atau respons '
        'beracun yang menunjuk paket berbahaya.',
    mitigation: 'Index hanya metadata publik berkunci verifikasi; '
        'rate-limit/validasi Worker; aplikasi memverifikasi tanda '
        'tangan sebelum percaya isi index.',
    residualRisk: 'DoS index membuat update ekstensi tertunda; '
        'aplikasi tetap jalan dengan cache bawaan.',
    invariantIds: ['I2', 'I5'],
  ),
  Threat(
    id: 'T3',
    boundary: 'extension-package',
    threat: 'Ekstensi komunitas berbahaya dipasang tanpa sadar.',
    mitigation: 'Tidak ada pasang otomatis komunitas; pilihan '
        'manual pengguna dengan label belum terverifikasi dan gate '
        'Kids/incognito.',
    residualRisk: 'Pengguna yang sengaja memasang tetap menanggung '
        'risiko sumber itu; seam membatasi kredensial.',
    invariantIds: ['I1', 'I3', 'I6'],
  ),
  Threat(
    id: 'T4',
    boundary: 'plugin',
    threat: 'Plugin menyalahgunakan kemampuan (player/reader/'
        'metadata/sync) untuk membaca data di luar wilayahnya.',
    mitigation: 'Manifest berkemampuan deklaratif, gate plugin, '
        'tanpa kredensial, Kids/incognito fail-closed.',
    residualRisk: 'Plugin resmi yang kompromi di dalam kemampuan '
        'yang diberikan; mitigasi review + pencabutan index.',
    invariantIds: ['I3', 'I6'],
  ),
  Threat(
    id: 'T5',
    boundary: 'supabase',
    threat: 'Publishable key diekstrak lalu dipakai membaca data '
        'pengguna lain.',
    mitigation: 'RLS deny-by-default per baris pemilik; key publik '
        'memang dirancang terekspos.',
    residualRisk: 'Policy RLS yang salah tulis membuka baris; '
        'ditahan review migrasi dan test policy.',
    invariantIds: ['I4', 'I5', 'I7'],
  ),
  Threat(
    id: 'T6',
    boundary: 'supabase',
    threat: 'Secret server bocor lewat aplikasi/repo/log.',
    mitigation: 'Klasifikasi kunci + gate pemindaian lib/; secret '
        'hanya env server; ekspor data menyaring kunci secret.',
    residualRisk: 'Secret lama tertanam yang sudah diketahui '
        'dipin sebagai utang migrasi, dianggap terekstrak.',
    invariantIds: ['I5'],
  ),
  Threat(
    id: 'T7',
    boundary: 'device',
    threat: 'Perangkat bersama/dipinjam: sesi dan cache akun '
        'sebelumnya terbaca sesudah logout.',
    mitigation: 'Wipe logout semua langkah jalan walau sebagian '
        'gagal, laporan jujur, token di secure storage.',
    residualRisk: 'Access token yang sudah terbit valid sampai '
        'kedaluwarsa; revoke global tersedia untuk kasus hilang.',
    invariantIds: ['I8'],
  ),
  Threat(
    id: 'T8',
    boundary: 'device',
    threat: 'Profil Kids/incognito menembus gate lewat identitas '
        'belum termuat atau flip profil di tengah aksi.',
    mitigation: 'Gate dibaca ulang sesudah re-auth dan sesudah '
        'koleksi; keadaan tak diketahui = blokir.',
    residualRisk: 'Jalur UI baru yang lupa gate; ditahan pola gate '
        'bersama dan test permukaan.',
    invariantIds: ['I3'],
  ),
  Threat(
    id: 'T9',
    boundary: 'tracker',
    threat: 'Token tracker bocor lewat backup/ekspor/log.',
    mitigation: 'Token device-local di secure storage, dikecualikan '
        'dari ekspor, sanitasi rekursif kunci secret.',
    residualRisk: 'URL addon bertoken di segmen path belum '
        'ter-scrub penuh; konfigurasi sources dikecualikan ekspor.',
    invariantIds: ['I6', 'I8'],
  ),
  Threat(
    id: 'T10',
    boundary: 'network',
    threat: 'MITM atau redirect jahat pada unduhan paket/index.',
    mitigation: 'HTTPS + verifikasi hash/tanda tangan sesudah '
        'unduh; isi jaringan tidak dipercaya sebelum verifikasi.',
    residualRisk: 'Ketersediaan: jaringan jahat bisa memblokir, '
        'tidak bisa memalsukan paket bertanda tangan.',
    invariantIds: ['I2'],
  ),
  Threat(
    id: 'T11',
    boundary: 'supabase',
    threat: 'Akun terhapus dibangkitkan sync perangkat kedua.',
    mitigation: 'Tombstone server menolak sync akun terhapus; '
        'identitas tombstone tidak diadopsi di perangkat.',
    residualRisk: 'Sampai migrasi/Edge Function terdeploy, hapus '
        'akun jujur melaporkan belum tersedia di server.',
    invariantIds: ['I10'],
  ),
  Threat(
    id: 'T12',
    boundary: 'plugin',
    threat: 'Sideload paket plugin/ekstensi melewati gerbang hash.',
    mitigation: 'Sideload tetap lewat gate hash dan label sumber; '
        'tanpa kredensial; iOS tanpa dynamic loading.',
    residualRisk: 'Pengguna mahir bisa memodifikasi aplikasinya '
        'sendiri; di luar model ancaman perangkat milik sendiri.',
    invariantIds: ['I1', 'I6', 'I9'],
  ),
];

/// Validasi kelengkapan model: masalah kosong = sehat.
List<String> validateThreatModel([
  List<Threat> threats = kThreatModel,
  List<SecurityInvariant> invariants = kSecurityInvariants,
]) {
  final problems = <String>[];
  final invariantIds = {for (final i in invariants) i.id};
  if (invariantIds.length != invariants.length) {
    problems.add('duplicate-invariant');
  }
  final threatIds = <String>{};
  final covered = <String>{};
  for (final t in threats) {
    if (!threatIds.add(t.id)) problems.add('duplicate-threat:${t.id}');
    if (t.mitigation.isEmpty) problems.add('no-mitigation:${t.id}');
    if (t.residualRisk.isEmpty) problems.add('no-residual:${t.id}');
    if (t.invariantIds.isEmpty) problems.add('no-invariant:${t.id}');
    for (final id in t.invariantIds) {
      covered.add(id);
      if (!invariantIds.contains(id)) {
        problems.add('unknown-invariant:$id');
      }
    }
  }
  for (final id in invariantIds) {
    if (!covered.contains(id)) problems.add('uncovered-invariant:$id');
  }
  return problems;
}
