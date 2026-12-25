import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hive/hive.dart';

/// Global "pause recording me" switch. While on, the app stops writing anything
/// that tracks you: search history, watch history, resume positions, tracker
/// auto-scrobble, and Discord presence. Explicit actions you take yourself
/// (e.g. editing a tracker list by hand) are unaffected.
///
/// [notifier] drives the top-bar indicator; [on] is a fast synchronous read for
/// the one-line guards at each recording site. Persisted, so it survives a
/// restart until you turn it off.
///
/// Fail-closed at [init] (audit R8), same contract as the opt-outs
/// sharing this box (CrashlyticsOptOut/PushOptOut): corruption must
/// never silently resume recording. A quarantined (unreadable, reopened
/// empty) privacy box, a wrong-typed stored value, or a box that cannot
/// be opened at all leave incognito ON for the session — and [init]
/// itself never throws, so a damaged privacy box degrades to "paused
/// recording, app boots locally" instead of blocking boot on an error
/// screen. Only an explicit stored `false` (or no value yet on a
/// healthy box: fresh install) means recording is on.
///
/// [notifier] still starts `false` before [init] runs, unlike the
/// opt-outs: recording sites are user-action driven and unreachable
/// until the injector has inited this, while flipping the default
/// would seal every store for any caller that records without initing
/// (30 playback/tracker tests proved that surface). The remaining
/// hole is a boot that continues past a failed dependency stage
/// *before* this init ran — closing that means initing incognito
/// earlier in boot (R1/R3 territory, recorded as an R8 dependency),
/// not changing this default.
abstract final class IncognitoMode {
  static const String boxName = 'privacy_prefs';
  static const String _key = 'incognito';

  static final ValueNotifier<bool> notifier = ValueNotifier<bool>(false);

  static bool get on => notifier.value;

  /// A persist that failed and is being retried on a timer. While this is
  /// set the in-memory [notifier] is the honest session state but is not
  /// yet durable — so [set] with the same value retries instead of
  /// early-returning (the old code flipped the UI first and never
  /// retried: UI on, restart off, recording resumed silently).
  static bool _persistFailed = false;
  static int _persistAttempts = 0;
  static Timer? _persistRetryTimer;

  /// Serializes persist attempts so a slow older write can never land
  /// after a newer choice and leave disk disagreeing with memory.
  static Future<void> _persistQueue = Future<void>.value();

  static const int _maxPersistAttempts = 6;

  @visibleForTesting
  static Duration persistRetryDelay = const Duration(seconds: 5);

  /// Test seam: replaces the Hive write so a failing persist can be
  /// simulated without corrupting a real box.
  @visibleForTesting
  static Future<void> Function(bool value)? persistOverrideForTest;

  @visibleForTesting
  static void resetForTest() {
    _persistRetryTimer?.cancel();
    _persistRetryTimer = null;
    _persistFailed = false;
    _persistAttempts = 0;
    _persistQueue = Future<void>.value();
    persistOverrideForTest = null;
    persistRetryDelay = const Duration(seconds: 5);
    notifier.value = false;
  }

  /// Never throws: a privacy box that cannot be read must not block
  /// boot. Every failure path leaves incognito ON (fail-closed) and
  /// keeps trying to make that durable.

  // The shared privacy_prefs box may already be open typed
  // compatibly with the bool stored here (Box<bool>, Box<Object?>
  // or Box<Object>); plain Hive.box<dynamic> then throws
  // HiveError, init ignored a stored explicit off, and an
  // explicit choice never became durable, so a later launch
  // reading the box dynamically saw the old stored value
  // (siklus195, residual194). Whitelist those types for
  // read+write; an incompatible foreign box stays untouched
  // and fail-closed.
  static ({Object? Function() get, Future<void> Function(bool) put})?
  _openBoxOrNull() {
    try {
      final box = Hive.box(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through to the bool-compatible typed boxes
    }
    try {
      final box = Hive.box<Object?>(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through
    }
    try {
      final box = Hive.box<Object>(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      // fall through
    }
    try {
      final box = Hive.box<bool>(boxName);
      return (get: () => box.get(_key), put: (v) => box.put(_key, v));
    } on HiveError {
      return null;
    }
  }

  static Future<void> init() async {
    try {
      final Object? stored;
      if (Hive.isBoxOpen(boxName)) {
        final box = _openBoxOrNull();
        if (box == null) {
          // Incompatible foreign box: the stored choice is
          // unreadable, so fail closed without writing into it
          // or burning persist retries. Marking the persist as
          // failed lets an explicit set() retry if the box is
          // ever reopened compatibly.
          notifier.value = true;
          _persistFailed = true;
          _persistAttempts = 0;
          return;
        }
        stored = box.get();
      } else {
        final box = await openBoxSafely(boxName);
        stored = box.get(_key);
      }
      if (stored == null && quarantinedBoxes.contains(boxName)) {
        // The box file was unreadable this launch and reopened empty,
        // so a stored `true` may have been lost with it. Fail closed
        // and persist ON into the fresh box (retried on failure) so
        // the next launch reads it back; the user can turn it off
        // explicitly. A non-null stored value here was written after
        // the reopen this launch (an explicit choice) and is respected
        // by the branch below instead.
        notifier.value = true;
        _persistAttempts = 0;
        await _tryPersist(true);
        return;
      }
      // Only an explicit stored `false`, or nothing stored yet on a
      // healthy box, means recording is on. A wrong-typed value is
      // corruption (the old `as bool` cast threw and blocked boot);
      // corruption must not resume recording.
      notifier.value = stored != null && stored != false;
      _persistFailed = false;
    } catch (_) {
      notifier.value = true;
      // The box could not even be opened; boot continues locally with
      // recording paused, and the fail-closed state keeps retrying to
      // become durable instead of being forgotten.
      _persistAttempts = 0;
      unawaited(_tryPersist(true));
    }
  }

  static Future<void> set(bool value) async {
    if (value == notifier.value && !_persistFailed) return;
    _persistRetryTimer?.cancel();
    _persistRetryTimer = null;
    // Turning ON takes effect immediately, never waits for disk.
    // Turning OFF also applies to the session at once, but if the
    // persist fails the retry below keeps working to make it durable;
    // until it lands, a restart reads the old ON — the safe direction.
    notifier.value = value;
    _persistAttempts = 0;
    await _tryPersist(value);
  }

  /// One persist attempt. On failure the in-memory choice stands and a
  /// bounded scheduled retry keeps trying to make it durable; a newer
  /// [set] supersedes the retry.
  static Future<void> _tryPersist(bool value) {
    final run = _persistQueue.then((_) => _persistOnce(value));
    _persistQueue = run;
    return run;
  }

  static Future<void> _persistOnce(bool value) async {
    if (notifier.value != value) return; // superseded before it ran
    _persistAttempts++;
    try {
      final override = persistOverrideForTest;
      if (override != null) {
        await override(value);
      } else if (Hive.isBoxOpen(boxName)) {
        final box = _openBoxOrNull();
        if (box == null) {
          // Incompatible foreign box: fail the persist (the
          // bounded retry below may land if it is reopened
          // compatibly) instead of writing into it.
          throw StateError('privacy_prefs box has an incompatible type');
        }
        await box.put(value);
      } else {
        final box = await openBoxSafely(boxName);
        await box.put(_key, value);
      }
      if (notifier.value == value) {
        _persistFailed = false;
        _persistAttempts = 0;
      }
    } catch (_) {
      if (notifier.value != value) return; // superseded by a newer set
      _persistFailed = true;
      if (_persistAttempts >= _maxPersistAttempts) return;
      _persistRetryTimer?.cancel();
      _persistRetryTimer = Timer(persistRetryDelay * _persistAttempts, () {
        if (notifier.value == value) unawaited(_tryPersist(value));
      });
    }
  }
}
