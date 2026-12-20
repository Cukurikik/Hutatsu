import 'dart:async';

import '../dexgate/dex_trust.dart' show DexTrustRefused;
import '../error/exceptions.dart';
import '../error/network_failure.dart';

/// Uniform extension-adapter contract (audit R28).
///
/// Hutatsu hosts many extension ecosystems, each with its own runtime:
/// DEX APKs (Aniyomi/Mihon/Kotatsu/IReader/Tsundoku/CloudStream), JS
/// sandboxes (Mangayomi/LNReader/Shosetsu/Hayase/Seanime/Hutatsu JS),
/// remote add-ons (Stremio/Nuvio) and the not-yet-wired official
/// catalogues (ext A/B) behind the DEX trust gate. Before this module
/// every adapter surfaced failure in its own dialect — [ProviderException]
/// here, a bare [StateError] there, a native error string from
/// CloudStream — and the one place that had to tell them apart for source
/// health (`SourceRepository._outcomeFromError`) string-matched the
/// message. This contract is the single vocabulary:
///
///  * [AdapterKind] names every adapter and owns the source-id prefix
///    routing table the repository used to re-derive per call site.
///  * [AdapterErrorCode] is the stable, coded failure taxonomy; its
///    [AdapterErrorCode.wire] string is what logs and health records may
///    persist, so renaming a Dart enum value never rewrites history.
///  * [classifyAdapterError] maps any thrown object (typed first, message
///    sniffing only as the fallback for native/string errors) to a code.
///  * [guardAdapterCall] wraps an adapter call so failures leave as
///    [AdapterException] with kind + code + cause attached.
///
/// Two deliberate compatibilities: [CloudflareRequiredException] passes
/// through [guardAdapterCall] unwrapped because the detail/reader UI
/// catches that exact type to offer the visible solve WebView, and
/// [AdapterException] extends [StateError] with the original message so
/// existing "Provider not loaded" handling keeps working byte-identical.
///
/// Scope guard (dedupe): managed-extension distribution (index/R2/
/// rollback) and the plugin system own their own queues; this module is
/// only the provider/health/error contract they and the adapters share.
/// It never downloads or runs an extension — classification is pure.
enum AdapterKind {
  aniyomi(prefix: 'ani:', loadsDex: true),
  mihon(prefix: 'mihon:', loadsDex: true, reading: true),
  mangayomi(prefix: 'mg:', reading: true),
  kotatsu(prefix: 'kota:', loadsDex: true, reading: true),
  lnreader(prefix: 'lnr:', reading: true),
  ireader(prefix: 'iread:', loadsDex: true, reading: true),
  shosetsu(prefix: 'shos:', reading: true),
  tsundoku(prefix: 'tsun:', loadsDex: true, reading: true),
  hayase(prefix: 'hayase:'),
  nuvio(prefix: 'nuvio:'),
  seanime(prefix: 'seanime:', reading: true),
  stremio(prefix: 'stremio'),
  cloudstream(prefix: 'cs:', loadsDex: true),
  hutatsuJs(reading: true),

  /// Official catalogue foundations: index/gate only, no provider yet.
  hutatsuExtA(catalogOnly: true),
  hutatsuExtB(catalogOnly: true),

  /// The DEX hash/signature trust gate itself (no source of its own).
  dexgate(catalogOnly: true);

  const AdapterKind({
    this.prefix,
    this.loadsDex = false,
    this.reading = false,
    this.catalogOnly = false,
  });

  /// Source-id prefix routing to this adapter, or null when the adapter
  /// owns no source ids (JS fallback, catalogues, the trust gate).
  /// Stremio is the one exact id (`stremio`), not a prefix family —
  /// mirroring `SourceRepository._isStremio`.
  final String? prefix;

  /// True when the adapter loads third-party DEX, so every load must
  /// pass the one `DexTrustMirror.verify` hash/signature pattern.
  final bool loadsDex;

  /// True when the adapter's provider also implements `ReadingProvider`.
  final bool reading;

  /// True when there is no `BaseProvider` behind the kind yet.
  final bool catalogOnly;

  /// Routes a source id to its adapter, mirroring the repository's
  /// prefix table. Anything unprefixed is a Hutatsu JS provider.
  static AdapterKind ofSourceId(String sourceId) {
    for (final kind in values) {
      final prefix = kind.prefix;
      if (prefix == null) continue;
      if (kind == AdapterKind.stremio) {
        if (sourceId == prefix) return kind;
      } else if (sourceId.startsWith(prefix)) {
        return kind;
      }
    }
    return AdapterKind.hutatsuJs;
  }
}

/// Stable coded taxonomy for adapter failure. [wire] is persisted in
/// logs/health, never rename a wire value.
enum AdapterErrorCode {
  notLoaded('adapter.not_loaded'),
  unsupported('adapter.unsupported'),
  cloudflareBlocked('adapter.cloudflare_blocked'),
  timeout('adapter.timeout'),
  offline('adapter.offline'),
  rateLimited('adapter.rate_limited'),
  network('adapter.network'),
  parse('adapter.parse'),
  trustRejected('adapter.trust_rejected'),
  providerFailure('adapter.provider_failure'),
  unknown('adapter.unknown');

  const AdapterErrorCode(this.wire);

  final String wire;
}

/// A coded adapter failure: which adapter, which code, what operation,
/// and the original [cause] untouched for logging.
class AdapterException extends StateError {
  AdapterException({
    required this.kind,
    required this.code,
    required this.operation,
    required String message,
    this.cause,
  }) : super(message);

  final AdapterKind kind;
  final AdapterErrorCode code;
  final String operation;
  final Object? cause;

  @override
  String toString() =>
      'AdapterException(${code.wire}, ${kind.name}, $operation): $message';
}

/// Maps any adapter-thrown object to its [AdapterErrorCode].
///
/// Typed forms win. Message sniffing is only the fallback for errors
/// that arrive as strings (CloudStream native `searchStatus`) or wrapped
/// in a generic [ProviderException], and it keeps the precedence the
/// health mapping always had: timeout keywords before blocked keywords.
AdapterErrorCode classifyAdapterError(Object error) {
  if (error is AdapterException) return error.code;
  if (error is CloudflareRequiredException) {
    return AdapterErrorCode.cloudflareBlocked;
  }
  if (error is DexTrustRefused) return AdapterErrorCode.trustRejected;
  if (error is TimeoutException) return AdapterErrorCode.timeout;
  if (error is UnsupportedError) return AdapterErrorCode.unsupported;
  if (error is NetworkException) {
    return switch (error.statusCode) {
      429 => AdapterErrorCode.rateLimited,
      // A 403 from a source is a WAF/Cloudflare block in practice; the
      // health mapping has always recorded it as blocked, keep that.
      403 => AdapterErrorCode.cloudflareBlocked,
      _ => AdapterErrorCode.network,
    };
  }
  if (error is FormatException) return AdapterErrorCode.parse;
  if (error is StateError && error.message.contains('Provider not loaded')) {
    return AdapterErrorCode.notLoaded;
  }
  final sniffed = _sniffMessage('$error');
  if (sniffed != null) return sniffed;
  if (isOfflineError(error)) return AdapterErrorCode.offline;
  if (error is ProviderException || error is JsRuntimeException) {
    return AdapterErrorCode.providerFailure;
  }
  if (error is String) return AdapterErrorCode.providerFailure;
  return AdapterErrorCode.unknown;
}

AdapterErrorCode? _sniffMessage(String message) {
  final m = message.toLowerCase();
  if (m.contains('timed out') ||
      m.contains('timeout') ||
      m.contains('deadline')) {
    return AdapterErrorCode.timeout;
  }
  if (m.contains('cloudflare') ||
      m.contains('cf_clearance') ||
      m.contains('challenge') ||
      m.contains('403') ||
      m.contains('forbidden') ||
      m.contains('blocked') ||
      m.contains('captcha')) {
    return AdapterErrorCode.cloudflareBlocked;
  }
  return null;
}

/// Runs one adapter [call] under the uniform contract: success passes
/// through, failure leaves as a coded [AdapterException] — except
/// [CloudflareRequiredException], which the solve-WebView UI catches by
/// type, and an already-coded [AdapterException].
Future<T> guardAdapterCall<T>({
  required AdapterKind kind,
  required String operation,
  required Future<T> Function() call,
}) async {
  try {
    return await call();
  } on CloudflareRequiredException {
    rethrow;
  } on AdapterException {
    rethrow;
  } catch (e) {
    throw AdapterException(
      kind: kind,
      code: classifyAdapterError(e),
      operation: operation,
      message: '$e',
      cause: e,
    );
  }
}
