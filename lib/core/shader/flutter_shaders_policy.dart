/// Fondasi kebijakan adopsi `flutter_shaders` (PubDev ronde 23).
///
/// Hari ini Hutatsu belum memakai `flutter_shaders` (pin kandidat
/// 0.1.5, flutter.dev) dan belum mendaftarkan aset fragment
/// shader apa pun di pubspec. Shader yang sudah hidup adalah
/// wilayah lain: preset Anime4K `.glsl` untuk mpv di player
/// (diunduh on demand, dijalankan renderer video) — bukan
/// FragmentProgram UI dan tidak boleh dicampur/diganti ronde ini.
/// Efek hero/transisi existing digambar widget biasa (gradient,
/// blur, fade) dan sebagian sudah menghormati
/// `MediaQuery.disableAnimationsOf` (mis. tepi banner unggulan).
///
/// `flutter_shaders` memberi `ShaderBuilder`/`AnimatedSampler`
/// di atas `FragmentProgram.fromAsset`: aset `.frag` dibundel
/// aplikasi, dikompilasi GPU saat runtime, dan bisa gagal
/// dimuat/dikompilasi di perangkat lemah. Karena itu adopsi
/// nanti wajib fail-closed ke tampilan statis existing — shader
/// adalah hiasan, tidak pernah syarat konten terlihat.
///
/// Ronde ini TIDAK menambah dependency, TIDAK mendaftarkan aset
/// shader, dan TIDAK mengubah hero/transisi yang berjalan. Yang
/// dibangun hanya kebijakan murni yang wajib dipenuhi adopsi
/// nanti:
///
/// - registry efek tertutup (backdrop hero, dissolve transisi,
///   shimmer poster) dengan path aset deterministik sendiri;
///   shader dari pengguna/ekstensi/server ditolak — kode GPU
///   arbitrer tidak pernah dimuat, dan `.glsl` mpv existing
///   tidak boleh dipakai ulang sebagai aset UI;
/// - fallback wajib per efek: muat/kompilasi gagal, perangkat
///   lemah, atau konteks tidak layak = widget statis existing,
///   bukan layar kosong/hitam, tanpa retry tanpa batas;
/// - reduced motion/a11y: animasi dimatikan sistem = efek
///   beranimasi turun ke fallback statis; efek tidak boleh
///   menjadi satu-satunya penanda status/fokus;
/// - konten sensitif yang sedang diburamkan/digating tidak
///   boleh disampling shader dalam bentuk aslinya — efek tidak
///   boleh membuka blur yang disengaja;
/// - anggaran: durasi transisi terbatas, loop ambient hanya
///   saat terlihat dan aplikasi foreground, skala resolusi
///   sampler dibatasi supaya GPU kelas bawah tidak jebol;
/// - uniform allowlist (waktu/progres/resolusi/tint tema)
///   saja; judul/URL/token/identitas tidak masuk uniform/log;
/// - gerbang adopsi tertutup bawaan sampai pin exact 0.1.5
///   terbukti resolve baseline, lisensi terverifikasi,
///   pendaftaran aset pubspec ditinjau, fallback + reduced
///   motion teruji widget/golden, dan uji perangkat kelas
///   bawah/TV lolos.
library;

/// Efek shader UI yang boleh dipertimbangkan. Di luar daftar
/// ini tidak ada efek baru tanpa ronde peninjauan sendiri.
enum ShaderEffectKind {
  /// Gradasi/blur lembut di belakang hero unggulan.
  heroBackdrop,

  /// Dissolve singkat antar halaman/detail.
  transitionDissolve,

  /// Kilau loading di atas placeholder poster.
  posterShimmer,
}

extension ShaderEffectSpec on ShaderEffectKind {
  /// Path aset fragment deterministik milik aplikasi. Hanya
  /// path persis ini yang boleh dibundel/dimuat untuk efek ini.
  String get assetPath => switch (this) {
    ShaderEffectKind.heroBackdrop => 'shaders/hutatsu_hero_backdrop.frag',
    ShaderEffectKind.transitionDissolve =>
      'shaders/hutatsu_transition_dissolve.frag',
    ShaderEffectKind.posterShimmer => 'shaders/hutatsu_poster_shimmer.frag',
  };

  /// Semua efek registry beranimasi; tidak ada efek statis yang
  /// membenarkan biaya kompilasi GPU tanpa gerak.
  bool get isAnimated => true;

  /// Loop ambient (hero/shimmer) vs sekali jalan (transisi).
  bool get loops => this != ShaderEffectKind.transitionDissolve;

  /// Plafon durasi satu putaran/jalan efek.
  Duration get maxDuration => switch (this) {
    ShaderEffectKind.heroBackdrop => const Duration(seconds: 12),
    ShaderEffectKind.transitionDissolve =>
      const Duration(milliseconds: 600),
    ShaderEffectKind.posterShimmer => const Duration(milliseconds: 1600),
  };
}

/// Path aset yang sah persis registry; apa pun di luar ini
/// ditolak, termasuk path traversal, URL remote, aset milik
/// ekstensi/pengguna, dan `.glsl` mpv existing.
bool isAllowedShaderAsset(String path) =>
    ShaderEffectKind.values.any((kind) => kind.assetPath == path);

/// Uniform yang boleh dikirim ke shader. Nilai di luar daftar
/// ini (judul, URL poster, token, id profil) tidak pernah
/// masuk uniform maupun log diagnostik shader.
const Set<String> allowedShaderUniforms = {
  'timeSeconds',
  'progress',
  'resolutionWidth',
  'resolutionHeight',
  'tintRed',
  'tintGreen',
  'tintBlue',
  'tintAlpha',
};

bool areAllowedShaderUniforms(Iterable<String> names) =>
    names.every(allowedShaderUniforms.contains);

/// Kelas perangkat dari sisi GPU. `unknown` diperlakukan sama
/// dengan lemah: hiasan tidak menebak kemampuan perangkat.
enum ShaderDeviceTier { capable, lowEnd, unknown }

/// Konteks live saat efek akan digambar. Semua dibaca pemanggil
/// dari platform/tema; kebijakan ini tidak membaca global.
class ShaderEffectContext {
  const ShaderEffectContext({
    required this.animationsDisabled,
    required this.deviceTier,
    required this.visible,
    required this.appForeground,
    required this.contentSensitiveGated,
    required this.batterySaver,
  });

  /// `MediaQuery.disableAnimationsOf` / reduced motion sistem.
  final bool animationsDisabled;
  final ShaderDeviceTier deviceTier;

  /// Efek benar-benar terlihat (bukan rute tertutup/offscreen).
  final bool visible;
  final bool appForeground;

  /// Konten di bawah efek sedang diburamkan/digating karena
  /// sensitif; shader tidak boleh menyampling aslinya.
  final bool contentSensitiveGated;

  /// Mode hemat baterai sistem aktif.
  final bool batterySaver;
}

enum ShaderDecision { useShader, fallbackStatic }

enum ShaderFallbackReason {
  none,
  reducedMotion,
  lowEndDevice,
  notVisible,
  appBackground,
  sensitiveContent,
  batterySaver,
  loadFailed,
  compileFailed,
}

class ShaderVerdict {
  const ShaderVerdict(this.decision, this.reason);

  final ShaderDecision decision;
  final ShaderFallbackReason reason;

  bool get usesShader => decision == ShaderDecision.useShader;
}

/// Keputusan menggambar satu efek. Urutan fail-closed: privasi
/// konten dulu, lalu a11y, lalu kemampuan/visibilitas/biaya.
/// Semua penolakan turun ke fallback statis existing.
ShaderVerdict decideShaderEffect(
  ShaderEffectKind kind,
  ShaderEffectContext context,
) {
  ShaderVerdict fallback(ShaderFallbackReason reason) =>
      ShaderVerdict(ShaderDecision.fallbackStatic, reason);
  if (context.contentSensitiveGated) {
    return fallback(ShaderFallbackReason.sensitiveContent);
  }
  if (kind.isAnimated && context.animationsDisabled) {
    return fallback(ShaderFallbackReason.reducedMotion);
  }
  if (context.deviceTier != ShaderDeviceTier.capable) {
    return fallback(ShaderFallbackReason.lowEndDevice);
  }
  if (!context.visible) {
    return fallback(ShaderFallbackReason.notVisible);
  }
  if (kind.loops && !context.appForeground) {
    return fallback(ShaderFallbackReason.appBackground);
  }
  if (kind.loops && context.batterySaver) {
    return fallback(ShaderFallbackReason.batterySaver);
  }
  return const ShaderVerdict(
    ShaderDecision.useShader,
    ShaderFallbackReason.none,
  );
}

/// Plafon percobaan muat/kompilasi per efek per sesi. Gagal
/// berulang berarti fallback permanen sesi itu, bukan loop
/// kompilasi yang membakar GPU/baterai.
const int maxShaderLoadAttempts = 2;

/// Sesudah kegagalan muat/kompilasi: boleh coba lagi hanya di
/// bawah plafon; sesudahnya fallback statis jujur.
ShaderVerdict verdictAfterShaderFailure({
  required bool compileFailure,
  required int attemptsSoFar,
}) {
  if (attemptsSoFar < maxShaderLoadAttempts) {
    return const ShaderVerdict(
      ShaderDecision.useShader,
      ShaderFallbackReason.none,
    );
  }
  return ShaderVerdict(
    ShaderDecision.fallbackStatic,
    compileFailure
        ? ShaderFallbackReason.compileFailed
        : ShaderFallbackReason.loadFailed,
  );
}

/// Durasi yang diminta pemanggil dibatasi plafon registry;
/// durasi nol/negatif ditolak (fallback, bukan animasi liar).
Duration? boundedShaderDuration(ShaderEffectKind kind, Duration requested) {
  if (requested <= Duration.zero) return null;
  return requested > kind.maxDuration ? kind.maxDuration : requested;
}

/// Skala resolusi sampler maksimum. Di atas 1.0 berarti
/// menggambar lebih besar dari layar untuk hiasan — ditolak;
/// nilai sah dibatasi ke rentang hemat GPU.
const double maxShaderResolutionScale = 1.0;
const double minShaderResolutionScale = 0.25;

double? boundedShaderResolutionScale(double requested) {
  if (requested.isNaN || requested.isInfinite || requested <= 0) {
    return null;
  }
  if (requested > maxShaderResolutionScale) {
    return maxShaderResolutionScale;
  }
  if (requested < minShaderResolutionScale) {
    return minShaderResolutionScale;
  }
  return requested;
}

/// Pesan diagnostik kegagalan shader yang aman dicatat: hanya
/// jenis efek + tahap, tanpa path aset, isi shader, judul,
/// URL, atau pesan mentah driver yang bisa memuat data lokal.
String shaderFailureDiagnostic(
  ShaderEffectKind kind, {
  required bool compileFailure,
}) =>
    'shader ${kind.name} ${compileFailure ? 'compile' : 'load'} failed; '
    'static fallback';

/// Gerbang adopsi plugin. Tertutup bawaan; semua syarat wajib
/// terbukti sebelum dependency/aset/wiring boleh masuk.
class FlutterShadersAdoptionGate {
  const FlutterShadersAdoptionGate({
    this.exactPinResolved = false,
    this.licenseVerified = false,
    this.assetRegistrationReviewed = false,
    this.fallbackWidgetTested = false,
    this.reducedMotionTested = false,
    this.goldenTested = false,
    this.lowEndAndTvDeviceTested = false,
  });

  /// Pin exact 0.1.5 terbukti resolve Flutter 3.44.7/Dart
  /// 3.12.2 di box ronde adopsi (offline tidak cukup menebak).
  final bool exactPinResolved;
  final bool licenseVerified;

  /// Pendaftaran `flutter: shaders:` di pubspec hanya aset
  /// registry, ditinjau eksplisit.
  final bool assetRegistrationReviewed;
  final bool fallbackWidgetTested;
  final bool reducedMotionTested;
  final bool goldenTested;
  final bool lowEndAndTvDeviceTested;

  bool get isOpen =>
      exactPinResolved &&
      licenseVerified &&
      assetRegistrationReviewed &&
      fallbackWidgetTested &&
      reducedMotionTested &&
      goldenTested &&
      lowEndAndTvDeviceTested;
}
