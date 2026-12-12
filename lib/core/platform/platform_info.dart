import 'dart:io';

/// The operating system this process is running on, as a plain fact.
///
/// Deliberately NOT Flutter's `defaultTargetPlatform`: that is the
/// *target* platform (overridable in tests, meaningful on web where
/// `dart:io` does not exist), while the gates migrated to this type
/// ask about the OS of the running process — whether a native plugin,
/// DEX host, or platform channel exists here at all. The two sources
/// of truth stay separate; sites that read the target platform keep
/// reading it.
///
/// Form factor is not OS: TV / Apple TV detection stays where it was
/// and is combined with this type explicitly at the call site.
enum PlatformOs { android, ios, macos, windows, linux, other }

/// Immutable OS fact for capability gates, injected instead of reading
/// the `dart:io` platform statics at every call site.
///
/// Before this type existed, core capability gates read the platform
/// statics directly (163 code sites), so host tests could never reach
/// the Android/iOS branches. A [PlatformInfo] makes the dependency
/// explicit: production passes nothing and gets [PlatformInfo.system];
/// tests pass a const fake such as [PlatformInfo.android].
///
/// The seam is a constructor parameter (`PlatformInfo? platform`,
/// defaulting to [PlatformInfo.system]) on instance classes, and an
/// optional method parameter of the same name on static APIs. It is
/// not registered in DI and there is no mutable global override.
final class PlatformInfo {
  const PlatformInfo(this.os);

  const PlatformInfo.android() : os = PlatformOs.android;

  const PlatformInfo.ios() : os = PlatformOs.ios;

  const PlatformInfo.macos() : os = PlatformOs.macos;

  const PlatformInfo.windows() : os = PlatformOs.windows;

  const PlatformInfo.linux() : os = PlatformOs.linux;

  const PlatformInfo.other() : os = PlatformOs.other;

  /// The OS of this process, read from `dart:io` exactly once and
  /// cached: the answer cannot change while the process lives, and
  /// hot-path getters must not re-read it per call. Pure `dart:io`
  /// read — no plugin or binding access — so it is safe before boot
  /// finishes and does not move any initialization order.
  factory PlatformInfo.system() => _system ??= PlatformInfo(_systemOs());

  static PlatformInfo? _system;

  final PlatformOs os;

  bool get isAndroid => os == PlatformOs.android;

  bool get isIos => os == PlatformOs.ios;

  /// Android or iOS — the recurring mobile-plugin gate.
  bool get isMobile => isAndroid || isIos;

  @override
  bool operator ==(Object other) => other is PlatformInfo && other.os == os;

  @override
  int get hashCode => os.hashCode;

  @override
  String toString() => 'PlatformInfo(${os.name})';
}

PlatformOs _systemOs() {
  if (Platform.isAndroid) return PlatformOs.android;
  if (Platform.isIOS) return PlatformOs.ios;
  if (Platform.isMacOS) return PlatformOs.macos;
  if (Platform.isWindows) return PlatformOs.windows;
  if (Platform.isLinux) return PlatformOs.linux;
  return PlatformOs.other;
}
