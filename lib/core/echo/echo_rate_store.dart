import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'echo_library.dart';

/// Sanitizes a stored playback rate. Anything that is not a
/// finite number inside the offered 0.5x-2x range — a string,
/// NaN, infinity, a corrupt or hostile value — reads as null
/// and the caller falls back to 1x. A value inside the range
/// is honoured even when it is not one of the cycle steps:
/// the range is the contract, the steps are only the UI.
double? echoSanitizeRate(Object? raw) {
  if (raw is! num) return null;
  final rate = raw.toDouble();
  if (!rate.isFinite || rate < 0.5 || rate > 2.0) return null;
  return rate;
}

/// Persistence seam for the Echo playback rate, so player
/// tests run against an in-memory fake instead of Hive.
abstract interface class EchoRatePersistence {
  /// Owner-scoped identity (`<owner>:<profile>`) the rate is
  /// keyed by, or null while the identity has not loaded.
  /// Profile ids alone collide across accounts (every account
  /// has a `default` profile), so the bare profile id must
  /// never key this preference. Null is fail-closed: nothing
  /// is read or written under an unknown identity.
  String? get identity;

  /// Incognito is session-only: the rate is neither read from
  /// nor written to persistent storage while it is on.
  bool get incognitoOn;

  /// The persisted rate for the current identity, sanitized,
  /// or null when there is none, the identity is unknown, or
  /// incognito is on.
  double? read();

  /// Persists [rate] for [identity] — the identity captured
  /// when the listener chose it. Refused (returns false)
  /// when that identity is no longer current or incognito
  /// has since turned on, so a queued write can never land
  /// under a different account/profile or slip past
  /// incognito. Only the rate itself is stored: no track
  /// title, stream URL or header ever reaches this store.
  Future<bool> write(double rate, {required String identity});
}

/// Hive-backed [EchoRatePersistence]. Lives in the existing
/// `echo_library` box under its own per-identity key: the box
/// is already opened at boot, already excluded from settings
/// backup (extension-opaque library data must never restore
/// onto another device), and a rate preference keyed by a
/// local account identity belongs to exactly that class.
class EchoRateStore implements EchoRatePersistence {
  EchoRateStore({
    String? Function()? currentIdentity,
    bool Function()? incognito,
  }) : _currentIdentity = currentIdentity,
       _incognito = incognito;

  static const String keyPrefix = '__echo_rate__:';

  final String? Function()? _currentIdentity;
  final bool Function()? _incognito;

  @override
  String? get identity {
    final value = _currentIdentity?.call();
    return (value == null || value.isEmpty) ? null : value;
  }

  @override
  bool get incognitoOn => _incognito?.call() ?? false;

  static String keyFor(String identity) => '$keyPrefix$identity';

  Box<dynamic>? get _boxOrNull =>
      Hive.isBoxOpen(EchoLibraryStore.boxName)
      ? Hive.box<dynamic>(EchoLibraryStore.boxName)
      : null;

  @override
  double? read() {
    if (incognitoOn) return null;
    final current = identity;
    if (current == null) return null;
    final box = _boxOrNull;
    if (box == null) return null;
    return echoSanitizeRate(box.get(keyFor(current)));
  }

  @override
  Future<bool> write(double rate, {required String identity}) async {
    final sanitized = echoSanitizeRate(rate);
    if (sanitized == null) return false;
    // Rechecked at write time, not only at capture time: a
    // profile/account switch or an incognito flip between
    // the tap and the backend confirming the rate must not
    // let this write land under the new context.
    if (incognitoOn || identity != this.identity) return false;
    var box = _boxOrNull;
    if (box == null) {
      await openBoxSafely<dynamic>(EchoLibraryStore.boxName);
      // The await above is another flip window; recheck
      // before touching the box.
      if (incognitoOn || identity != this.identity) return false;
      box = _boxOrNull;
      if (box == null) return false;
    }
    await box.put(keyFor(identity), sanitized);
    return true;
  }

  /// Purges one deleted profile's rate. The identity is
  /// `<owner>:<profileId>`, matching how the injector keys
  /// the preference, so a later profile reusing the id under
  /// the same account never resurrects the deleted rate.
  Future<void> forgetProfile(String owner, String profileId) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.delete(keyFor('$owner:$profileId'));
    // The EQ preset shares the box and identity keying;
    // purge it with the rate so a reused id never
    // resurrects the deleted profile's preset either.
    await box.delete('__echo_eq__:$owner:$profileId');
    // The crossfade choice shares the box and identity
    // keying; purge it too.
    await box.delete('__echo_crossfade__:$owner:$profileId');
    // The gapless choice shares the box and identity
    // keying; purge it too.
    await box.delete('__echo_gapless__:$owner:$profileId');
    // The replay-gain choice shares the box and identity
    // keying; purge it too.
    await box.delete('__echo_replay_gain__:$owner:$profileId');
  }
}
