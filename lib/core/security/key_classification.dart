/// Klasifikasi kunci menyeluruh (audit A2).
///
/// Setiap kunci/token yang dikenal aplikasi WAJIB terdaftar di sini
/// dengan kelasnya. Aturan keras:
/// - [KeyClass.serverOnly] dan [KeyClass.signingPrivate] tidak pernah
///   boleh masuk aplikasi/repo; gate test memindai `lib/` untuk pola
///   secret server dan gagal bila ditemukan.
/// - [KeyClass.publicClient] boleh tertanam: nilainya publik dan
///   keamanan bertumpu pada RLS/gate server, bukan kerahasiaan kunci.
/// - [KeyClass.deviceLocalCredential] hanya hidup di perangkat
///   (secure storage), tidak pernah dikirim ke server kita, dan
///   dibersihkan saat logout/disconnect pemiliknya.
/// - [KeyClass.embeddedLegacyExtractable] adalah utang lama: secret
///   yang terlanjur tertanam dan bisa diekstrak dari paket aplikasi.
///   Wajib punya catatan migrasi; entri baru kelas ini dilarang
///   (gate test mempin daftar persisnya).
enum KeyClass {
  publicClient,
  deviceLocalCredential,
  embeddedLegacyExtractable,
  serverOnly,
  signingPrivate,
}

class KeyEntry {
  const KeyEntry({
    required this.name,
    required this.keyClass,
    required this.allowedInApp,
    required this.storage,
    required this.rotation,
    this.migrationNote,
  });

  /// Nama logis, bukan nilai kunci.
  final String name;
  final KeyClass keyClass;
  final bool allowedInApp;

  /// Di mana kunci hidup (tanpa nilai).
  final String storage;

  /// Cara rotasi/pencabutan.
  final String rotation;

  /// Wajib untuk embeddedLegacyExtractable.
  final String? migrationNote;

  bool get mustNeverShip =>
      keyClass == KeyClass.serverOnly ||
      keyClass == KeyClass.signingPrivate;
}

const List<KeyEntry> kKeyRegistry = [
  KeyEntry(
    name: 'supabase-publishable-key',
    keyClass: KeyClass.publicClient,
    allowedInApp: true,
    storage: 'compile-time Environment',
    rotation: 'dashboard Supabase; RLS tetap penjaga data',
  ),
  KeyEntry(
    name: 'supabase-url',
    keyClass: KeyClass.publicClient,
    allowedInApp: true,
    storage: 'compile-time Environment',
    rotation: 'ganti proyek = ganti URL+key bersamaan',
  ),
  KeyEntry(
    name: 'supabase-service-role-key',
    keyClass: KeyClass.serverOnly,
    allowedInApp: false,
    storage: 'env Edge Function saja',
    rotation: 'dashboard Supabase; cabut segera bila bocor',
  ),
  KeyEntry(
    name: 'supabase-jwt-signing-secret',
    keyClass: KeyClass.serverOnly,
    allowedInApp: false,
    storage: 'Supabase Auth saja',
    rotation: 'dashboard Supabase',
  ),
  KeyEntry(
    name: 'supabase-auth-provider-secrets',
    keyClass: KeyClass.serverOnly,
    allowedInApp: false,
    storage: 'Supabase Auth Providers (dipasang owner)',
    rotation: 'dashboard provider + Supabase',
  ),
  KeyEntry(
    name: 'cloudflare-api-token',
    keyClass: KeyClass.serverOnly,
    allowedInApp: false,
    storage: 'mesin owner/CI saja',
    rotation: 'dashboard Cloudflare',
  ),
  KeyEntry(
    name: 'cloudflare-r2-credentials',
    keyClass: KeyClass.serverOnly,
    allowedInApp: false,
    storage: 'Worker env saja',
    rotation: 'dashboard Cloudflare',
  ),
  KeyEntry(
    name: 'extension-index-signing-private-key',
    keyClass: KeyClass.signingPrivate,
    allowedInApp: false,
    storage: 'mesin penandatangan index saja',
    rotation: 'kunci baru + index ditandatangani ulang',
  ),
  KeyEntry(
    name: 'extension-index-verify-public-key',
    keyClass: KeyClass.publicClient,
    allowedInApp: true,
    storage: 'compile-time',
    rotation: 'ikut rilis aplikasi',
  ),
  KeyEntry(
    name: 'android-release-keystore',
    keyClass: KeyClass.signingPrivate,
    allowedInApp: false,
    storage: 'mesin owner + backup owner',
    rotation: 'hilang = update tidak bisa kunci sama',
  ),
  KeyEntry(
    name: 'tracker-client-ids',
    keyClass: KeyClass.publicClient,
    allowedInApp: true,
    storage: 'compile-time Environment',
    rotation: 'dashboard tracker; PKCE tanpa secret',
  ),
  KeyEntry(
    name: 'simkl-client-secret-legacy',
    keyClass: KeyClass.embeddedLegacyExtractable,
    allowedInApp: true,
    storage: 'compile-time Environment (utang lama)',
    rotation: 'rotasi di provider sesudah migrasi',
    migrationNote:
        'Pindahkan pertukaran code ke server/Worker atau ganti '
        'alur PKCE, lalu rotasi secret lama; sampai itu terjadi '
        'secret ini dianggap publik-terekstrak, bukan rahasia.',
  ),
  KeyEntry(
    name: 'supabase-session-tokens',
    keyClass: KeyClass.deviceLocalCredential,
    allowedInApp: true,
    storage: 'secure storage perangkat',
    rotation: 'logout/revoke sesi; access token kedaluwarsa sendiri',
  ),
  KeyEntry(
    name: 'tracker-access-refresh-tokens',
    keyClass: KeyClass.deviceLocalCredential,
    allowedInApp: true,
    storage: 'secure storage perangkat',
    rotation: 'disconnect tracker / revoke di provider',
  ),
  KeyEntry(
    name: 'discord-token',
    keyClass: KeyClass.deviceLocalCredential,
    allowedInApp: true,
    storage: 'secure storage perangkat',
    rotation: 'logout Discord di aplikasi',
  ),
  KeyEntry(
    name: 'profile-pin-hash',
    keyClass: KeyClass.deviceLocalCredential,
    allowedInApp: true,
    storage: 'penyimpanan lokal profil',
    rotation: 'ganti PIN profil',
  ),
  KeyEntry(
    name: 'user-supplied-translation-api-keys',
    keyClass: KeyClass.deviceLocalCredential,
    allowedInApp: true,
    storage: 'secure storage perangkat',
    rotation: 'pengguna mengganti/menghapus sendiri',
  ),
  KeyEntry(
    name: 'firebase-client-config',
    keyClass: KeyClass.publicClient,
    allowedInApp: true,
    storage: 'google-services.json (tidak ikut commit)',
    rotation: 'Firebase Console; keamanan di rules/App Check',
  ),
];

/// Validasi registri: daftar masalah, kosong = sehat. Dipakai gate
/// test; juga aman dipanggil saat boot untuk log diagnostik.
List<String> validateKeyRegistry([List<KeyEntry> registry = kKeyRegistry]) {
  final problems = <String>[];
  final seen = <String>{};
  for (final entry in registry) {
    if (!seen.add(entry.name)) {
      problems.add('duplicate:${entry.name}');
    }
    if (entry.mustNeverShip && entry.allowedInApp) {
      problems.add('server-secret-allowed-in-app:${entry.name}');
    }
    if (entry.keyClass == KeyClass.embeddedLegacyExtractable &&
        (entry.migrationNote == null || entry.migrationNote!.isEmpty)) {
      problems.add('legacy-without-migration:${entry.name}');
    }
    if (entry.storage.isEmpty || entry.rotation.isEmpty) {
      problems.add('incomplete:${entry.name}');
    }
  }
  return problems;
}

/// Nama entri utang lama yang dipin gate test: bertambah = gagal.
List<String> legacyEmbeddedKeyNames([
  List<KeyEntry> registry = kKeyRegistry,
]) => [
  for (final e in registry)
    if (e.keyClass == KeyClass.embeddedLegacyExtractable) e.name,
];
