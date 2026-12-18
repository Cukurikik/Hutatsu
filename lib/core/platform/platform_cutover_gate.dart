/// Gerbang persiapan cutover platform — fail-closed, tanpa secret.
///
/// Modul ini TIDAK memegang nilai secret apa pun. Pemanggil hanya
/// menyerahkan fakta kehadiran/keputusan (bool) yang diverifikasi
/// manusia/CI dari dashboard masing-masing vendor; gerbang ini
/// memutuskan apakah urutan cutover boleh dimulai dan menyebut
/// pemblokirnya dengan nama gerbang saja. Nilai secret, token, dan
/// password tidak pernah masuk, dicetak, atau dibandingkan di sini.
///
/// Aturan yang dikunci:
/// - Login tetap Supabase; Firebase bukan auth. Bila Firebase Auth
///   terdeteksi terpasang, cutover ditolak keras.
/// - Override Supabase (URL + anon key) wajib berpasangan.
/// - Rilis stabil wajib signing owner terbukti; debug-signed tidak
///   pernah lolos sebagai rilis.
/// - Index ekstensi bertanda tangan schema v2 basi sesudah 30 hari;
///   republish wajib sebelum tenggat itu (lihat [indexRepublishDue]).
/// - Ekstensi Terkelola R2 belum live selama placeholder KV /
///   konfirmasi billing alert belum beres — tidak boleh diklaim live.
/// - Reset/konfirmasi email produksi wajib domain + SMTP owner dan
///   flip `mailer_autoconfirm=false` adalah langkah TERAKHIR;
///   gerbang menolak urutan yang membaliknya.
library;

/// Fakta cutover yang diverifikasi di luar aplikasi.
///
/// Semua field adalah kehadiran/keputusan, bukan nilai secret.
/// Default semuanya `false`: snapshot kosong = semua gerbang owner
/// masih tertutup, dan itu keadaan yang jujur hari ini.
class PlatformCutoverSnapshot {
  const PlatformCutoverSnapshot({
    this.supabaseAuthIsLoginAuthority = true,
    this.firebaseAuthInstalled = false,
    this.supabaseOverrideUrlPresent = false,
    this.supabaseOverrideKeyPresent = false,
    this.ownerKeystorePresent = false,
    this.releaseSigningSecretsPresent = false,
    this.releaseChannelDecided = false,
    this.customDomainReady = false,
    this.smtpReady = false,
    this.mailerAutoconfirmStillOn = true,
    this.vercelEnvPresent = false,
    this.cloudflareEnvPresent = false,
    this.extKvNamespaceReady = false,
    this.extBillingAlertConfirmed = false,
    this.extIndexSigningKeyInCi = false,
    this.extOfficialManifestPresent = false,
    this.iosPlistAndApnsReady = false,
    this.appleTeamReady = false,
    this.indexGeneratedAt,
  });

  /// Login satu sumber di Supabase owner.
  final bool supabaseAuthIsLoginAuthority;

  /// Harus tetap false: Firebase hanya Analytics/Crashlytics/
  /// Messaging/Remote Config/App Check/Performance, bukan auth.
  final bool firebaseAuthInstalled;

  /// Override staging `--dart-define`; wajib berpasangan.
  final bool supabaseOverrideUrlPresent;
  final bool supabaseOverrideKeyPresent;

  /// Gerbang owner Paket 5 (kehadiran saja, bukan nilai).
  final bool ownerKeystorePresent;
  final bool releaseSigningSecretsPresent;
  final bool releaseChannelDecided;

  /// Gerbang owner Vercel V2/V7.
  final bool customDomainReady;
  final bool smtpReady;

  /// Selama true, flip autoconfirm belum dilakukan — benar sampai
  /// langkah terakhir cutover email.
  final bool mailerAutoconfirmStillOn;

  /// Env server terpasang di dashboard vendor (nama saja di runbook).
  final bool vercelEnvPresent;
  final bool cloudflareEnvPresent;

  /// Gerbang Ekstensi Terkelola R2.
  final bool extKvNamespaceReady;
  final bool extBillingAlertConfirmed;
  final bool extIndexSigningKeyInCi;
  final bool extOfficialManifestPresent;

  /// Gerbang owner Apple.
  final bool iosPlistAndApnsReady;
  final bool appleTeamReady;

  /// `generatedAt` index v2 terakhir yang terbit, bila sudah ada.
  final DateTime? indexGeneratedAt;
}

enum PlatformCutoverBlocker {
  firebaseAuthInstalled,
  supabaseNotLoginAuthority,
  supabaseOverrideUnpaired,
  ownerKeystoreMissing,
  releaseSigningSecretsMissing,
  releaseChannelUndecided,
  customDomainMissing,
  smtpMissing,
  vercelEnvMissing,
  cloudflareEnvMissing,
  extKvPlaceholder,
  extBillingAlertUnconfirmed,
  extIndexSigningKeyMissing,
  extOfficialManifestMissing,
  iosPlistApnsMissing,
  appleTeamMissing,
  indexStale,
  indexRepublishDueSoon,
}

class PlatformCutoverVerdict {
  const PlatformCutoverVerdict(this.blockers);

  final List<PlatformCutoverBlocker> blockers;

  /// Cutover hanya boleh dimulai bila nol pemblokir. Tidak ada
  /// jalur "sebagian live" yang disamarkan sebagai selesai.
  bool get mayStartCutover => blockers.isEmpty;
}

/// Index v2 ditolak aplikasi bila `generatedAt` lebih tua dari ini
/// (cermin `hutatsuExtSignedIndexMaxAge`).
const Duration platformCutoverIndexMaxAge = Duration(days: 30);

/// Republish dianggap jatuh tempo bila tenggat basi tinggal sekian.
const Duration platformCutoverIndexRepublishLead = Duration(days: 7);

/// Tenggat basi index; null bila belum pernah terbit.
DateTime? indexStaleDeadline(DateTime? generatedAt) =>
    generatedAt?.toUtc().add(platformCutoverIndexMaxAge);

/// True bila republish wajib dijadwalkan sekarang: belum pernah
/// terbit, sudah basi, atau tenggatnya masuk jendela lead.
bool indexRepublishDue(DateTime? generatedAt, {required DateTime now}) {
  final deadline = indexStaleDeadline(generatedAt);
  if (deadline == null) return true;
  return !now.toUtc().isBefore(
    deadline.subtract(platformCutoverIndexRepublishLead),
  );
}

/// Evaluasi fail-closed. Urutan pemblokir tetap (deterministik)
/// mengikuti urutan cutover aman di runbook: auth dulu, signing,
/// domain/SMTP, env vendor, ekstensi, Apple, lalu kesegaran index.
PlatformCutoverVerdict evaluatePlatformCutover(
  PlatformCutoverSnapshot s, {
  required DateTime now,
}) {
  final blockers = <PlatformCutoverBlocker>[];
  if (s.firebaseAuthInstalled) {
    blockers.add(PlatformCutoverBlocker.firebaseAuthInstalled);
  }
  if (!s.supabaseAuthIsLoginAuthority) {
    blockers.add(PlatformCutoverBlocker.supabaseNotLoginAuthority);
  }
  if (s.supabaseOverrideUrlPresent != s.supabaseOverrideKeyPresent) {
    blockers.add(PlatformCutoverBlocker.supabaseOverrideUnpaired);
  }
  if (!s.ownerKeystorePresent) {
    blockers.add(PlatformCutoverBlocker.ownerKeystoreMissing);
  }
  if (!s.releaseSigningSecretsPresent) {
    blockers.add(PlatformCutoverBlocker.releaseSigningSecretsMissing);
  }
  if (!s.releaseChannelDecided) {
    blockers.add(PlatformCutoverBlocker.releaseChannelUndecided);
  }
  if (!s.customDomainReady) {
    blockers.add(PlatformCutoverBlocker.customDomainMissing);
  }
  if (!s.smtpReady) {
    blockers.add(PlatformCutoverBlocker.smtpMissing);
  }
  if (!s.vercelEnvPresent) {
    blockers.add(PlatformCutoverBlocker.vercelEnvMissing);
  }
  if (!s.cloudflareEnvPresent) {
    blockers.add(PlatformCutoverBlocker.cloudflareEnvMissing);
  }
  if (!s.extKvNamespaceReady) {
    blockers.add(PlatformCutoverBlocker.extKvPlaceholder);
  }
  if (!s.extBillingAlertConfirmed) {
    blockers.add(PlatformCutoverBlocker.extBillingAlertUnconfirmed);
  }
  if (!s.extIndexSigningKeyInCi) {
    blockers.add(PlatformCutoverBlocker.extIndexSigningKeyMissing);
  }
  if (!s.extOfficialManifestPresent) {
    blockers.add(PlatformCutoverBlocker.extOfficialManifestMissing);
  }
  if (!s.iosPlistAndApnsReady) {
    blockers.add(PlatformCutoverBlocker.iosPlistApnsMissing);
  }
  if (!s.appleTeamReady) {
    blockers.add(PlatformCutoverBlocker.appleTeamMissing);
  }
  final deadline = indexStaleDeadline(s.indexGeneratedAt);
  if (deadline != null && !now.toUtc().isBefore(deadline)) {
    blockers.add(PlatformCutoverBlocker.indexStale);
  } else if (indexRepublishDue(s.indexGeneratedAt, now: now)) {
    blockers.add(PlatformCutoverBlocker.indexRepublishDueSoon);
  }
  return PlatformCutoverVerdict(List.unmodifiable(blockers));
}

/// Flip `mailer_autoconfirm=false` hanya sah sebagai langkah
/// terakhir: domain + SMTP + env Vercel sudah siap dan flip belum
/// pernah dilakukan. Membaliknya mengunci pendaftar baru di email
/// yang tidak pernah tiba.
bool mayFlipMailerAutoconfirmOff(PlatformCutoverSnapshot s) =>
    s.customDomainReady &&
    s.smtpReady &&
    s.vercelEnvPresent &&
    s.mailerAutoconfirmStillOn &&
    !s.firebaseAuthInstalled &&
    s.supabaseAuthIsLoginAuthority;

/// Ekstensi Terkelola hanya boleh disebut live bila seluruh rantai
/// R2 beres; placeholder KV atau billing belum terkonfirmasi
/// berarti belum live, apa pun klaim di tempat lain.
bool extManagedMayBeCalledLive(
  PlatformCutoverSnapshot s, {
  required DateTime now,
}) =>
    s.extKvNamespaceReady &&
    s.extBillingAlertConfirmed &&
    s.extIndexSigningKeyInCi &&
    s.extOfficialManifestPresent &&
    s.cloudflareEnvPresent &&
    s.indexGeneratedAt != null &&
    !indexRepublishDue(s.indexGeneratedAt, now: now);
