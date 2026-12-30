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

/// Status kompatibilitas versi API extension APK sekunder.
///
/// Nama wire (`compatible`/`tooOld`/`tooNew`/`invalid`) sama persis
/// dengan `ExtensionApiCompatibility` di Kotlin.
enum SecondaryExtensionCompatibility {
  compatible,
  tooOld,
  tooNew,
  invalid;

  static SecondaryExtensionCompatibility? fromWireName(Object? value) =>
      switch (value) {
        'compatible' => SecondaryExtensionCompatibility.compatible,
        'tooOld' => SecondaryExtensionCompatibility.tooOld,
        'tooNew' => SecondaryExtensionCompatibility.tooNew,
        'invalid' => SecondaryExtensionCompatibility.invalid,
        _ => null,
      };
}

/// Rentang versi API extension yang didukung host.
///
/// Cerminan Dart dari satu-satunya sumber Kotlin
/// `HutatsuExtensionApi` (MIN=1, MAX=1); penilaian otoritatif tetap
/// di native sebelum bind. Konstanta ini hanya untuk menilai payload
/// lama yang belum membawa `compatibilityStatus`.
abstract final class SecondaryExtensionApi {
  static const int minSupportedApiVersion = 1;
  static const int maxSupportedApiVersion = 1;

  static SecondaryExtensionCompatibility evaluate(int? apiVersion) =>
      switch (apiVersion) {
        null || < 0 => SecondaryExtensionCompatibility.invalid,
        < minSupportedApiVersion => SecondaryExtensionCompatibility.tooOld,
        > maxSupportedApiVersion => SecondaryExtensionCompatibility.tooNew,
        _ => SecondaryExtensionCompatibility.compatible,
      };

  static String? reasonFor(
    SecondaryExtensionCompatibility status,
    int? apiVersion,
  ) => switch (status) {
    SecondaryExtensionCompatibility.compatible => null,
    SecondaryExtensionCompatibility.tooOld =>
      'Versi API extension $apiVersion terlalu lama '
          '(Hutatsu mendukung API $minSupportedApiVersion'
          '–$maxSupportedApiVersion). Perbarui extension.',
    SecondaryExtensionCompatibility.tooNew =>
      'Versi API extension $apiVersion lebih baru dari yang '
          'didukung Hutatsu (maksimum API $maxSupportedApiVersion). '
          'Perbarui Hutatsu.',
    SecondaryExtensionCompatibility.invalid =>
      'Versi API extension tidak valid (metadata hilang atau '
          'rusak). Pasang ulang extension dari repositori resmi.',
  };
}

/// Metadata for a trusted secondary extension APK discovered via
/// `SecondaryExtensionClient` on Android.
///
/// Extension yang tidak kompatibel tetap muncul di manager beserta
/// [incompatibilityReason]; [canBind] false berarti tombol bind
/// wajib nonaktif (native juga menolak bind sebagai gerbang akhir).
class DiscoveredSecondaryExtension {
  const DiscoveredSecondaryExtension({
    required this.packageName,
    required this.extensionId,
    required this.category,
    required this.language,
    required this.apiVersion,
    required this.nsfw,
    this.compatibility = SecondaryExtensionCompatibility.compatible,
    this.incompatibilityReason,
  });

  final String packageName;
  final String extensionId;
  final String category;
  final String language;

  /// Versi API yang dinyatakan extension; null bila metadata
  /// hilang/rusak (status [SecondaryExtensionCompatibility.invalid]).
  final int? apiVersion;
  final bool nsfw;
  final SecondaryExtensionCompatibility compatibility;
  final String? incompatibilityReason;

  bool get canBind =>
      compatibility == SecondaryExtensionCompatibility.compatible;

  factory DiscoveredSecondaryExtension.fromMap(Map<Object?, Object?> map) {
    final rawVersion = map['apiVersion'];
    final apiVersion = switch (rawVersion) {
      final int v => v,
      final num v when v % 1 == 0 => v.toInt(),
      _ => null,
    };
    final status =
        SecondaryExtensionCompatibility.fromWireName(
          map['compatibilityStatus'],
        ) ??
        SecondaryExtensionApi.evaluate(apiVersion);
    final nativeReason = map['incompatibilityReason'] as String?;
    return DiscoveredSecondaryExtension(
      packageName: map['packageName'] as String? ?? '',
      extensionId: map['extensionId'] as String? ?? '',
      category: map['category'] as String? ?? '',
      language: map['language'] as String? ?? '',
      apiVersion: apiVersion,
      nsfw: map['nsfw'] as bool? ?? false,
      compatibility: status,
      incompatibilityReason:
          status == SecondaryExtensionCompatibility.compatible
          ? null
          : (nativeReason?.isNotEmpty == true
                ? nativeReason
                : SecondaryExtensionApi.reasonFor(status, apiVersion)),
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
    final raw = await _channel
        .invokeMapMethod<Object?, Object?>('bindAndCall', <String, Object?>{
          'packageName': packageName,
          'method': method,
          'requestJson': requestJson,
          'requestId': ?requestId,
        });
    return SecondaryExtensionCallResult.fromMap(raw ?? const {});
  }

  Future<bool> cancelRequest({
    required String packageName,
    required String requestId,
  }) async {
    if (!enabled) return false;
    final result = await _channel.invokeMethod<bool>(
      'cancelRequest',
      <String, Object?>{'packageName': packageName, 'requestId': requestId},
    );
    return result ?? false;
  }

  Future<bool> unbind({String? packageName}) async {
    if (!enabled) return false;
    final result = await _channel.invokeMethod<bool>(
      'unbind',
      <String, Object?>{'packageName': ?packageName},
    );
    return result ?? false;
  }
}
