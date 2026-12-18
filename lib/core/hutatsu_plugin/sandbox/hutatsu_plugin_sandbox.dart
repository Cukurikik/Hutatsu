/// Sandbox deklaratif ekstensi/plugin terkelola
/// (tahap 4.1).
///
/// Batas keras tahap ini, disengaja dan jujur:
/// - kode pihak ketiga arbitrer TIDAK dijalankan dalam
///   bentuk apa pun: tidak ada JS/Dart/native/DEX/QuickJS,
///   tidak ada eval, tidak ada akses file, dan tidak ada
///   jaringan langsung dari ekstensi;
/// - yang dibuka hanya sesi atas entry deklaratif yang
///   hash-nya cocok persis pin `entrySha256` sebelum
///   entry ditafsirkan (lewat seam deklaratif install
///   manager, fase load), runtime wajib persis
///   `declarative`, identitas entry sama persis manifest,
///   dan hooks ⊆ kemampuan manifest;
/// - identitas belum termuat / Kids / incognito / NSFW
///   tanpa toggle 18+ menolak sebelum entry ditafsirkan,
///   dan konteks segar diperiksa ulang pada setiap
///   invokasi (profil bisa berubah sesudah sesi dibuka);
/// - hasil invokasi hanya rencana immutable untuk host:
///   hook terdaftar + parameter datar tersanitasi +
///   rencana fetch GET ter-proxy (host persis host entry/
///   artefak manifest, HTTPS kanonik, tanpa query/path
///   kredensial, tanpa header kredensial, cap respons
///   dan timeout) yang dieksekusi host sendiri, bukan
///   ekstensi;
/// - tanpa kredensial: field/kunci/parameter/query
///   kredensial ditolak, parameter kontrol host
///   (url/host/header/method/script/code/path/file)
///   ditolak supaya rencana tidak bisa dibelokkan;
/// - budget invokasi sesi terbatas dan sesi bisa
///   ditutup (registrasi reversibel); kuota runtime
///   lintas sesi/rate-limit/circuit breaker adalah
///   wilayah tahap 3.3, bukan modul ini.
///
/// Provenance official/community tetap klaim pemanggil
/// (caveat fondasi); sandbox tidak memberi kelonggaran
/// untuk official dan tidak membuktikan pembuat entry —
/// pin mendeteksi perubahan terhadap yang disetujui.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_execution.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';
import '../install/hutatsu_plugin_install_manager.dart';

/// Budget invokasi maksimum satu sesi sandbox.
const int hutatsuPluginSandboxMaxInvocations = 256;

/// Parameter datar maksimum per invokasi.
const int hutatsuPluginSandboxMaxParameters = 16;

/// Panjang maksimum nilai parameter string.
const int hutatsuPluginSandboxMaxParameterValueLength = 512;

/// Total byte UTF-8 parameter maksimum per invokasi.
const int hutatsuPluginSandboxMaxParameterBytes = 4096;

/// Cap respons fetch ter-proxy yang direncanakan host.
const int hutatsuPluginSandboxFetchMaxResponseBytes =
    2 * 1024 * 1024;

/// Timeout fetch ter-proxy yang direncanakan host.
const int hutatsuPluginSandboxFetchTimeoutMs = 10000;

enum HutatsuPluginSandboxOpenDecision {
  opened,
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  manifestInvalid,
  appVersionTooOld,
  notEnabledForProfile,
  budgetInvalid,
  entryHashMismatch,
  entryInvalid,
  runtimeNotDeclarative,
  identityMismatch,
  hooksNotSubset,
  credentialField,
  duplicateKey,
  sensitiveHookNotApproved,
}

enum HutatsuPluginSandboxInvokeDecision {
  allowed,
  sessionClosed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  hookNotDeclared,
  sensitiveHookNotApproved,
  parametersInvalid,
  credentialParameter,
  fetchNotAllowed,
  fetchUrlRejected,
  budgetExhausted,
}

class HutatsuPluginSandboxOpenResult {
  const HutatsuPluginSandboxOpenResult(
    this.decision, {
    this.session,
  });

  final HutatsuPluginSandboxOpenDecision decision;
  final HutatsuPluginSandboxSession? session;
  bool get isOpened =>
      decision == HutatsuPluginSandboxOpenDecision.opened &&
      session != null;
}

/// Rencana fetch ter-proxy untuk host. Ekstensi tidak
/// pernah menyentuh jaringan: host yang memutuskan
/// menjalankan GET ini dengan cap di bawah, tanpa
/// header kredensial apa pun.
class HutatsuPluginSandboxFetchPlan {
  const HutatsuPluginSandboxFetchPlan({
    required this.url,
    required this.host,
  });

  /// URL HTTPS kanonik, host persis allowlist manifest.
  final String url;
  final String host;

  /// Metode selalu GET; tidak ada jalur POST/upload.
  String get method => 'GET';
  int get maxResponseBytes =>
      hutatsuPluginSandboxFetchMaxResponseBytes;
  int get timeoutMs => hutatsuPluginSandboxFetchTimeoutMs;

  /// Rencana tidak membawa header apa pun, apalagi
  /// kredensial; host tidak boleh menambahkannya atas
  /// nama ekstensi.
  Map<String, String> get headers => const {};
}

/// Rencana deklaratif immutable hasil invokasi sandbox.
/// Host menafsirkan rencana ini; tidak ada kode
/// ekstensi yang berjalan untuk menghasilkannya.
class HutatsuPluginSandboxPlan {
  HutatsuPluginSandboxPlan({
    required this.hook,
    required Map<String, Object?> parameters,
    required this.fetch,
    required this.storageAllowed,
    required this.remainingInvocations,
  }) : parameters = Map<String, Object?>.unmodifiable(
         parameters,
       );

  final HutatsuPluginCapability hook;

  /// Parameter datar tersanitasi (string/int/bool),
  /// salinan tak bisa diubah dari masukan pemanggil.
  final Map<String, Object?> parameters;
  final HutatsuPluginSandboxFetchPlan? fetch;

  /// True hanya bila entry mendeklarasikan ownStorage;
  /// akses penyimpanan nyata tetap lewat data store
  /// terisolasi lifecycle, bukan dari sandbox.
  final bool storageAllowed;
  final int remainingInvocations;
}

class HutatsuPluginSandboxInvokeResult {
  const HutatsuPluginSandboxInvokeResult(
    this.decision, {
    this.plan,
  });

  final HutatsuPluginSandboxInvokeDecision decision;
  final HutatsuPluginSandboxPlan? plan;
  bool get isAllowed =>
      decision == HutatsuPluginSandboxInvokeDecision.allowed &&
      plan != null;
}

final RegExp _parameterKeyPattern = RegExp(
  r'^[A-Za-z][A-Za-z0-9_]{0,63}$',
);

bool _hasForbiddenText(String value) {
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    // Lone surrogate: pasangan sah (emoji) boleh,
    // surrogate yatim ditolak fail-closed.
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xdc00 ||
          units[i + 1] > 0xdfff) {
        return true;
      }
      i++;
      continue;
    }
    if (unit >= 0xdc00 && unit <= 0xdfff) return true;
    if (unit < 0x20 || unit == 0x7f) return true;
    // Bidi override/isolate + zero-width: teks parameter
    // tidak boleh menyamar di UI/log host.
    if ((unit >= 0x202a && unit <= 0x202e) ||
        (unit >= 0x2066 && unit <= 0x2069) ||
        unit == 0x200b ||
        unit == 0x200c ||
        unit == 0x200d ||
        unit == 0xfeff) {
      return true;
    }
  }
  return false;
}

/// Sesi sandbox deklaratif satu ekstensi terpasang.
/// Dibuka hanya lewat [HutatsuPluginSandbox.open];
/// ditutup eksplisit dengan [close] (reversibel).
class HutatsuPluginSandboxSession {
  HutatsuPluginSandboxSession._({
    required this.manifest,
    required this.entrySha256,
    required Set<HutatsuPluginCapability> hooks,
    required Map<String, bool> provides,
    required Set<String> allowedFetchHosts,
    required int invocationBudget,
  }) : hooks = Set<HutatsuPluginCapability>.unmodifiable(
         hooks,
       ),
       provides = Map<String, bool>.unmodifiable(provides),
       allowedFetchHosts = Set<String>.unmodifiable(
         allowedFetchHosts,
       ),
       _remainingInvocations = invocationBudget;

  final HutatsuPluginManifest manifest;

  /// Pin entry yang terverifikasi saat sesi dibuka.
  final String entrySha256;
  final Set<HutatsuPluginCapability> hooks;
  final Map<String, bool> provides;

  /// Host fetch ter-proxy yang sah: persis host entry
  /// dan artefak manifest kanonik, tanpa subdomain
  /// tambahan dan tanpa host dari parameter.
  final Set<String> allowedFetchHosts;

  int _remainingInvocations;
  bool _closed = false;

  String get pluginId => manifest.id;
  bool get isClosed => _closed;
  int get remainingInvocations => _remainingInvocations;

  /// Fail-closed: sesi tertutup tidak mengizinkan hook
  /// apa pun, hook wajib di entry DAN kemampuan
  /// manifest.
  bool allowsHook(HutatsuPluginCapability hook) =>
      !_closed &&
      hooks.contains(hook) &&
      manifest.capabilities.contains(hook);

  /// Menutup sesi; invokasi sesudahnya selalu ditolak.
  /// Idempoten.
  void close() {
    _closed = true;
  }

  HutatsuPluginSandboxInvokeResult invoke({
    required HutatsuPluginGateContext context,
    required HutatsuPluginCapability hook,
    Map<String, Object?> parameters = const {},
    String? fetchUrl,
  }) {
    HutatsuPluginSandboxInvokeResult reject(
      HutatsuPluginSandboxInvokeDecision decision,
    ) => HutatsuPluginSandboxInvokeResult(decision);

    if (_closed) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.sessionClosed,
      );
    }
    // Konteks segar setiap invokasi, sebelum parameter
    // atau URL apa pun dipakai.
    if (!context.identityLoaded) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.identityNotLoaded,
      );
    }
    if (context.isKids) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.kidsProfile,
      );
    }
    if (context.isIncognito) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.incognito,
      );
    }
    if (manifest.nsfw && !context.adultToggle18) {
      return reject(
        HutatsuPluginSandboxInvokeDecision
            .nsfwNeedsAdultToggle,
      );
    }
    if (!allowsHook(hook)) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.hookNotDeclared,
      );
    }
    if (hook.isSensitive &&
        !context.approvedCapabilities.contains(hook)) {
      return reject(
        HutatsuPluginSandboxInvokeDecision
            .sensitiveHookNotApproved,
      );
    }
    // Percobaan yang lolos gate konteks+hook menghabiskan
    // budget, termasuk yang gagal validasi di bawah,
    // supaya loop fuzz parameter/URL terbatas.
    if (_remainingInvocations <= 0) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.budgetExhausted,
      );
    }
    _remainingInvocations--;

    if (parameters.length >
        hutatsuPluginSandboxMaxParameters) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.parametersInvalid,
      );
    }
    var parameterBytes = 0;
    for (final entry in parameters.entries) {
      final key = entry.key;
      if (hutatsuPluginIsCredentialName(key)) {
        return reject(
          HutatsuPluginSandboxInvokeDecision
              .credentialParameter,
        );
      }
      if (!_parameterKeyPattern.hasMatch(key) ||
          hutatsuPluginIsHostControlName(key)) {
        return reject(
          HutatsuPluginSandboxInvokeDecision
              .parametersInvalid,
        );
      }
      final value = entry.value;
      if (value is String) {
        if (value.length >
                hutatsuPluginSandboxMaxParameterValueLength ||
            _hasForbiddenText(value)) {
          return reject(
            HutatsuPluginSandboxInvokeDecision
                .parametersInvalid,
          );
        }
        parameterBytes += utf8.encode(key).length +
            utf8.encode(value).length;
      } else if (value is int || value is bool) {
        parameterBytes += utf8.encode(key).length + 8;
      } else {
        // Tanpa map/list bersarang, tanpa double/NaN,
        // tanpa objek host: parameter datar saja.
        return reject(
          HutatsuPluginSandboxInvokeDecision
              .parametersInvalid,
        );
      }
      if (parameterBytes >
          hutatsuPluginSandboxMaxParameterBytes) {
        return reject(
          HutatsuPluginSandboxInvokeDecision
              .parametersInvalid,
        );
      }
    }

    HutatsuPluginSandboxFetchPlan? fetchPlan;
    if (hook == HutatsuPluginCapability.networkFetch &&
        fetchUrl == null) {
      return reject(
        HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
      );
    }
    if (fetchUrl != null) {
      if (!allowsHook(HutatsuPluginCapability.networkFetch) ||
          !context.approvedCapabilities.contains(
            HutatsuPluginCapability.networkFetch,
          )) {
        return reject(
          HutatsuPluginSandboxInvokeDecision.fetchNotAllowed,
        );
      }
      // Query non-kredensial boleh (pencarian), query/
      // path kredensial, user-info, host privat, dan
      // blacklist ditolak classifier fondasi.
      final canonical = hutatsuPluginCanonicalHttpsUrl(
        fetchUrl,
        role: HutatsuPluginUrlRole.homepage,
      );
      if (canonical == null) {
        return reject(
          HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
        );
      }
      final parsedCanonical = Uri.parse(canonical);
      // Query fetch tidak boleh membawa kunci redirect/
      // kontrol host (next/return/goto/continue/url/
      // callback/...): endpoint allowlist yang menghormati
      // parameter semacam itu bisa membelokkan GET host
      // ke tujuan lain (open-redirect/SSRF lewat host sah).
      const redirectQueryNames = {
        'next',
        'return',
        'goto',
        'continue',
        'back',
        'success',
        'cancel',
        'location',
        'link',
      };
      for (final key in parsedCanonical.queryParametersAll.keys) {
        final keyTokens = key
            .replaceAllMapped(
              RegExp(r'([a-z0-9])([A-Z])'),
              (m) => '${m[1]} ${m[2]}',
            )
            .toLowerCase()
            .split(RegExp(r'[^a-z0-9]+'));
        if (hutatsuPluginIsHostControlName(key) ||
            keyTokens.any(redirectQueryNames.contains)) {
          return reject(
            HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
          );
        }
      }
      final host = parsedCanonical.host;
      // Port eksplisit non-443 pada host allowlist bisa
      // menunjuk layanan lain di host yang sama: tolak.
      if (!allowedFetchHosts.contains(host) ||
          (parsedCanonical.hasPort &&
              parsedCanonical.port != 443)) {
        return reject(
          HutatsuPluginSandboxInvokeDecision.fetchUrlRejected,
        );
      }
      fetchPlan = HutatsuPluginSandboxFetchPlan(
        url: canonical,
        host: host,
      );
    }

    return HutatsuPluginSandboxInvokeResult(
      HutatsuPluginSandboxInvokeDecision.allowed,
      plan: HutatsuPluginSandboxPlan(
        hook: hook,
        parameters: parameters,
        fetch: fetchPlan,
        storageAllowed: allowsHook(
          HutatsuPluginCapability.ownStorage,
        ),
        remainingInvocations: _remainingInvocations,
      ),
    );
  }
}

/// Pintu membuka sesi sandbox deklaratif.
abstract final class HutatsuPluginSandbox {
  static HutatsuPluginSandboxOpenResult open({
    required HutatsuPluginGateContext context,
    required HutatsuPluginManifest manifest,
    required List<int> entryBytes,
    required String entrySha256,
    required bool enabledForProfile,
    int invocationBudget =
        hutatsuPluginSandboxMaxInvocations,
  }) {
    HutatsuPluginSandboxOpenResult reject(
      HutatsuPluginSandboxOpenDecision decision,
    ) => HutatsuPluginSandboxOpenResult(decision);

    // Gate konteks sebelum entry ditafsirkan sama sekali.
    if (!context.identityLoaded) {
      return reject(
        HutatsuPluginSandboxOpenDecision.identityNotLoaded,
      );
    }
    if (context.isKids) {
      return reject(
        HutatsuPluginSandboxOpenDecision.kidsProfile,
      );
    }
    if (context.isIncognito) {
      return reject(
        HutatsuPluginSandboxOpenDecision.incognito,
      );
    }
    if (manifest.nsfw && !context.adultToggle18) {
      return reject(
        HutatsuPluginSandboxOpenDecision
            .nsfwNeedsAdultToggle,
      );
    }
    if (hutatsuPluginValidateManifestStructure(manifest) !=
            null ||
        !hutatsuPluginIsSha256(manifest.sha256)) {
      return reject(
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
    }
    final versionCompare = hutatsuPluginCompareSemver(
      context.currentAppVersion,
      manifest.minAppVersion,
    );
    if (versionCompare == null) {
      return reject(
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
    }
    if (versionCompare < 0) {
      return reject(
        HutatsuPluginSandboxOpenDecision.appVersionTooOld,
      );
    }
    // Host fetch hanya dari URL manifest kanonik persis;
    // manifest manual dengan URL non-kanonik/blacklist
    // tidak membuka sesi.
    final entryCanonical = hutatsuPluginCanonicalHttpsUrl(
      manifest.entryUrl,
    );
    final artifactCanonical = hutatsuPluginCanonicalHttpsUrl(
      manifest.artifactUrl,
    );
    if (entryCanonical == null ||
        entryCanonical != manifest.entryUrl ||
        artifactCanonical == null ||
        artifactCanonical != manifest.artifactUrl) {
      return reject(
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
    }
    // Port eksplisit non-443 pada URL manifest menunjuk
    // layanan lain di host yang sama; allowlist fetch
    // hanya host, jadi sesi tidak dibuka sama sekali
    // (konsisten penolakan port fetch saat invokasi).
    for (final canonical in [entryCanonical, artifactCanonical]) {
      final parsed = Uri.parse(canonical);
      if (parsed.hasPort && parsed.port != 443) {
        return reject(
          HutatsuPluginSandboxOpenDecision.manifestInvalid,
        );
      }
    }
    // Homepage manifest manual tidak melewati parser:
    // wajib kanonik persis peran homepage (blacklist,
    // host privat/loopback, query kredensial ditolak)
    // supaya sesi tidak membawa tautan tampil berbahaya
    // ke host/UI.
    final homepage = manifest.homepageUrl;
    if (homepage != null &&
        hutatsuPluginCanonicalHttpsUrl(
              homepage,
              role: HutatsuPluginUrlRole.homepage,
            ) !=
            homepage) {
      return reject(
        HutatsuPluginSandboxOpenDecision.manifestInvalid,
      );
    }
    if (!enabledForProfile) {
      return reject(
        HutatsuPluginSandboxOpenDecision
            .notEnabledForProfile,
      );
    }
    if (invocationBudget < 1 ||
        invocationBudget >
            hutatsuPluginSandboxMaxInvocations) {
      return reject(
        HutatsuPluginSandboxOpenDecision.budgetInvalid,
      );
    }

    // Seam deklaratif fase load: hash entry terhadap pin
    // diverifikasi sebelum parse, runtime deklaratif
    // persis, identitas entry = manifest, hooks subset,
    // field tertutup, duplikat/kredensial ditolak.
    final seam = hutatsuPluginDeclarativeInstallSeam(
      HutatsuPluginSeamRequest(
        context: context,
        manifest: manifest,
        entryBytes: entryBytes,
        entrySha256: entrySha256,
        phase: HutatsuPluginExecutionPhase.load,
        enabledForProfile: enabledForProfile,
      ),
    );
    if (!seam.isAllowed) {
      return reject(switch (seam.decision) {
        HutatsuPluginSeamDecision.entryHashMismatch =>
          HutatsuPluginSandboxOpenDecision.entryHashMismatch,
        HutatsuPluginSeamDecision.runtimeNotDeclarative =>
          HutatsuPluginSandboxOpenDecision
              .runtimeNotDeclarative,
        HutatsuPluginSeamDecision.identityMismatch =>
          HutatsuPluginSandboxOpenDecision.identityMismatch,
        HutatsuPluginSeamDecision.hooksNotSubset =>
          HutatsuPluginSandboxOpenDecision.hooksNotSubset,
        HutatsuPluginSeamDecision.credentialField =>
          HutatsuPluginSandboxOpenDecision.credentialField,
        HutatsuPluginSeamDecision.duplicateKey =>
          HutatsuPluginSandboxOpenDecision.duplicateKey,
        _ => HutatsuPluginSandboxOpenDecision.entryInvalid,
      });
    }
    for (final hook in seam.hooks) {
      if (hook.isSensitive &&
          !context.approvedCapabilities.contains(hook)) {
        return reject(
          HutatsuPluginSandboxOpenDecision
              .sensitiveHookNotApproved,
        );
      }
    }

    // Entry sudah terverifikasi hash + seam; parse ulang
    // hanya untuk membaca provides boolean. Kegagalan
    // apa pun di sini tetap fail-closed.
    final provides = <String, bool>{};
    try {
      final decoded = jsonDecode(utf8.decode(entryBytes));
      if (decoded is! Map<String, dynamic>) {
        return reject(
          HutatsuPluginSandboxOpenDecision.entryInvalid,
        );
      }
      final rawProvides = decoded['provides'];
      if (rawProvides != null) {
        if (rawProvides is! Map<String, dynamic>) {
          return reject(
            HutatsuPluginSandboxOpenDecision.entryInvalid,
          );
        }
        for (final entry in rawProvides.entries) {
          final value = entry.value;
          if (value is! bool ||
              hutatsuPluginIsHostControlName(entry.key)) {
            return reject(
              HutatsuPluginSandboxOpenDecision.entryInvalid,
            );
          }
          provides[entry.key] = value;
        }
      }
    } on FormatException {
      return reject(
        HutatsuPluginSandboxOpenDecision.entryInvalid,
      );
    }

    return HutatsuPluginSandboxOpenResult(
      HutatsuPluginSandboxOpenDecision.opened,
      session: HutatsuPluginSandboxSession._(
        manifest: manifest,
        entrySha256: entrySha256,
        hooks: seam.hooks,
        provides: provides,
        allowedFetchHosts: {
          Uri.parse(entryCanonical).host,
          Uri.parse(artifactCanonical).host,
        },
        invocationBudget: invocationBudget,
      ),
    );
  }
}
