/// Fondasi kontrak platform-channel loader DEX (PubDev ronde 16).
///
/// Hari ini channel `hutatsu/ext_dex` stringly-typed di dua sisi:
/// Dart mengirim map mentah `loadDex`/`apkTrustInfo`, Kotlin membaca
/// argumen dengan cek blank saja. Pigeon (pin kandidat exact 30.0.5,
/// dev dependency) akan men-generate API bertipe, tetapi paket itu
/// belum terbukti resolve offline di baseline Flutter 3.44.7 dan
/// codegen dua sisi belum ditinjau — jadi ronde ini TIDAK menambah
/// dependency dan TIDAK mengubah channel/native/UI yang berjalan.
/// Yang dibangun hanya kebijakan murni yang wajib dipenuhi kontrak
/// hasil generate nanti, fail-closed:
///
/// - metode tertutup persis dua yang ada; nama wire lain ditolak,
///   bukan diteruskan ke native;
/// - handshake versi protokol: peer lebih tua dari minimum atau
///   lebih baru dari yang dikenal ditolak (downgrade/upgrade liar
///   tidak diam-diam diterima);
/// - argumen tervalidasi bentuknya sebelum menyeberang: identity
///   pola tertutup, path absolut di bawah root internal yang
///   dinyatakan pemanggil tanpa segmen `..`, className FQCN sah
///   atau null, ekstensi berkas sesuai metode;
/// - kode error tertutup persis yang native keluarkan hari ini,
///   pesan error tidak boleh memuat path/hash/identity;
/// - gerbang adopsi pigeon tertutup bawaan sampai pin exact sama
///   di dua sisi, resolve terbukti, dan diff codegen ditinjau.
library;

enum DexChannelMethod {
  loadDex('loadDex'),
  apkTrustInfo('apkTrustInfo');

  const DexChannelMethod(this.wireName);
  final String wireName;

  static DexChannelMethod? fromWire(Object? value) {
    for (final method in values) {
      if (method.wireName == value) return method;
    }
    return null;
  }
}

enum DexChannelErrorCode {
  badArgs('bad_args'),
  dexLoadFailed('dex_load_failed'),
  notImplemented('not_implemented');

  const DexChannelErrorCode(this.wireName);
  final String wireName;

  static DexChannelErrorCode? fromWire(Object? value) {
    for (final code in values) {
      if (code.wireName == value) return code;
    }
    return null;
  }
}

enum DexChannelReject {
  unknownMethod,
  protocolTooOld,
  protocolTooNew,
  badIdentity,
  pathNotAbsolute,
  pathEscapesRoot,
  pathWrongExtension,
  badClassName,
  unexpectedArgument,
  errorMessageLeaks,
  pigeonGateClosed,
}

/// Versi protokol kontrak. Naik hanya bersama perubahan bentuk
/// argumen/hasil; peer wajib menyatakan versinya saat handshake.
abstract final class DexChannelProtocol {
  static const int current = 1;
  static const int minimumPeer = 1;

  /// Null = boleh bicara; selain itu alasan penolakan tertutup.
  static DexChannelReject? negotiate(int peerVersion) {
    if (peerVersion < minimumPeer) return DexChannelReject.protocolTooOld;
    if (peerVersion > current) return DexChannelReject.protocolTooNew;
    return null;
  }
}

final RegExp _identityPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{1,127}$');
final RegExp _classNamePattern = RegExp(
  r'^[A-Za-z_$][A-Za-z0-9_$]*(\.[A-Za-z_$][A-Za-z0-9_$]*)+$',
);

bool _isUnderRoot(String path, String root) {
  if (!path.startsWith('/') || !root.startsWith('/')) return false;
  final cleanRoot = root.endsWith('/') ? root.substring(0, root.length - 1) : root;
  if (cleanRoot.isEmpty) return false;
  final segments = path.split('/');
  if (segments.contains('..') || segments.contains('.')) return false;
  return path.startsWith('$cleanRoot/');
}

/// Validasi satu panggilan sebelum menyeberang ke native.
/// [allowedRoot] root internal aplikasi yang dinyatakan pemanggil
/// (mis. direktori paket ekstensi); path di luar itu ditolak walau
/// bentuknya rapi. Argumen tak dikenal ditolak, bukan diabaikan,
/// supaya typo kunci tidak berubah jadi default diam-diam.
DexChannelReject? validateDexChannelCall({
  required Object? methodWire,
  required Map<String, Object?> arguments,
  required String allowedRoot,
}) {
  final method = DexChannelMethod.fromWire(methodWire);
  if (method == null) return DexChannelReject.unknownMethod;

  final allowedKeys = switch (method) {
    DexChannelMethod.loadDex => const {'identity', 'path', 'className'},
    DexChannelMethod.apkTrustInfo => const {'path'},
  };
  for (final key in arguments.keys) {
    if (!allowedKeys.contains(key)) {
      return DexChannelReject.unexpectedArgument;
    }
  }

  final path = arguments['path'];
  if (path is! String || !path.startsWith('/')) {
    return DexChannelReject.pathNotAbsolute;
  }
  if (!_isUnderRoot(path, allowedRoot)) {
    return DexChannelReject.pathEscapesRoot;
  }
  final lower = path.toLowerCase();
  final extensionOk = switch (method) {
    DexChannelMethod.loadDex =>
      lower.endsWith('.dex') || lower.endsWith('.apk') || lower.endsWith('.jar'),
    DexChannelMethod.apkTrustInfo => lower.endsWith('.apk'),
  };
  if (!extensionOk) return DexChannelReject.pathWrongExtension;

  if (method == DexChannelMethod.loadDex) {
    final identity = arguments['identity'];
    if (identity is! String || !_identityPattern.hasMatch(identity)) {
      return DexChannelReject.badIdentity;
    }
    final className = arguments['className'];
    if (className != null &&
        (className is! String || !_classNamePattern.hasMatch(className))) {
      return DexChannelReject.badClassName;
    }
  }
  return null;
}

/// Pesan error native tidak boleh membawa path, hash, atau identity
/// menyeberang balik (aturan yang sudah dipegang bridge Kotlin).
DexChannelReject? validateDexChannelErrorMessage({
  required Object? codeWire,
  required String message,
  required Iterable<String> sensitiveValues,
}) {
  if (DexChannelErrorCode.fromWire(codeWire) == null) {
    return DexChannelReject.unknownMethod;
  }
  for (final value in sensitiveValues) {
    if (value.isNotEmpty && message.contains(value)) {
      return DexChannelReject.errorMessageLeaks;
    }
  }
  if (message.contains('/') || message.contains(r'\')) {
    return DexChannelReject.errorMessageLeaks;
  }
  return null;
}

/// Gerbang adopsi pigeon: tertutup bawaan. Terbuka hanya bila pin
/// exact sama di sisi Dart dan Kotlin, resolve di baseline terbukti,
/// codegen ditinjau, dan hasil generate tidak diekspos sebagai API
/// publik plugin/ekstensi. Tanpa itu kontrak manual tetap berlaku.
class PigeonAdoptionGate {
  const PigeonAdoptionGate({
    this.dartPin,
    this.kotlinPin,
    this.resolveProvenOnBaseline = false,
    this.codegenDiffReviewed = false,
    this.generatedExposedAsPluginApi = false,
  });

  static const String candidatePin = '30.0.5';

  final String? dartPin;
  final String? kotlinPin;
  final bool resolveProvenOnBaseline;
  final bool codegenDiffReviewed;
  final bool generatedExposedAsPluginApi;

  DexChannelReject? get verdict {
    if (dartPin != candidatePin || kotlinPin != candidatePin) {
      return DexChannelReject.pigeonGateClosed;
    }
    if (!resolveProvenOnBaseline || !codegenDiffReviewed) {
      return DexChannelReject.pigeonGateClosed;
    }
    if (generatedExposedAsPluginApi) {
      return DexChannelReject.pigeonGateClosed;
    }
    return null;
  }

  bool get isOpen => verdict == null;
}
