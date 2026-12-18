/// Ekstensi Terkelola 6.2 — self-heal provider seam (declarative, pure Dart).
///
/// Pola cloudstream heal (diagnose -> repair -> mandatory version bump),
/// dibatasi aturan Hutatsu: seam ini hanya MENDETEKSI provider pecah dari
/// sinyal health/fixture yang diserahkan host dan MENYUSUN rencana bump
/// versi semver sebagai usulan. Seam tidak melakukan network, tidak
/// mengunduh/menjalankan kode pihak ketiga, tidak mem-publish apa pun, dan
/// tidak menambah dependency. Publish selalu keputusan host/owner sesudah
/// fixture regresi hijau.
///
/// Aturan mengikat:
/// * Resmi per-situs = terkelola: rencana heal otomatis boleh disusun.
/// * Komunitas = manual user: status dilaporkan jujur, tetapi tidak ada
///   rencana bump otomatis dan tidak ada aksi otomatis.
/// * Gate Kids / incognito / identitas belum termuat / NSFW fail-closed:
///   status tidak dinilai sama sekali (unknown), bukan ditebak.
/// * Blacklist owner (animeindo.cloud, myanimeku) ditolak sebelum gate.
/// * Status jujur: tanpa sinyal segar = unknown, bukan healthy/broken;
///   429/403 = degraded (host hidup), bukan broken/mati.
library;

/// Kesehatan provider hasil deteksi. Enum tertutup, empat nilai saja.
enum ProviderHealthStatus { healthy, degraded, broken, unknown }

/// Asal provider. Resmi per-situs terkelola otomatis; komunitas manual.
enum ProviderOrigin { official, community }

/// Klasifikasi konten. [unclassified] diperlakukan seperti NSFW
/// (fail-closed) sampai terbukti aman.
enum ProviderContentClass { safe, adult, unclassified }

/// Jenis sinyal yang diserahkan host. Seam tidak mengambil sinyal sendiri.
enum ProviderSignalKind { healthProbe, fixtureCheck, extractorProbe }

/// Penyebab kegagalan terstruktur. Tidak ada teks bebas dari situs.
enum ProviderFailureKind {
  none,
  httpClientError,
  httpServerError,
  rateLimited,
  blocked,
  timeout,
  networkUnreachable,
  parseMismatch,
  emptyResult,
  extractorBroken,
  structureDrift,
  hostMigrated,
  unknownFailure,
}

/// Keputusan rencana heal. Enum tertutup.
enum ProviderHealDecision {
  noAction,
  monitor,
  proposeVersionBump,
  quarantineProvider,
  manualReview,
  manualCommunityReview,
  blockedByGate,
  rejectedBlacklist,
}

/// Alasan terstruktur untuk laporan/UI. Tanpa judul/kredensial/konten.
enum ProviderHealReason {
  blacklistedHost,
  identityNotLoaded,
  kidsProfile,
  incognito,
  adultNotAllowed,
  noFreshSignal,
  staleSignalOnly,
  futureSignalIgnored,
  rateLimited,
  blockedBySite,
  transientFailure,
  repeatedDefinitiveFailure,
  fixtureStructureDrift,
  fixtureOversize,
  fixtureMissingResult,
  healBudgetExhausted,
  communityManualOnly,
  hostMigrated,
  healthyLatestSignal,
  conflictingSignals,
}

/// Jenis bump semver yang boleh diusulkan otomatis. Major tidak pernah
/// otomatis: perubahan breaking selalu review manual host.
enum ProviderVersionBumpKind { patch, minor }

const int providerSelfHealMaxSignals = 64;
const int providerSelfHealMaxFixtures = 32;
const int providerSelfHealFixtureMaxBytesCap = 2 * 1024 * 1024;
const int providerSelfHealMaxHealAttemptsPerWindow = 3;
const Duration providerSelfHealSignalMaxAge = Duration(days: 7);
const Duration providerSelfHealClockSkew = Duration(minutes: 5);

/// Identitas provider yang dinilai. Host divalidasi + dikanonikalisasi
/// saat evaluasi; host blacklist ditolak di sana, bukan di konstruktor,
/// supaya keputusan penolakan terstruktur dan bisa dilaporkan.
class ProviderIdentity {
  const ProviderIdentity({
    required this.id,
    required this.host,
    required this.origin,
    required this.currentVersion,
    this.contentClass = ProviderContentClass.unclassified,
  });

  final String id;
  final String host;
  final ProviderOrigin origin;

  /// Versi semver saat ini, mis. `1.4.2`. Prerelease ditolak.
  final String currentVersion;
  final ProviderContentClass contentClass;
}

/// Satu sinyal health/fixture dari host. [succeeded] true berarti probe
/// terakhir lolos; kegagalan wajib membawa [failureKind] selain none.
class ProviderSignal {
  const ProviderSignal({
    required this.kind,
    required this.observedAt,
    required this.succeeded,
    this.failureKind = ProviderFailureKind.none,
    this.httpStatus,
  });

  final ProviderSignalKind kind;
  final DateTime observedAt;
  final bool succeeded;
  final ProviderFailureKind failureKind;
  final int? httpStatus;
}

/// Fixture regresi terstruktur: hanya hash struktur + cap + hitungan.
/// Tanpa konten nyata: tidak ada judul, URL, HTML, cookie, atau kredensial
/// yang boleh masuk fixture (parser JSON menolak field di luar daftar).
class ProviderRegressionFixture {
  const ProviderRegressionFixture({
    required this.id,
    required this.providerId,
    required this.structureHash,
    required this.maxBytes,
    required this.capturedAt,
    this.expectedFieldCount = 0,
    this.schemaVersion = 1,
  });

  final String id;
  final String providerId;

  /// SHA-256 hex huruf kecil (64 karakter) dari struktur ternormalisasi.
  final String structureHash;

  /// Cap ukuran respons fixture, 1..[providerSelfHealFixtureMaxBytesCap].
  final int maxBytes;
  final DateTime capturedAt;
  final int expectedFieldCount;
  final int schemaVersion;

  static const Set<String> _fields = {
    'schemaVersion',
    'id',
    'providerId',
    'structureHash',
    'maxBytes',
    'capturedAt',
    'expectedFieldCount',
  };

  /// Parse fixture dari map JSON dengan field tertutup. Field asing
  /// (termasuk title/url/token/password/cookie/html/body) ditolak.
  /// Host wajib memakai decoder JSON ketat anti kunci-duplikat sebelum
  /// menyerahkan map ke sini.
  factory ProviderRegressionFixture.fromJson(Map<String, Object?> json) {
    for (final key in json.keys) {
      if (!_fields.contains(key)) {
        throw ArgumentError.value(key, 'fixture', 'field tidak dikenal');
      }
    }
    final schemaVersion = json['schemaVersion'];
    final id = json['id'];
    final providerId = json['providerId'];
    final structureHash = json['structureHash'];
    final maxBytes = json['maxBytes'];
    final capturedAtRaw = json['capturedAt'];
    final expectedFieldCount = json['expectedFieldCount'] ?? 0;
    if (schemaVersion is! int ||
        id is! String ||
        providerId is! String ||
        structureHash is! String ||
        maxBytes is! int ||
        capturedAtRaw is! String ||
        expectedFieldCount is! int) {
      throw ArgumentError('fixture: tipe field tidak valid');
    }
    final capturedAt = DateTime.tryParse(capturedAtRaw);
    if (capturedAt == null) {
      throw ArgumentError.value(
        capturedAtRaw,
        'capturedAt',
        'bukan tanggal valid',
      );
    }
    return ProviderRegressionFixture(
      id: id,
      providerId: providerId,
      structureHash: structureHash,
      maxBytes: maxBytes,
      capturedAt: capturedAt,
      expectedFieldCount: expectedFieldCount,
      schemaVersion: schemaVersion,
    );
  }

  Map<String, Object?> toJson() => {
        'schemaVersion': schemaVersion,
        'id': id,
        'providerId': providerId,
        'structureHash': structureHash,
        'maxBytes': maxBytes,
        'capturedAt': capturedAt.toUtc().toIso8601String(),
        'expectedFieldCount': expectedFieldCount,
      };
}

/// Hasil cek satu fixture oleh host: hash + ukuran aktual saja.
class ProviderFixtureResult {
  const ProviderFixtureResult({
    required this.fixtureId,
    required this.actualStructureHash,
    required this.actualBytes,
    required this.checkedAt,
    this.actualFieldCount = 0,
  });

  final String fixtureId;
  final String actualStructureHash;
  final int actualBytes;
  final DateTime checkedAt;
  final int actualFieldCount;
}

/// Gate fail-closed. Default tertutup semua, meniru katalog terkelola.
class ProviderSelfHealGate {
  const ProviderSelfHealGate({
    this.identityLoaded = false,
    this.isKidsProfile = true,
    this.incognito = true,
    this.adultSourcesAllowed = false,
  });

  final bool identityLoaded;
  final bool isKidsProfile;
  final bool incognito;
  final bool adultSourcesAllowed;

  bool get mayEvaluate => identityLoaded && !isKidsProfile && !incognito;
}

/// Usulan bump versi untuk host. Tidak pernah publish sendiri.
class ProviderVersionBumpProposal {
  const ProviderVersionBumpProposal({
    required this.fromVersion,
    required this.toVersion,
    required this.kind,
  });

  final String fromVersion;
  final String toVersion;
  final ProviderVersionBumpKind kind;

  /// Selalu false: seam hanya mengusulkan, host yang publish.
  bool get publishesAutomatically => false;

  /// Selalu true: fixture regresi + persetujuan host wajib sebelum rilis.
  bool get requiresHostApproval => true;
}

/// Rencana heal hasil evaluasi. Immutable, tanpa efek samping.
class ProviderSelfHealPlan {
  const ProviderSelfHealPlan({
    required this.status,
    required this.decision,
    required this.reasons,
    required this.automaticAllowed,
    required this.requiresUserAction,
    this.proposal,
    this.driftedFixtureIds = const [],
  });

  final ProviderHealthStatus status;
  final ProviderHealDecision decision;
  final List<ProviderHealReason> reasons;

  /// True hanya untuk provider resmi dengan gate terbuka dan keputusan
  /// heal otomatis. Komunitas selalu false.
  final bool automaticAllowed;

  /// True bila user/host harus bertindak manual (komunitas, karantina,
  /// review manual).
  final bool requiresUserAction;
  final ProviderVersionBumpProposal? proposal;
  final List<String> driftedFixtureIds;

  bool get publishesAutomatically => false;
}

final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{0,127}$');
final RegExp _hashPattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _hostLabelPattern = RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$');
final RegExp _semverPattern = RegExp(
  r'^(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})'
  r'(\+[0-9A-Za-z.-]+)?$',
);

/// Kanonikalisasi host: huruf kecil, titik Unicode jadi titik ASCII,
/// trailing dot dibuang. Mengembalikan null bila bukan host telanjang
/// yang valid (skema/path/port/kredensial/IP/spasi ditolak).
String? canonicalizeProviderHost(String raw) {
  var host = raw.trim().toLowerCase();
  host = host
      .replaceAll('。', '.')
      .replaceAll('．', '.')
      .replaceAll('｡', '.');
  while (host.endsWith('.')) {
    host = host.substring(0, host.length - 1);
  }
  if (host.isEmpty || host.length > 253) return null;
  if (host.contains('/') ||
      host.contains(':') ||
      host.contains('@') ||
      host.contains(' ') ||
      host.contains('_') ||
      host.contains('%') ||
      host.contains('[') ||
      host.contains(']')) {
    return null;
  }
  final labels = host.split('.');
  if (labels.length < 2) return null;
  for (final label in labels) {
    if (label.isEmpty || label.length > 63) return null;
    if (!_hostLabelPattern.hasMatch(label)) return null;
  }
  // IP telanjang bukan host provider.
  if (labels.every((label) => int.tryParse(label) != null)) return null;
  return host;
}

/// Blacklist owner: animeindo.cloud (+ subdomain) dan myanimeku
/// (label myanimeku di posisi mana pun, DEMO palsu). Host mirip seperti
/// bukanmyanimeku.com / myanimeku-fake.com tidak tertangkap.
bool isBlacklistedProviderHost(String canonicalHost) {
  if (canonicalHost == 'animeindo.cloud' ||
      canonicalHost.endsWith('.animeindo.cloud')) {
    return true;
  }
  return canonicalHost.split('.').contains('myanimeku');
}

({int major, int minor, int patch})? _parseSemver(String version) {
  final match = _semverPattern.firstMatch(version.trim());
  if (match == null) return null;
  return (
    major: int.parse(match.group(1)!),
    minor: int.parse(match.group(2)!),
    patch: int.parse(match.group(3)!),
  );
}

bool _isDefinitive(ProviderFailureKind kind) => switch (kind) {
      ProviderFailureKind.httpClientError ||
      ProviderFailureKind.parseMismatch ||
      ProviderFailureKind.emptyResult ||
      ProviderFailureKind.extractorBroken ||
      ProviderFailureKind.structureDrift ||
      ProviderFailureKind.hostMigrated =>
        true,
      _ => false,
    };

bool _isTransient(ProviderFailureKind kind) => switch (kind) {
      ProviderFailureKind.httpServerError ||
      ProviderFailureKind.timeout ||
      ProviderFailureKind.networkUnreachable ||
      ProviderFailureKind.unknownFailure =>
        true,
      _ => false,
    };

void _validateIdentity(ProviderIdentity identity) {
  if (!_idPattern.hasMatch(identity.id)) {
    throw ArgumentError.value(identity.id, 'id', 'id provider tidak valid');
  }
  if (_parseSemver(identity.currentVersion) == null) {
    throw ArgumentError.value(
      identity.currentVersion,
      'currentVersion',
      'bukan semver x.y.z',
    );
  }
}

void _validateFixtures(
  ProviderIdentity identity,
  List<ProviderRegressionFixture> fixtures,
  DateTime now,
) {
  if (fixtures.length > providerSelfHealMaxFixtures) {
    throw ArgumentError('fixture melebihi cap $providerSelfHealMaxFixtures');
  }
  final seen = <String>{};
  for (final fixture in fixtures) {
    if (fixture.schemaVersion != 1) {
      throw ArgumentError.value(
        fixture.schemaVersion,
        'schemaVersion',
        'fixture hanya schemaVersion 1',
      );
    }
    if (!_idPattern.hasMatch(fixture.id) || !seen.add(fixture.id)) {
      throw ArgumentError.value(fixture.id, 'fixture.id', 'tidak valid/dobel');
    }
    if (fixture.providerId != identity.id) {
      throw ArgumentError.value(
        fixture.providerId,
        'fixture.providerId',
        'fixture milik provider lain',
      );
    }
    if (!_hashPattern.hasMatch(fixture.structureHash)) {
      throw ArgumentError.value(
        fixture.structureHash,
        'structureHash',
        'bukan sha256 hex huruf kecil',
      );
    }
    if (fixture.maxBytes < 1 ||
        fixture.maxBytes > providerSelfHealFixtureMaxBytesCap) {
      throw ArgumentError.value(
        fixture.maxBytes,
        'maxBytes',
        'di luar cap fixture',
      );
    }
    if (fixture.expectedFieldCount < 0 ||
        fixture.expectedFieldCount > 100000) {
      throw ArgumentError.value(
        fixture.expectedFieldCount,
        'expectedFieldCount',
        'di luar batas',
      );
    }
    if (now.difference(fixture.capturedAt) > const Duration(days: 180)) {
      throw ArgumentError.value(
        fixture.capturedAt,
        'capturedAt',
        'fixture kedaluwarsa, tangkap ulang',
      );
    }
    if (fixture.capturedAt.isAfter(now.add(providerSelfHealClockSkew))) {
      throw ArgumentError.value(
        fixture.capturedAt,
        'capturedAt',
        'fixture dari masa depan',
      );
    }
  }
}

/// Evaluasi self-heal provider. Murni: input terstruktur -> rencana.
/// Input malformed (id/semver/fixture) melempar [ArgumentError]
/// (fail-closed); sinyal basi/masa depan diabaikan jujur, bukan ditebak.
ProviderSelfHealPlan evaluateProviderSelfHeal({
  required ProviderIdentity identity,
  required List<ProviderSignal> signals,
  required ProviderSelfHealGate gate,
  required DateTime now,
  List<ProviderRegressionFixture> fixtures = const [],
  List<ProviderFixtureResult> fixtureResults = const [],
  int healAttemptsInWindow = 0,
}) {
  _validateIdentity(identity);
  _validateFixtures(identity, fixtures, now);
  if (signals.length > providerSelfHealMaxSignals) {
    throw ArgumentError('sinyal melebihi cap $providerSelfHealMaxSignals');
  }
  if (healAttemptsInWindow < 0) {
    throw ArgumentError.value(
      healAttemptsInWindow,
      'healAttemptsInWindow',
      'tidak boleh negatif',
    );
  }

  // 1. Blacklist sebelum apa pun: tidak dinilai, tidak di-heal.
  final host = canonicalizeProviderHost(identity.host);
  if (host == null) {
    throw ArgumentError.value(identity.host, 'host', 'bukan host valid');
  }
  if (isBlacklistedProviderHost(host)) {
    return const ProviderSelfHealPlan(
      status: ProviderHealthStatus.unknown,
      decision: ProviderHealDecision.rejectedBlacklist,
      reasons: [ProviderHealReason.blacklistedHost],
      automaticAllowed: false,
      requiresUserAction: false,
    );
  }

  // 2. Gate fail-closed: Kids/incognito/identitas/NSFW tidak dinilai.
  final gateReasons = <ProviderHealReason>[
    if (!gate.identityLoaded) ProviderHealReason.identityNotLoaded,
    if (gate.isKidsProfile) ProviderHealReason.kidsProfile,
    if (gate.incognito) ProviderHealReason.incognito,
    if (identity.contentClass != ProviderContentClass.safe &&
        !gate.adultSourcesAllowed)
      ProviderHealReason.adultNotAllowed,
  ];
  if (gateReasons.isNotEmpty) {
    return ProviderSelfHealPlan(
      status: ProviderHealthStatus.unknown,
      decision: ProviderHealDecision.blockedByGate,
      reasons: List.unmodifiable(gateReasons),
      automaticAllowed: false,
      requiresUserAction: false,
    );
  }

  // 3. Sinyal segar saja yang dinilai. Masa depan di luar skew dan
  // sinyal basi diabaikan dengan alasan jujur.
  final reasons = <ProviderHealReason>{};
  final fresh = <ProviderSignal>[];
  var sawStale = false;
  for (final signal in signals) {
    if (signal.observedAt.isAfter(now.add(providerSelfHealClockSkew))) {
      reasons.add(ProviderHealReason.futureSignalIgnored);
      continue;
    }
    if (now.difference(signal.observedAt) >
        providerSelfHealSignalMaxAge) {
      sawStale = true;
      continue;
    }
    if (!signal.succeeded &&
        signal.failureKind == ProviderFailureKind.none) {
      throw ArgumentError('sinyal gagal wajib membawa failureKind');
    }
    if (signal.succeeded &&
        signal.failureKind != ProviderFailureKind.none) {
      throw ArgumentError('sinyal sukses tidak boleh membawa failureKind');
    }
    fresh.add(signal);
  }
  fresh.sort((a, b) => b.observedAt.compareTo(a.observedAt));

  // 4. Fixture regresi: drift hash / oversize terstruktur.
  final fixtureById = {for (final f in fixtures) f.id: f};
  final drifted = <String>[];
  var oversize = false;
  final resultIds = <String>{};
  final freshResultIds = <String>{};
  for (final result in fixtureResults) {
    final fixture = fixtureById[result.fixtureId];
    if (fixture == null) {
      throw ArgumentError.value(
        result.fixtureId,
        'fixtureResult',
        'hasil untuk fixture tidak dikenal',
      );
    }
    if (!resultIds.add(result.fixtureId)) {
      throw ArgumentError.value(
        result.fixtureId,
        'fixtureResult',
        'hasil fixture dobel',
      );
    }
    if (!_hashPattern.hasMatch(result.actualStructureHash) ||
        result.actualBytes < 0 ||
        result.actualFieldCount < 0) {
      throw ArgumentError('hasil fixture tidak valid');
    }
    if (result.checkedAt.isAfter(now.add(providerSelfHealClockSkew)) ||
        now.difference(result.checkedAt) >
            providerSelfHealSignalMaxAge) {
      continue;
    }
    freshResultIds.add(result.fixtureId);
    if (result.actualStructureHash != fixture.structureHash ||
        (fixture.expectedFieldCount > 0 &&
            result.actualFieldCount != fixture.expectedFieldCount)) {
      drifted.add(fixture.id);
    }
    if (result.actualBytes > fixture.maxBytes) oversize = true;
  }
  final missingFixtureResult =
      fixtures.isNotEmpty && freshResultIds.length < fixtures.length;
  if (drifted.isNotEmpty) {
    reasons.add(ProviderHealReason.fixtureStructureDrift);
  }
  if (oversize) reasons.add(ProviderHealReason.fixtureOversize);
  if (missingFixtureResult) {
    reasons.add(ProviderHealReason.fixtureMissingResult);
  }

  // 5. Status dari sinyal terbaru + rentetan kegagalan beruntun.
  var status = ProviderHealthStatus.unknown;
  var definitiveStreak = 0;
  var transientStreak = 0;
  var sawRateLimited = false;
  var sawBlocked = false;
  var hostMigrated = false;
  final conflictingLatest = fresh.length > 1 &&
      fresh.any(
        (signal) =>
            signal.observedAt == fresh.first.observedAt &&
            signal.succeeded != fresh.first.succeeded,
      );
  if (conflictingLatest) {
    // Sukses+gagal pada cap waktu sama: urutan tidak bisa dipercaya.
    status = ProviderHealthStatus.degraded;
    reasons.add(ProviderHealReason.conflictingSignals);
  } else if (fresh.isEmpty) {
    reasons.add(
      sawStale
          ? ProviderHealReason.staleSignalOnly
          : ProviderHealReason.noFreshSignal,
    );
  } else if (fresh.first.succeeded) {
    status = ProviderHealthStatus.healthy;
    reasons.add(ProviderHealReason.healthyLatestSignal);
  } else {
    for (final signal in fresh) {
      if (signal.succeeded) break;
      switch (signal.failureKind) {
        case ProviderFailureKind.rateLimited:
          sawRateLimited = true;
        case ProviderFailureKind.blocked:
          sawBlocked = true;
        case ProviderFailureKind.hostMigrated:
          hostMigrated = true;
          definitiveStreak++;
        default:
          if (_isDefinitive(signal.failureKind)) definitiveStreak++;
          if (_isTransient(signal.failureKind)) transientStreak++;
      }
    }
    if (sawRateLimited) reasons.add(ProviderHealReason.rateLimited);
    if (sawBlocked) reasons.add(ProviderHealReason.blockedBySite);
    if (hostMigrated) reasons.add(ProviderHealReason.hostMigrated);
    if (definitiveStreak >= 3) {
      status = ProviderHealthStatus.broken;
      reasons.add(ProviderHealReason.repeatedDefinitiveFailure);
    } else if (definitiveStreak >= 1 ||
        sawRateLimited ||
        sawBlocked ||
        transientStreak >= 3) {
      status = ProviderHealthStatus.degraded;
      if (transientStreak > 0 && definitiveStreak == 0) {
        reasons.add(ProviderHealReason.transientFailure);
      }
    } else {
      // 1-2 kegagalan transien: belum terbukti apa-apa. Jujur unknown.
      status = ProviderHealthStatus.unknown;
      reasons.add(ProviderHealReason.transientFailure);
    }
  }

  // Fixture drift menaikkan healthy/unknown jadi degraded, dan
  // menguatkan degraded definitif jadi broken. Drift sendiri tidak
  // pernah langsung broken: situs bisa berubah sah.
  if (drifted.isNotEmpty || oversize) {
    if (status == ProviderHealthStatus.healthy ||
        status == ProviderHealthStatus.unknown) {
      status = ProviderHealthStatus.degraded;
      reasons.remove(ProviderHealReason.healthyLatestSignal);
    } else if (status == ProviderHealthStatus.degraded &&
        definitiveStreak >= 1 &&
        drifted.isNotEmpty) {
      status = ProviderHealthStatus.broken;
    }
  }

  // 6. Keputusan. Komunitas tidak pernah otomatis.
  final isCommunity = identity.origin == ProviderOrigin.community;
  if (isCommunity) {
    reasons.add(ProviderHealReason.communityManualOnly);
  }

  ProviderHealDecision decision;
  ProviderVersionBumpProposal? proposal;
  var automaticAllowed = false;
  var requiresUserAction = false;

  final healable = status == ProviderHealthStatus.broken ||
      (status == ProviderHealthStatus.degraded &&
          (definitiveStreak >= 1 || drifted.isNotEmpty || oversize) &&
          !sawRateLimited &&
          !sawBlocked);
  // 429/403 tidak disembuhkan bump versi: pantau, jangan retry storm.
  final monitorOnly = status == ProviderHealthStatus.degraded &&
      (sawRateLimited || sawBlocked) &&
      definitiveStreak == 0;

  if (status == ProviderHealthStatus.healthy) {
    decision = ProviderHealDecision.noAction;
  } else if (status == ProviderHealthStatus.unknown) {
    decision = ProviderHealDecision.monitor;
  } else if (monitorOnly) {
    decision = ProviderHealDecision.monitor;
  } else if (isCommunity) {
    decision = ProviderHealDecision.manualCommunityReview;
    requiresUserAction = true;
  } else if (healable &&
      healAttemptsInWindow >= providerSelfHealMaxHealAttemptsPerWindow) {
    decision = ProviderHealDecision.quarantineProvider;
    reasons.add(ProviderHealReason.healBudgetExhausted);
    requiresUserAction = true;
  } else if (healable) {
    final version = _parseSemver(identity.currentVersion)!;
    final kind = hostMigrated
        ? ProviderVersionBumpKind.minor
        : ProviderVersionBumpKind.patch;
    final toVersion = kind == ProviderVersionBumpKind.minor
        ? '${version.major}.${version.minor + 1}.0'
        : '${version.major}.${version.minor}.${version.patch + 1}';
    proposal = ProviderVersionBumpProposal(
      fromVersion: identity.currentVersion.trim(),
      toVersion: toVersion,
      kind: kind,
    );
    decision = ProviderHealDecision.proposeVersionBump;
    automaticAllowed = true;
  } else {
    decision = ProviderHealDecision.manualReview;
    requiresUserAction = true;
  }

  return ProviderSelfHealPlan(
    status: status,
    decision: decision,
    reasons: List.unmodifiable(reasons),
    automaticAllowed: automaticAllowed,
    requiresUserAction: requiresUserAction,
    proposal: proposal,
    driftedFixtureIds: List.unmodifiable(drifted),
  );
}
