import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';

import '../platform/apple_tv.dart';
import '../diagnostics/debug_log.dart';

/// Directory Hive keeps its box files in.
///
/// [openBoxSafely] needs it to move an unreadable file aside, and Hive's own
/// `homePath` isn't on the public interface. [initHiveForApp] records it here;
/// tests that call `Hive.init` directly set it themselves.
@visibleForTesting
String? hiveBoxDir;

/// Box names whose file couldn't be read this launch and were reopened empty.
///
/// A store that syncs to the cloud should check this after opening: an emptied
/// box needs a forced re-pull, because whatever throttles that pull lives in a
/// *different* box that survived.
final Set<String> quarantinedBoxes = <String>{};

/// Test seam: replaces the platform directory lookup in [initHiveForApp].
@visibleForTesting
Future<String> Function()? hiveDirResolverForTest;

/// The one in-flight (or completed) [initHiveForApp] run. Boot reaches
/// init from the splash stage, its Retry button, and initDependencies;
/// those callers must share ONE run, never race each other.
Future<void>? _hiveInitInFlight;
bool _hiveInitDone = false;

@visibleForTesting
void resetHiveInitForTest() {
  _hiveInitInFlight = null;
  _hiveInitDone = false;
  hiveDirResolverForTest = null;
}

/// Initializes Hive in a directory this platform can actually write.
///
/// [Hive.initFlutter] stores boxes under Documents. On a physical Apple TV,
/// Documents exists but rejects writes (errno 1) — the first [openBoxSafely]
/// during boot then crashes. tvOS only permits writes to Library/Caches (and
/// tmp); see path_provider_tvos PathProviderPlugin.
///
/// Emuly fresh-install failure (21 Dec, vc23872): boot stopped at 67% with
/// "Couldn't start Local storage" after a phone restart, and Continue
/// landed back on login with the guest/onboarding state gone. The old
/// shape invited exactly that on a cold, slow device: TWO sequential
/// path_provider calls (initFlutter's own, then a second documents lookup
/// just to record [hiveBoxDir]), each abandoned after 3s — and a timeout
/// does not cancel the plugin call, so a delayed completion raced the Retry
/// and initDependencies re-entries, while a second-call timeout left
/// [hiveBoxDir] null even though Hive was initialized, which turns
/// quarantine into delete. Now: the directory is resolved ONCE, recorded
/// before [Hive.init], and every caller shares the single flight. A
/// failure clears the flight so Retry genuinely re-attempts; a success is
/// memoized so initDependencies is a no-op. The generous bound only stops
/// a truly hung plugin from trapping initDependencies forever — the boot
/// stage watchdog (10s) and retry watchdog (25s) still mark the stage
/// failed and leave the Retry/Continue tap with the user, and a Retry
/// joins this same work instead of starting a doomed duplicate.
Future<void> initHiveForApp() {
  if (_hiveInitDone) return Future<void>.value();
  return _hiveInitInFlight ??= _initHiveOnce();
}

Future<void> _initHiveOnce() async {
  try {
    final resolver = hiveDirResolverForTest ?? _resolveHiveDir;
    final dir = await resolver().timeout(const Duration(seconds: 20));
    // Recorded BEFORE Hive.init so quarantine can always move an
    // unreadable file aside instead of falling back to deleting it.
    hiveBoxDir = dir;
    Hive.init(dir);
    _hiveInitDone = true;
  } catch (_) {
    // Clear the flight: the next caller (Retry, initDependencies) must
    // re-attempt for real, not re-await this failure.
    _hiveInitInFlight = null;
    rethrow;
  }
}

Future<String> _resolveHiveDir() async {
  if (isAppleTv) {
    final cache = await getApplicationCacheDirectory();
    return '${cache.path}/hive';
  }
  // The same directory Hive.initFlutter would use, resolved once.
  return (await getApplicationDocumentsDirectory()).path;
}

/// Writes [value] and flushes the box to disk before returning.
///
/// A plain Hive `put` completes once the frame reaches the OS page cache;
/// it does NOT fsync. A phone stop / power loss (the Emuly restart) can
/// therefore drop a write the app already awaited — which is how a
/// completed guest onboarding came back as a fresh login. First-run and
/// identity state must use this; bulk data can keep plain puts.
Future<void> putDurably<E>(Box<E> box, Object key, E value) async {
  await box.put(key, value);
  await box.flush();
}

/// Opens a Hive box, self-healing if the on-disk file is unreadable.
///
/// A corrupt box file (an interrupted write, flaky storage) makes
/// [Hive.openBox] throw — e.g. `HiveError: unknown typeId`. Because every store
/// opens its box during startup, one bad file would otherwise hang the splash
/// forever: the whole `initDependencies` chain dies on the unhandled error and
/// the app never finishes booting. Rather than brick the app, move the
/// unreadable file aside and reopen it empty.
///
/// **It is moved, never deleted.** This used to delete it, on the assumption —
/// written into this comment — that every box held "non-critical or
/// cloud-recoverable" data. That stopped being true once `my_list` and
/// `list_status` moved in, and real devices were logged silently losing a
/// user's library, history, resume positions and downloads. The bytes now
/// survive as `<name>.hive.corrupt` beside the box, so a later build (or a
/// support request) can still salvage them. The reopen behaviour, and the
/// splash-hang protection that motivated it, are unchanged.
///
/// If the *reopen* also fails (e.g. the disk is full) there's nothing we can
/// do — that rethrows.
/// In-flight [openBoxSafely] runs by lowercased box name. Hive joins
/// concurrent opens of one box, but the quarantine recovery above it did
/// not: two callers racing a corrupt box both caught, both quarantined,
/// and the second rename could move the first caller's freshly reopened
/// file aside. One flight per box closes that race.
final Map<String, Future<Box<Object?>>> _openingSafely = {};

Future<Box<E>> openBoxSafely<E>(String name) {
  final key = name.toLowerCase();
  final existing = _openingSafely[key];
  if (existing != null) return existing.then((box) => box as Box<E>);
  final run = _openBoxSafelyOnce<E>(name);
  final stored = run.then<Box<Object?>>((box) => box);
  _openingSafely[key] = stored;
  void clear() {
    if (identical(_openingSafely[key], stored)) _openingSafely.remove(key);
  }
  // Clear the flight once settled; errors still reach the caller via
  // [run] itself, so this bookkeeping chain must not rethrow them.
  // [stored] is a derived future nobody may await (the first caller
  // awaits [run]); without its own error handler a failed open leaks
  // as an unhandled async error after the caller already caught it
  // (source_health_screen: HiveError sesudah test selesai).
  run.then((_) => clear(), onError: (Object _) => clear());
  stored.then((_) {}, onError: (Object _) {});
  return run;
}

bool get _hiveInitialized {
  try {
    // HiveImpl.homePath is public on the impl but not the interface.
    return (Hive as dynamic).homePath != null;
  } catch (_) {
    return true; // unknown impl: let Hive itself decide
  }
}

Future<Box<E>> _openBoxSafelyOnce<E>(String name) async {
  // Hive.openBox before Hive.init leaks an unhandled completer error
  // inside Hive itself (completeError with no listener), which no
  // caller catch can swallow. Fail here instead, same HiveError.
  if (!_hiveInitialized) {
    throw HiveError('You need to initialize Hive or provide a path '
        'to store the box.');
  }
  try {
    return await Hive.openBox<E>(name);
  } catch (e) {
    debugLog('box "$name" is unreadable ($e) — quarantining it.', context: 'Hive');
    await _quarantine(name);
    quarantinedBoxes.add(name);
    return await Hive.openBox<E>(name);
  }
}

/// Renames the unreadable file to `<name>.hive.corrupt`, falling back to the
/// old delete if it can't be moved — booting still matters more than the bytes.
Future<void> _quarantine(String name) async {
  final dir = hiveBoxDir;
  if (dir != null) {
    // Hive lowercases the box name for the filename. `.hivec` needs no
    // handling: findHiveFileAndCleanUp has already deleted it (or renamed it
    // into `.hive`) by the time an open can fail.
    final file = File('$dir/${name.toLowerCase()}.hive');
    try {
      if (file.existsSync()) {
        final kept = '${file.path}.corrupt';
        // One kept copy per box, so repeated failures can't fill the disk.
        final previous = File(kept);
        if (previous.existsSync()) previous.deleteSync();
        await file.rename(kept);
        debugLog('kept the unreadable "$name" at $kept', context: 'Hive');
        return;
      }
    } catch (e) {
      debugLog('could not move "$name" aside ($e) — deleting it.', context: 'Hive');
    }
  }
  try {
    await Hive.deleteBoxFromDisk(name);
  } catch (deleteError) {
    // deleteBoxFromDisk removes the data (.hive) file first, then the .lock —
    // and its exists()/delete() on the .lock is a TOCTOU race: the lock can be
    // released in the gap, throwing PathNotFoundException even though the data
    // file is already gone. Don't let that abort recovery; the reopen above is
    // what actually matters.
    debugLog(
      'cleanup of "$name" hit $deleteError — reopening anyway.', context: 'Hive',
    );
  }
}


/// Already-open box whose exact type is whitelisted
/// (`dynamic`/`Object?`/`Object`, plus `Map` when [mapFirst]); null when
/// closed or foreign-typed. Exact runtimeType check: a
/// `Box<String>` passes a `Box<dynamic>` cast (covariance) and must
/// stay fail-closed.
Box<dynamic>? whitelistedBoxOrNull(String name, {bool mapFirst = false}) {
  if (!Hive.isBoxOpen(name)) return null;
  final openers = <(Box<dynamic> Function(), String)>[
    if (mapFirst) (() => Hive.box<Map>(name), 'Map'),
    (() => Hive.box<dynamic>(name), 'dynamic'),
    (() => Hive.box<Object?>(name), 'Object?'),
    (() => Hive.box<Object>(name), 'Object'),
  ];
  for (final (open, type) in openers) {
    try {
      final box = open();
      if (box.runtimeType.toString().contains('<$type')) return box;
    } on HiveError {
      continue;
    }
  }
  return null;
}

/// [whitelistedBoxOrNull], opening first when closed; null when
/// foreign or Hive not initialized (best-effort fail-closed).
Future<Box<dynamic>?> whitelistedBoxOrOpen(String name,
    {bool mapFirst = false}) async {
  if (Hive.isBoxOpen(name)) {
    return whitelistedBoxOrNull(name, mapFirst: mapFirst);
  }
  try {
    if (mapFirst) return await openBoxSafely<Map>(name);
    return await openBoxSafely<dynamic>(name);
  } catch (_) {
    return null;
  }
}

/// Adapter over an already-open Hive box whose dynamic/Object?/Object
/// (and optionally Map) shape is whitelisted. A foreign-typed or closed
/// box yields null from [WhitelistedBox.openOrNull]: reads fail closed,
/// writes are inert, and the foreign box is left exactly as found
/// (rotasi RB5 vc23915: pin box siklus119-336 menuntut whitelist ini
/// di store playback/state/zmode yang sebelumnya hanya dynamic).
class WhitelistedBox {
  const WhitelistedBox._(this._get, this._put, this._delete, this._clear,
      this._keys, this._values, this._containsKey, this._length, this._watch);

  final Object? Function(Object? key) _get;
  final Future<void> Function(Object? key, Object? value) _put;
  final Future<void> Function(Object? key) _delete;
  final Future<void> Function() _clear;
  final Iterable<dynamic> Function() _keys;
  final Iterable<dynamic> Function() _values;
  final bool Function(Object? key) _containsKey;
  final int Function() _length;
  final Stream<BoxEvent> Function() _watch;

  static WhitelistedBox? openOrNull(String name,
      {bool mapFirst = false, List<String> typed = const []}) {
    if (!Hive.isBoxOpen(name)) return null;
    WhitelistedBox wrap(Box<dynamic> box) => WhitelistedBox._(
          (k) => box.get(k),
          (k, v) => box.put(k, v),
          (k) => box.delete(k),
          () => box.clear(),
          () => box.keys,
          () => box.values,
          (k) => box.containsKey(k),
          () => box.length,
          () => box.watch(),
        );
    final openers = <Box<dynamic> Function()>[
      if (mapFirst) () => Hive.box<Map>(name),
      () => Hive.box<dynamic>(name),
      () => Hive.box<Object?>(name),
      () => Hive.box<Object>(name),
      if (typed.contains('String')) () => Hive.box<String>(name),
      if (typed.contains('bool')) () => Hive.box<bool>(name),
      if (typed.contains('int')) () => Hive.box<int>(name),
      if (typed.contains('double')) () => Hive.box<double>(name),
      if (typed.contains('Map')) () => Hive.box<Map>(name),
      if (typed.contains('List')) () => Hive.box<List>(name),
    ];
    for (final open in openers) {
      try {
        final box = open();
        // Box<String> lolos cast Box<dynamic> (kovarians) dan put
        // String akan bocor ke box asing; tipe persis wajib cocok.
        final type = box.runtimeType.toString();
        if (type.contains('<dynamic>') ||
            type.contains('<Object?>') ||
            type.contains('<Object>') ||
            (mapFirst && type.contains('<Map')) ||
            typed.any((t) => type.contains('<$t>'))) {
          return wrap(box);
        }
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  dynamic get(Object? key, {Object? defaultValue}) => _get(key) ?? defaultValue;
  Future<void> put(Object? key, Object? value) async {
    try {
      await _put(key, value);
    } catch (_) {
      // Tipe box typed mismatch: tulis ditolak, box utuh.
    }
  }
  Future<void> delete(Object? key) async {
    try {
      await _delete(key);
    } catch (_) {}
  }
  Future<void> clear() => _clear();
  Iterable<dynamic> get keys => _keys();
  Iterable<dynamic> get values => _values();
  bool containsKey(Object? key) => _containsKey(key);
  int get length => _length();
  Stream<BoxEvent> watch() => _watch();
}
