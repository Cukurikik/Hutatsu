import 'package:flutter/services.dart';

/// Feature flag for Hutatsu Secondary Extensions (Model B, AIDL IPC).
///
/// Defaults to `true` (owner order 31 Dec 2026: secondary extension
/// APKs connected to the app, not behind a build flag nobody sets).
/// Model A (headless JS extensions) keeps working beside it; trust
/// is still enforced natively by signer verification before any
/// package is discovered or bound. Disable only via
/// `--dart-define=HUTATSU_SECONDARY_EXTENSIONS=false`.
const bool kEnableSecondaryExtensions = bool.fromEnvironment(
  'HUTATSU_SECONDARY_EXTENSIONS',
  defaultValue: true,
);

/// Metadata for a trusted secondary extension APK discovered via
/// `SecondaryExtensionClient` on Android.
class DiscoveredSecondaryExtension {
  const DiscoveredSecondaryExtension({
    required this.packageName,
    required this.extensionId,
    required this.category,
    required this.language,
    required this.apiVersion,
    required this.nsfw,
  });

  final String packageName;
  final String extensionId;
  final String category;
  final String language;
  final int apiVersion;
  final bool nsfw;

  factory DiscoveredSecondaryExtension.fromMap(Map<Object?, Object?> map) {
    return DiscoveredSecondaryExtension(
      packageName: map['packageName'] as String? ?? '',
      extensionId: map['extensionId'] as String? ?? '',
      category: map['category'] as String? ?? '',
      language: map['language'] as String? ?? '',
      apiVersion: (map['apiVersion'] as num?)?.toInt() ?? 0,
      nsfw: map['nsfw'] as bool? ?? false,
    );
  }
}

/// Response returned by a secondary extension AIDL call.
class SecondaryExtensionCallResult {
  const SecondaryExtensionCallResult({
    required this.requestId,
    required this.payloadJson,
  });

  final String requestId;
  final String payloadJson;

  factory SecondaryExtensionCallResult.fromMap(Map<Object?, Object?> map) {
    return SecondaryExtensionCallResult(
      requestId: map['requestId'] as String? ?? '',
      payloadJson: map['payloadJson'] as String? ?? '',
    );
  }
}

/// Thin Flutter MethodChannel client for `com.hutatsu.app/secondary_extensions`.
///
/// Guarded by [enabled] (defaults to [kEnableSecondaryExtensions]) so Model A
/// remains the default code path.
class SecondaryExtensionClient {
  SecondaryExtensionClient({
    MethodChannel? channel,
    this.enabled = kEnableSecondaryExtensions,
  }) : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.hutatsu.app/secondary_extensions';

  final MethodChannel _channel;
  final bool enabled;

  Future<List<DiscoveredSecondaryExtension>> discoverExtensions() async {
    if (!enabled) return const [];
    final raw = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'discoverExtensions',
    );
    if (raw == null) return const [];
    return raw.map(DiscoveredSecondaryExtension.fromMap).toList();
  }

  Future<SecondaryExtensionCallResult> bindAndCall({
    required String packageName,
    required String method,
    String requestJson = '{}',
    String? requestId,
  }) async {
    if (!enabled) {
      throw StateError('Secondary extensions (Model B) are disabled.');
    }
    final raw = await _channel.invokeMapMethod<Object?, Object?>(
      'bindAndCall',
      <String, Object?>{
        'packageName': packageName,
        'method': method,
        'requestJson': requestJson,
        'requestId': ?requestId,
      },
    );
    return SecondaryExtensionCallResult.fromMap(raw ?? const {});
  }

  Future<bool> cancelRequest({
    required String packageName,
    required String requestId,
  }) async {
    if (!enabled) return false;
    final result = await _channel.invokeMethod<bool>(
      'cancelRequest',
      <String, Object?>{
        'packageName': packageName,
        'requestId': requestId,
      },
    );
    return result ?? false;
  }

  Future<bool> unbind({String? packageName}) async {
    if (!enabled) return false;
    final result = await _channel.invokeMethod<bool>(
      'unbind',
      <String, Object?>{
        'packageName': ?packageName,
      },
    );
    return result ?? false;
  }
}
