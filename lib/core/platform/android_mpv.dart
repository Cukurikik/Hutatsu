import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// False when libmpv failed to initialise at boot. Playback surfaces
/// degrade with a message; boot/Home/Music UI must still render
/// (owner HP 29 Dec: player failure gated boot, then Music threw).
final ValueNotifier<bool> mediaKitAvailable = ValueNotifier<bool>(true);

/// Resolves libmpv from Android's installed, ABI-specific native directory.
///
/// Loading by basename can fail on older TVs even when the APK contains the
/// library. The platform supplies its extracted path; loader errors then retain
/// the actual missing dependency rather than reporting that libmpv is absent.
Future<String> resolveAndroidMpvLibrary() async {
  const device = MethodChannel('com.hutatsu.app/device');
  // B1: a hung native channel must fail the media_kit stage (gate offers
  // Retry / Continue), not hang the splash forever.
  final path = await device
      .invokeMethod<String>('mpvLibraryPath')
      .timeout(const Duration(seconds: 5));
  if (path == null || !path.startsWith('/') || !path.endsWith('/libmpv.so')) {
    throw StateError('Android returned an invalid libmpv library path: $path');
  }
  return path;
}
