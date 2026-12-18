/// Plugin reader TTS Hutatsu: profil suara deklaratif
/// immutable (locale, gender suara, laju, nada, cap
/// ujaran, strategi pemisahan kalimat) + perencana
/// ujaran host.
///
/// Lapisan fondasi Dart murni, pola sama notifikasi/
/// unduhan/sideload/update: install manager + seam UI
/// (box5) dan seam eksekusi deklaratif `entrySha256`
/// wajib di manifest (box7) belum merge ke branch ini,
/// jadi modul ini dibangun di atas gate fondasi dan
/// gate reader yang sudah ada dan mewajibkan pin
/// `entrySha256` eksplisit sebagai parameter terikat
/// persetujuan. Saat merge, pin wajib dicocokkan
/// dengan `entrySha256` manifest box7 dan hasil
/// prepare wajib melewati seam eksekusi fase
/// install+load sebelum aktivasi; modul ini tidak
/// menjalankan kode apa pun dan tidak mengklaimnya.
///
/// Beda dengan kontrak reader yang sudah ada
/// (`hutatsu_plugin_reader.dart`): kontrak itu
/// mengatur pemanggilan plugin yang menerima teks
/// yang disetujui dan mengembalikan segmen/audio.
/// Modul ini jalur deklaratifnya: plugin hanya
/// menyatakan profil suara berupa enum/angka/bool/
/// locale tertutup di entry terpin, host yang
/// memisah teks menjadi ujaran dan host yang
/// mensintesis dengan engine TTS lokalnya. Teks
/// chapter tidak pernah meninggalkan perangkat lewat
/// jalur ini.
///
/// Model keamanan:
/// - Tanpa network dan tanpa kode pihak ketiga:
///   prepare menolak manifest yang menyatakan
///   `networkFetch`, `ownStorage`, `downloadWrite`,
///   `notificationShow`, `chapterProvide`,
///   `pageProvide`, atau `subtitleProvide` untuk
///   jalur deklaratif ini — profil suara tidak butuh
///   jaringan, storage, unduhan, notifikasi, atau
///   konten lain. Kemampuan reader lain
///   (`dictionaryProvide`, `readingModeProvide`)
///   boleh dinyatakan plugin gabungan, tetapi hooks
///   entry TTS wajib persis `ttsProvide` dan jalur
///   ini tidak pernah memanggilnya. Runtime entry
///   wajib persis `declarative`.
/// - Tidak ada teks bebas, URL, path, nama suara,
///   kredensial, token, atau profil di dokumen
///   profil: hanya locale BCP 47 ketat, enum, angka,
///   dan bool tertutup, sehingga plugin tidak bisa
///   menyelundupkan data lewat profil.
/// - Opt-in per profil: fase load prepare mewajibkan
///   `enabledForProfile` dan perencana mewajibkan
///   `optedInForProfile` (keduanya default false,
///   fail-closed). Kids/incognito/identitas belum
///   termuat fail-closed di prepare dan perencana,
///   diperiksa sebelum entry di-parse / teks
///   diproses. Hash entry terhadap pin diperiksa
///   sebelum entry ditafsirkan.
/// - Teks hanya yang disetujui eksplisit
///   (`textApproved` wajib true, diperiksa sebelum
///   isi teks disentuh, pola gate reader), dibatasi
///   4.000 code unit selaras request TTS reader,
///   tanpa kontrol/bidi/tag yang menyamarkan log.
///   Konten dewasa hanya direncanakan bila toggle
///   18+ profil menyala; manifest NSFW juga hanya
///   lolos gate bila toggle 18+ menyala.
/// - Profil plugin hanya bisa MEMPERKETAT batas
///   pengguna: laju efektif adalah minimum profil
///   dan batas pengguna, jumlah ujaran efektif
///   adalah minimum. Ujaran melebihi cap tidak
///   dibuang diam-diam: dihitung sebagai sisa
///   tertunda agar host bisa melanjutkan.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

const int hutatsuReaderTtsSchemaVersion = 1;

/// Batas dokumen entry profil: profil hanya
/// enum/angka/bool/locale, jadi jauh di bawah batas
/// entry seam eksekusi.
const int hutatsuReaderTtsEntryMaxBytes = 64 * 1024;

const int hutatsuReaderTtsMaxLocales = 8;

/// Laju/nada dinyatakan permille (1000 = normal)
/// agar entry tidak membawa double: 500..2000
/// selaras `hutatsuPluginReaderMinSpeechRate`/
/// `MaxSpeechRate` (0,5–2,0) di kontrak reader.
const int hutatsuReaderTtsMinPermille = 500;
const int hutatsuReaderTtsMaxPermille = 2000;

/// Cap karakter per ujaran: selaras segmen reader
/// (maks 1.000) dengan lantai wajar agar ujaran
/// tidak terpotong menjadi serpihan.
const int hutatsuReaderTtsMinUtteranceChars = 40;
const int hutatsuReaderTtsMaxUtteranceChars = 1000;

/// Cap ujaran per rencana: selaras segmen reader
/// (maks 64, total maks 8.000 code unit); hasil kali
/// cap karakter × cap ujaran wajib ≤ total itu.
const int hutatsuReaderTtsMaxUtterancesCap = 64;
const int hutatsuReaderTtsMaxTotalChars = 8000;

const int hutatsuReaderTtsMaxPauseMs = 2000;

/// Cap teks per rencana: selaras request TTS reader
/// (4.000 code unit).
const int hutatsuReaderTtsMaxTextLength = 4000;

/// Preferensi gender suara; host memetakan ke suara
/// lokal yang tersedia. Bukan nama/identitas suara:
/// plugin tidak bisa menunjuk file/suara tertentu.
enum HutatsuReaderTtsVoiceGender {
  female,
  male,
  neutral,
}

HutatsuReaderTtsVoiceGender? hutatsuReaderTtsVoiceGenderFromWire(
  String wire,
) {
  for (final value in HutatsuReaderTtsVoiceGender.values) {
    if (value.name == wire) return value;
  }
  return null;
}

/// Strategi pemisahan teks menjadi ujaran oleh host.
/// `sentence`: akhir kalimat (. ! ? …). `clause`:
/// juga pemisah klausa (, ; :). `paragraph`: batas
/// paragraf dulu, lalu kalimat di dalamnya.
enum HutatsuReaderTtsSplitStrategy {
  sentence,
  clause,
  paragraph,
}

HutatsuReaderTtsSplitStrategy?
    hutatsuReaderTtsSplitStrategyFromWire(String wire) {
  for (final value in HutatsuReaderTtsSplitStrategy.values) {
    if (value.name == wire) return value;
  }
  return null;
}

/// Profil suara TTS deklaratif terverifikasi. Semua
/// field wajib eksplisit di entry; tidak ada default
/// diam-diam yang bisa dilonggarkan plugin.
/// Immutable: daftar locale tidak bisa diubah.
class HutatsuReaderTtsVoiceProfile {
  HutatsuReaderTtsVoiceProfile({
    required List<String> locales,
    required this.voiceGender,
    required this.speechRatePermille,
    required this.pitchPermille,
    required this.maxUtteranceChars,
    required this.maxUtterancesPerRequest,
    required this.pauseBetweenUtterancesMs,
    required this.splitStrategy,
    required this.readPunctuation,
  }) : locales = List.unmodifiable(locales);

  /// Locale BCP 47 ketat yang didukung profil,
  /// 1..8 unik. Perencana menolak locale di luar
  /// daftar ini (fail-closed, bukan fallback diam).
  final List<String> locales;
  final HutatsuReaderTtsVoiceGender voiceGender;

  /// Laju bicara permille 500..2000.
  final int speechRatePermille;

  /// Nada permille 500..2000.
  final int pitchPermille;

  /// Cap karakter per ujaran 40..1000.
  final int maxUtteranceChars;

  /// Cap ujaran per rencana 1..64.
  final int maxUtterancesPerRequest;

  /// Jeda antar ujaran, milidetik 0..2000.
  final int pauseBetweenUtterancesMs;
  final HutatsuReaderTtsSplitStrategy splitStrategy;

  /// Ucapkan tanda baca secara eksplisit.
  final bool readPunctuation;
}

enum HutatsuReaderTtsProfileReject {
  tooLarge,
  invalidBytes,
  notJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  missingField,
  badSchemaVersion,
  identityMismatch,
  badRuntime,
  badHooks,
  badProfile,
  outOfRange,
  incoherent,
}

class HutatsuReaderTtsProfileResult {
  const HutatsuReaderTtsProfileResult.ok(this.profile)
      : reject = null;
  const HutatsuReaderTtsProfileResult.rejected(this.reject)
      : profile = null;

  final HutatsuReaderTtsVoiceProfile? profile;
  final HutatsuReaderTtsProfileReject? reject;
  bool get isOk => profile != null;
}

const Set<String> _entryFields = {
  'schemaVersion',
  'id',
  'version',
  'kind',
  'runtime',
  'hooks',
  'voice',
};

const Set<String> _voiceFields = {
  'locales',
  'voiceGender',
  'speechRatePermille',
  'pitchPermille',
  'maxUtteranceChars',
  'maxUtterancesPerRequest',
  'pauseBetweenUtterancesMs',
  'splitStrategy',
  'readPunctuation',
};

/// Locale BCP 47 sederhana dan ketat, pola sama
/// kontrak reader: bahasa 2-3 huruf kecil, skrip
/// opsional Titlecase, wilayah opsional 2 huruf
/// besar/3 digit. Tanpa ekstensi/private-use yang
/// bisa menyelundupkan data.
final RegExp _localePattern = RegExp(
  r'^[a-z]{2,3}(-[A-Z][a-z]{3})?(-([A-Z]{2}|[0-9]{3}))?$',
);

bool _isValidLocale(String locale) =>
    locale.length <= 35 && _localePattern.hasMatch(locale);

/// Rentang + koherensi profil. Dipakai parser entry
/// dan perencana (profil yang dibangun manual
/// melewati parser tetap divalidasi ulang).
HutatsuReaderTtsProfileReject? hutatsuReaderTtsProfileValidate(
  HutatsuReaderTtsVoiceProfile profile,
) {
  if (profile.locales.isEmpty ||
      profile.locales.length > hutatsuReaderTtsMaxLocales ||
      profile.locales.toSet().length != profile.locales.length ||
      profile.locales.any((locale) => !_isValidLocale(locale))) {
    return HutatsuReaderTtsProfileReject.incoherent;
  }
  if (profile.speechRatePermille < hutatsuReaderTtsMinPermille ||
      profile.speechRatePermille > hutatsuReaderTtsMaxPermille ||
      profile.pitchPermille < hutatsuReaderTtsMinPermille ||
      profile.pitchPermille > hutatsuReaderTtsMaxPermille ||
      profile.maxUtteranceChars <
          hutatsuReaderTtsMinUtteranceChars ||
      profile.maxUtteranceChars >
          hutatsuReaderTtsMaxUtteranceChars ||
      profile.maxUtterancesPerRequest < 1 ||
      profile.maxUtterancesPerRequest >
          hutatsuReaderTtsMaxUtterancesCap ||
      profile.pauseBetweenUtterancesMs < 0 ||
      profile.pauseBetweenUtterancesMs >
          hutatsuReaderTtsMaxPauseMs) {
    return HutatsuReaderTtsProfileReject.outOfRange;
  }
  // Rencana tidak boleh melebihi total segmen reader:
  // cap karakter × cap ujaran wajib ≤ 8.000.
  if (profile.maxUtteranceChars *
          profile.maxUtterancesPerRequest >
      hutatsuReaderTtsMaxTotalChars) {
    return HutatsuReaderTtsProfileReject.incoherent;
  }
  return null;
}

/// Parse ketat entry deklaratif profil suara TTS.
/// Identitas entry (id/versi/kind) wajib sama persis
/// manifest, runtime wajib persis `declarative`,
/// hooks wajib persis `ttsProvide` (jalur deklaratif
/// ini tidak memanggil kemampuan lain). Field
/// tertutup, kunci ganda (termasuk bersarang), dan
/// field kredensial di kedalaman mana pun ditolak.
/// Pemanggil wajib memverifikasi hash entry terhadap
/// pin sebelum memanggil ini (prepare melakukannya);
/// fungsi ini sendiri tidak mengklaim provenance byte.
HutatsuReaderTtsProfileResult
    hutatsuPluginParseReaderTtsProfileEntry(
  List<int> entryBytes,
  HutatsuPluginManifest manifest,
) {
  HutatsuReaderTtsProfileResult rejected(
    HutatsuReaderTtsProfileReject reject,
  ) =>
      HutatsuReaderTtsProfileResult.rejected(reject);

  if (entryBytes.length > hutatsuReaderTtsEntryMaxBytes) {
    return rejected(HutatsuReaderTtsProfileReject.tooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(HutatsuReaderTtsProfileReject.invalidBytes);
  }
  // BOM UTF-8 ditolak: entry kanonik tanpa BOM,
  // byte terpin tidak ditafsirkan longgar.
  if (entryBytes.length >= 3 &&
      entryBytes[0] == 0xef &&
      entryBytes[1] == 0xbb &&
      entryBytes[2] == 0xbf) {
    return rejected(HutatsuReaderTtsProfileReject.invalidBytes);
  }
  String raw;
  try {
    raw = utf8.decode(entryBytes);
  } on FormatException {
    return rejected(HutatsuReaderTtsProfileReject.invalidBytes);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuReaderTtsProfileReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuReaderTtsProfileReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuReaderTtsProfileReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuReaderTtsProfileReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return rejected(
      HutatsuReaderTtsProfileReject.credentialField,
    );
  }
  for (final key in decoded.keys) {
    if (!_entryFields.contains(key)) {
      return rejected(HutatsuReaderTtsProfileReject.unknownField);
    }
  }
  for (final key in _entryFields) {
    if (!decoded.containsKey(key)) {
      return rejected(HutatsuReaderTtsProfileReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuReaderTtsSchemaVersion) {
    return rejected(
      HutatsuReaderTtsProfileReject.badSchemaVersion,
    );
  }
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version ||
      decoded['kind'] != HutatsuPluginKind.reader.name ||
      manifest.kind != HutatsuPluginKind.reader) {
    return rejected(
      HutatsuReaderTtsProfileReject.identityMismatch,
    );
  }
  if (decoded['runtime'] != 'declarative') {
    return rejected(HutatsuReaderTtsProfileReject.badRuntime);
  }
  final hooks = decoded['hooks'];
  if (hooks is! List ||
      hooks.length != 1 ||
      hooks.single !=
          HutatsuPluginCapability.ttsProvide.wireName ||
      !manifest.capabilities.contains(
        HutatsuPluginCapability.ttsProvide,
      )) {
    return rejected(HutatsuReaderTtsProfileReject.badHooks);
  }
  final voiceRaw = decoded['voice'];
  if (voiceRaw is! Map<String, dynamic>) {
    return rejected(HutatsuReaderTtsProfileReject.badProfile);
  }
  for (final key in voiceRaw.keys) {
    if (!_voiceFields.contains(key)) {
      return rejected(HutatsuReaderTtsProfileReject.unknownField);
    }
  }
  for (final key in _voiceFields) {
    if (!voiceRaw.containsKey(key)) {
      return rejected(HutatsuReaderTtsProfileReject.missingField);
    }
  }
  final localesRaw = voiceRaw['locales'];
  if (localesRaw is! List ||
      localesRaw.isEmpty ||
      localesRaw.length > hutatsuReaderTtsMaxLocales) {
    return rejected(HutatsuReaderTtsProfileReject.badProfile);
  }
  final locales = <String>[];
  final seenLocales = <String>{};
  for (final rawLocale in localesRaw) {
    if (rawLocale is! String ||
        !_isValidLocale(rawLocale) ||
        !seenLocales.add(rawLocale)) {
      return rejected(HutatsuReaderTtsProfileReject.badProfile);
    }
    locales.add(rawLocale);
  }
  // Tipe persis: double (termasuk 1000.0) dan bool
  // bukan int di JSON Dart, keduanya ditolak, tidak
  // dilipat.
  int? intField(String key) {
    final value = voiceRaw[key];
    return value is int ? value : null;
  }

  final genderRaw = voiceRaw['voiceGender'];
  final voiceGender = genderRaw is String
      ? hutatsuReaderTtsVoiceGenderFromWire(genderRaw)
      : null;
  final splitRaw = voiceRaw['splitStrategy'];
  final splitStrategy = splitRaw is String
      ? hutatsuReaderTtsSplitStrategyFromWire(splitRaw)
      : null;
  final speechRate = intField('speechRatePermille');
  final pitch = intField('pitchPermille');
  final maxChars = intField('maxUtteranceChars');
  final maxUtterances = intField('maxUtterancesPerRequest');
  final pauseMs = intField('pauseBetweenUtterancesMs');
  final readPunctuation = voiceRaw['readPunctuation'];
  if (voiceGender == null ||
      splitStrategy == null ||
      speechRate == null ||
      pitch == null ||
      maxChars == null ||
      maxUtterances == null ||
      pauseMs == null ||
      readPunctuation is! bool) {
    return rejected(HutatsuReaderTtsProfileReject.badProfile);
  }
  final profile = HutatsuReaderTtsVoiceProfile(
    locales: locales,
    voiceGender: voiceGender,
    speechRatePermille: speechRate,
    pitchPermille: pitch,
    maxUtteranceChars: maxChars,
    maxUtterancesPerRequest: maxUtterances,
    pauseBetweenUtterancesMs: pauseMs,
    splitStrategy: splitStrategy,
    readPunctuation: readPunctuation,
  );
  final invalid = hutatsuReaderTtsProfileValidate(profile);
  if (invalid != null) return rejected(invalid);
  return HutatsuReaderTtsProfileResult.ok(profile);
}

enum HutatsuReaderTtsPhase { install, load }

enum HutatsuReaderTtsPrepareReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notReaderKind,
  capabilityMissing,
  forbiddenCapability,
  entryPinMalformed,
  entryEmpty,
  entryTooLarge,
  entryInvalidBytes,
  entryPinMismatch,
  entryInvalid,
  consentBindingMissing,
  consentBindingMismatch,
  notEnabledForProfile,
  gateRejected,
}

/// Kemampuan yang tidak boleh dinyatakan manifest
/// untuk jalur TTS deklaratif: profil suara tidak
/// butuh jaringan, storage, unduhan, notifikasi,
/// atau konten chapter/halaman/subtitle lain.
const Set<HutatsuPluginCapability>
    hutatsuReaderTtsForbiddenCapabilities = {
  HutatsuPluginCapability.networkFetch,
  HutatsuPluginCapability.ownStorage,
  HutatsuPluginCapability.downloadWrite,
  HutatsuPluginCapability.notificationShow,
  HutatsuPluginCapability.chapterProvide,
  HutatsuPluginCapability.pageProvide,
  HutatsuPluginCapability.subtitleProvide,
};

/// Rencana profil suara terverifikasi yang
/// ditafsirkan host. Hanya ini yang keluar dari
/// prepare: profil enum/angka/bool/locale +
/// identitas plugin + pin entry.
class HutatsuReaderTtsPlan {
  const HutatsuReaderTtsPlan({
    required this.pluginId,
    required this.version,
    required this.entrySha256,
    required this.profile,
  });

  final String pluginId;
  final String version;
  final String entrySha256;
  final HutatsuReaderTtsVoiceProfile profile;
}

class HutatsuReaderTtsPrepareResult {
  const HutatsuReaderTtsPrepareResult.ok(this.plan)
      : reject = null,
        gateDecision = null,
        entryReject = null;
  const HutatsuReaderTtsPrepareResult.rejected(
    this.reject, {
    this.gateDecision,
    this.entryReject,
  }) : plan = null;

  final HutatsuReaderTtsPlan? plan;
  final HutatsuReaderTtsPrepareReject? reject;
  final HutatsuPluginGateDecision? gateDecision;
  final HutatsuReaderTtsProfileReject? entryReject;
  bool get isOk => plan != null;
}

/// Siapkan profil suara TTS plugin untuk fase
/// install atau load. [entrySha256] adalah pin hash
/// entry yang terikat persetujuan (dari index/
/// manifest terverifikasi, bukan dihitung dari byte
/// yang baru diunduh). [consentBinding] wajib ada
/// dan cocok manifest persis. Fase load mewajibkan
/// [enabledForProfile] true (opt-in per profil,
/// default false, fail-closed) dan mengulang seluruh
/// pemeriksaan dari byte tersimpan, termasuk gate
/// sideload penuh dari persetujuan tercatat untuk
/// sumber sideload. Manifest NSFW hanya lolos gate
/// bila toggle 18+ konteks menyala.
HutatsuReaderTtsPrepareResult
    hutatsuPluginPrepareReaderTtsProfile(
  HutatsuPluginGateContext context,
  HutatsuPluginManifest manifest, {
  required HutatsuReaderTtsPhase phase,
  required List<int> artifactBytes,
  required List<int> entryBytes,
  required String entrySha256,
  required HutatsuPluginConsentBinding? consentBinding,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  bool enabledForProfile = false,
  bool sideloadWarningAcknowledged = false,
  bool sideloadExplicitConsent = false,
  String? sideloadExpectedSha256,
}) {
  HutatsuReaderTtsPrepareResult rejected(
    HutatsuReaderTtsPrepareReject reject, {
    HutatsuPluginGateDecision? gateDecision,
    HutatsuReaderTtsProfileReject? entryReject,
  }) =>
      HutatsuReaderTtsPrepareResult.rejected(
        reject,
        gateDecision: gateDecision,
        entryReject: entryReject,
      );

  // Konteks sebelum byte entry disentuh: profil
  // Kids/incognito/belum termuat tidak mendapat
  // bocoran isi profil suara.
  if (!context.identityLoaded) {
    return rejected(
      HutatsuReaderTtsPrepareReject.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return rejected(HutatsuReaderTtsPrepareReject.kidsProfile);
  }
  if (context.isIncognito) {
    return rejected(HutatsuReaderTtsPrepareReject.incognito);
  }
  if (manifest.kind != HutatsuPluginKind.reader) {
    return rejected(HutatsuReaderTtsPrepareReject.notReaderKind);
  }
  if (!manifest.capabilities.contains(
    HutatsuPluginCapability.ttsProvide,
  )) {
    return rejected(
      HutatsuReaderTtsPrepareReject.capabilityMissing,
    );
  }
  if (manifest.capabilities.any(
    hutatsuReaderTtsForbiddenCapabilities.contains,
  )) {
    return rejected(
      HutatsuReaderTtsPrepareReject.forbiddenCapability,
    );
  }
  if (consentBinding == null) {
    return rejected(
      HutatsuReaderTtsPrepareReject.consentBindingMissing,
    );
  }
  if (!consentBinding.matches(manifest)) {
    return rejected(
      HutatsuReaderTtsPrepareReject.consentBindingMismatch,
    );
  }
  if (!hutatsuPluginIsSha256(entrySha256)) {
    return rejected(
      HutatsuReaderTtsPrepareReject.entryPinMalformed,
    );
  }
  if (entryBytes.isEmpty) {
    return rejected(HutatsuReaderTtsPrepareReject.entryEmpty);
  }
  if (entryBytes.length > hutatsuReaderTtsEntryMaxBytes) {
    return rejected(HutatsuReaderTtsPrepareReject.entryTooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(
      HutatsuReaderTtsPrepareReject.entryInvalidBytes,
    );
  }
  // Hash entry terhadap pin SEBELUM entry ditafsirkan.
  if (hutatsuPluginVerifyArtifact(
        bytes: entryBytes,
        expectedSha256: entrySha256,
      ) !=
      HutatsuPluginHashVerdict.match) {
    return rejected(
      HutatsuReaderTtsPrepareReject.entryPinMismatch,
    );
  }
  final parsed = hutatsuPluginParseReaderTtsProfileEntry(
    entryBytes,
    manifest,
  );
  if (!parsed.isOk) {
    return rejected(
      HutatsuReaderTtsPrepareReject.entryInvalid,
      entryReject: parsed.reject,
    );
  }
  if (phase == HutatsuReaderTtsPhase.load &&
      !enabledForProfile) {
    return rejected(
      HutatsuReaderTtsPrepareReject.notEnabledForProfile,
    );
  }
  final isSideload = source == HutatsuPluginSource.manualSideload;
  final gate = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: manifest,
      action: isSideload
          ? HutatsuPluginGateAction.sideload
          : phase == HutatsuReaderTtsPhase.install
              ? HutatsuPluginGateAction.install
              : HutatsuPluginGateAction.activate,
      source: source,
      artifactBytes: artifactBytes,
      consentBinding: consentBinding,
      sideloadWarningAcknowledged: sideloadWarningAcknowledged,
      sideloadExplicitConsent: sideloadExplicitConsent,
      sideloadExpectedSha256: sideloadExpectedSha256,
    ),
  );
  if (!gate.isAllowed) {
    return rejected(
      HutatsuReaderTtsPrepareReject.gateRejected,
      gateDecision: gate.decision,
    );
  }
  return HutatsuReaderTtsPrepareResult.ok(
    HutatsuReaderTtsPlan(
      pluginId: manifest.id,
      version: manifest.version,
      entrySha256: entrySha256,
      profile: parsed.profile!,
    ),
  );
}

/// Batas pengguna dari pengaturan aplikasi. Profil
/// plugin hanya bisa memperketat nilai ini.
class HutatsuReaderTtsUserLimits {
  const HutatsuReaderTtsUserLimits({
    required this.maxSpeechRatePermille,
    required this.maxUtterancesPerRequest,
  });

  /// Laju maksimum yang pengguna izinkan, permille.
  final int maxSpeechRatePermille;

  /// Ujaran maksimum per rencana yang pengguna
  /// izinkan.
  final int maxUtterancesPerRequest;
}

enum HutatsuReaderTtsPlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notOptedIn,
  invalidProfile,
  textNotApproved,
  adultNotAllowed,
  invalidLocale,
  localeNotSupported,
  invalidUserLimits,
  invalidText,
}

/// Rencana ujaran host di bawah profil plugin
/// terverifikasi. Immutable; host mensintesis tiap
/// ujaran dengan engine TTS lokalnya. Ujaran sisa
/// melebihi cap dihitung di [deferredUtteranceCount]/
/// [deferredChars], tidak dibuang diam-diam.
class HutatsuReaderTtsUtterancePlan {
  HutatsuReaderTtsUtterancePlan({
    required this.block,
    required List<String> utterances,
    required this.locale,
    required this.voiceGender,
    required this.effectiveSpeechRatePermille,
    required this.pitchPermille,
    required this.pauseBetweenUtterancesMs,
    required this.readPunctuation,
    required this.deferredUtteranceCount,
    required this.deferredChars,
  }) : utterances = List.unmodifiable(utterances);

  final HutatsuReaderTtsPlanBlock? block;
  final List<String> utterances;
  final String locale;
  final HutatsuReaderTtsVoiceGender voiceGender;

  /// Minimum laju profil dan batas pengguna.
  final int effectiveSpeechRatePermille;
  final int pitchPermille;
  final int pauseBetweenUtterancesMs;
  final bool readPunctuation;
  final int deferredUtteranceCount;
  final int deferredChars;

  bool get isBlocked => block != null;
  int get plannedChars =>
      utterances.fold(0, (sum, u) => sum + u.length);
}

/// Teks host yang akan diucapkan: non-kosong, di
/// bawah cap, tanpa kontrol selain tab/baris baru
/// dan tanpa bidi/tag/noncharacter/surrogate tunggal
/// yang menyamarkan log. Teks berasal dari host
/// sendiri dan hasil rencana kembali ke host untuk
/// diucapkan lokal — tidak ada egress/render di
/// jalur ini; teks yang berasal dari plugin tetap
/// wajib melewati validasi teks penuh kontrak reader.
bool _isValidTtsText(String value) {
  if (value.isEmpty ||
      value.length > hutatsuReaderTtsMaxTextLength) {
    return false;
  }
  if (value.trim().isEmpty) return false;
  for (final rune in value.runes) {
    if (rune < 0x20 &&
        rune != 0x09 &&
        rune != 0x0a &&
        rune != 0x0d) {
      return false;
    }
    if ((rune >= 0x7f && rune <= 0x9f) ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        rune == 0xe0001 ||
        (rune >= 0xe0020 && rune <= 0xe007f) ||
        (rune >= 0xfdd0 && rune <= 0xfdef) ||
        (rune & 0xfffe) == 0xfffe ||
        (rune >= 0xd800 && rune <= 0xdfff)) {
      return false;
    }
  }
  return true;
}

bool _isSentenceEnd(int codeUnit) =>
    codeUnit == 0x2e || // .
    codeUnit == 0x21 || // !
    codeUnit == 0x3f || // ?
    codeUnit == 0x2026; // …

bool _isClauseEnd(int codeUnit) =>
    codeUnit == 0x2c || // ,
    codeUnit == 0x3b || // ;
    codeUnit == 0x3a; // :

bool _isClosingQuote(int codeUnit) =>
    codeUnit == 0x22 || // "
    codeUnit == 0x27 || // '
    codeUnit == 0x201d || // ”
    codeUnit == 0x2019 || // ’
    codeUnit == 0x29 || // )
    codeUnit == 0x5d; // ]

bool _isSpace(int codeUnit) =>
    codeUnit == 0x20 ||
    codeUnit == 0x09 ||
    codeUnit == 0x0a ||
    codeUnit == 0x0d;

/// Pisah satu blok teks pada batas kalimat/klausa:
/// tanda akhir diikuti spasi, akhir blok, atau tanda
/// kutip penutup lalu spasi. Deterministik, tanpa
/// regex, tanpa locale engine.
List<String> _splitBlock(
  String block,
  HutatsuReaderTtsSplitStrategy strategy,
) {
  final parts = <String>[];
  var start = 0;
  var i = 0;
  while (i < block.length) {
    final unit = block.codeUnitAt(i);
    final isEnd = _isSentenceEnd(unit) ||
        (strategy == HutatsuReaderTtsSplitStrategy.clause &&
            _isClauseEnd(unit));
    if (!isEnd) {
      i++;
      continue;
    }
    var end = i + 1;
    // Rangkaian tanda akhir (mis. "?!" atau "...")
    // tetap satu batas.
    while (end < block.length &&
        (_isSentenceEnd(block.codeUnitAt(end)) ||
            (strategy == HutatsuReaderTtsSplitStrategy.clause &&
                _isClauseEnd(block.codeUnitAt(end))))) {
      end++;
    }
    var after = end;
    while (after < block.length &&
        _isClosingQuote(block.codeUnitAt(after))) {
      after++;
    }
    if (after >= block.length || _isSpace(block.codeUnitAt(after))) {
      final part = block.substring(start, after).trim();
      if (part.isNotEmpty) parts.add(part);
      start = after;
      i = after;
    } else {
      i = end;
    }
  }
  final tail = block.substring(start).trim();
  if (tail.isNotEmpty) parts.add(tail);
  return parts;
}

/// Potong paksa potongan melebihi cap pada spasi
/// terakhir di dalam cap; kata tunggal yang melebihi
/// cap dipotong keras tanpa membelah surrogate pair.
List<String> _enforceUtteranceCap(String part, int maxChars) {
  final pieces = <String>[];
  var rest = part;
  while (rest.length > maxChars) {
    var cut = rest.lastIndexOf(' ', maxChars);
    if (cut <= 0) {
      cut = maxChars;
      // Jangan belah surrogate pair di batas potong.
      final unit = rest.codeUnitAt(cut - 1);
      if (unit >= 0xd800 && unit <= 0xdbff) cut--;
    }
    final piece = rest.substring(0, cut).trim();
    if (piece.isNotEmpty) pieces.add(piece);
    rest = rest.substring(cut).trim();
  }
  if (rest.isNotEmpty) pieces.add(rest);
  return pieces;
}

/// Rencanakan ujaran host di bawah profil suara
/// plugin terverifikasi. Deterministik, tanpa
/// network, tanpa sintesis: hasil hanya daftar
/// ujaran + parameter suara untuk engine TTS lokal
/// host.
///
/// [optedInForProfile] adalah opt-in eksplisit
/// profil aktif untuk plugin ini (wajib diisi
/// pemanggil, false memblokir). [textApproved] wajib
/// true: teks chapter/halaman yang pengguna setujui
/// eksplisit untuk dibaca keras, diperiksa sebelum
/// isi teks disentuh. [isAdultContent] menandai
/// konten dewasa: hanya direncanakan bila toggle
/// 18+ konteks menyala. [locale] wajib didukung
/// profil persis; tidak ada fallback diam ke bahasa
/// lain.
HutatsuReaderTtsUtterancePlan hutatsuPluginPlanReaderTtsUtterances(
  HutatsuPluginGateContext context,
  HutatsuReaderTtsVoiceProfile profile, {
  required bool optedInForProfile,
  required bool textApproved,
  required bool isAdultContent,
  required String locale,
  required String text,
  required HutatsuReaderTtsUserLimits userLimits,
}) {
  HutatsuReaderTtsUtterancePlan blocked(
    HutatsuReaderTtsPlanBlock block,
  ) =>
      HutatsuReaderTtsUtterancePlan(
        block: block,
        utterances: const [],
        locale: locale,
        voiceGender: profile.voiceGender,
        effectiveSpeechRatePermille: 0,
        pitchPermille: 0,
        pauseBetweenUtterancesMs: 0,
        readPunctuation: false,
        deferredUtteranceCount: 0,
        deferredChars: 0,
      );

  // Gate identitas/profil/opt-in sebelum teks apa pun
  // diproses: hasil blokir tidak membawa ujaran.
  if (!context.identityLoaded) {
    return blocked(HutatsuReaderTtsPlanBlock.identityNotLoaded);
  }
  if (context.isKids) {
    return blocked(HutatsuReaderTtsPlanBlock.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuReaderTtsPlanBlock.incognito);
  }
  if (!optedInForProfile) {
    return blocked(HutatsuReaderTtsPlanBlock.notOptedIn);
  }
  if (hutatsuReaderTtsProfileValidate(profile) != null) {
    return blocked(HutatsuReaderTtsPlanBlock.invalidProfile);
  }
  if (!textApproved) {
    return blocked(HutatsuReaderTtsPlanBlock.textNotApproved);
  }
  if (isAdultContent && !context.adultToggle18) {
    return blocked(HutatsuReaderTtsPlanBlock.adultNotAllowed);
  }
  if (!_isValidLocale(locale)) {
    return blocked(HutatsuReaderTtsPlanBlock.invalidLocale);
  }
  if (!profile.locales.contains(locale)) {
    return blocked(HutatsuReaderTtsPlanBlock.localeNotSupported);
  }
  if (userLimits.maxSpeechRatePermille <
          hutatsuReaderTtsMinPermille ||
      userLimits.maxSpeechRatePermille >
          hutatsuReaderTtsMaxPermille ||
      userLimits.maxUtterancesPerRequest < 1 ||
      userLimits.maxUtterancesPerRequest >
          hutatsuReaderTtsMaxUtterancesCap) {
    return blocked(HutatsuReaderTtsPlanBlock.invalidUserLimits);
  }
  if (!_isValidTtsText(text)) {
    return blocked(HutatsuReaderTtsPlanBlock.invalidText);
  }

  // Plugin hanya memperketat batas pengguna.
  final effectiveRate =
      profile.speechRatePermille < userLimits.maxSpeechRatePermille
          ? profile.speechRatePermille
          : userLimits.maxSpeechRatePermille;
  final effectiveMaxUtterances =
      profile.maxUtterancesPerRequest <
              userLimits.maxUtterancesPerRequest
          ? profile.maxUtterancesPerRequest
          : userLimits.maxUtterancesPerRequest;

  final normalized = text.replaceAll('\r\n', '\n');
  final blocks =
      profile.splitStrategy ==
              HutatsuReaderTtsSplitStrategy.paragraph
          ? normalized.split(RegExp(r'\n[ \t]*\n'))
          : [normalized];
  final all = <String>[];
  for (final block in blocks) {
    for (final part in _splitBlock(block, profile.splitStrategy)) {
      all.addAll(
        _enforceUtteranceCap(part, profile.maxUtteranceChars),
      );
    }
  }
  // Teks sah non-kosong selalu menghasilkan minimal
  // satu ujaran; jaga-jaga fail-closed bila tidak.
  if (all.isEmpty) {
    return blocked(HutatsuReaderTtsPlanBlock.invalidText);
  }
  final planned = all.take(effectiveMaxUtterances).toList();
  final deferred = all.skip(effectiveMaxUtterances).toList();
  return HutatsuReaderTtsUtterancePlan(
    block: null,
    utterances: planned,
    locale: locale,
    voiceGender: profile.voiceGender,
    effectiveSpeechRatePermille: effectiveRate,
    pitchPermille: profile.pitchPermille,
    pauseBetweenUtterancesMs: profile.pauseBetweenUtterancesMs,
    readPunctuation: profile.readPunctuation,
    deferredUtteranceCount: deferred.length,
    deferredChars: deferred.fold(0, (sum, u) => sum + u.length),
  );
}
