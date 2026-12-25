import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import '../../core/hive/safe_box.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

/// Phone remote look-and-feel choices. Defaults apply until [init] has read
/// the box, and stay in place when Hive was never set up (widget tests).
class RemotePrefs extends ChangeNotifier {
  RemotePrefs._();

  /// App-wide singleton; remote widgets listen to it to rebuild on changes.
  static final RemotePrefs instance = RemotePrefs._();

  /// Name of the Hive box that persists these preferences.
  static const String boxName = 'remote_prefs';

  /// Box key holding the [showLabels] bool.
  static const String _labelsKey = 'showLabels';

  /// In-memory value of [showLabels]; labels are shown by default.
  bool _showLabels = true;

  /// Whether remote pills and chips show their names next to the icons.
  bool get showLabels => _showLabels;

  /// Storage is touched only once [init] ran (the remote screen calls it), so
  /// widgets built in tests without Hive keep the in-memory defaults.
  static bool _storage = false;

  /// Opens the prefs box when storage is on. A foreign-typed box that is
  /// already open is left untouched: the whitelist adapters below read it
  /// as missing and write nothing, while dynamic/Object/Object? boxes
  /// stay readable and writable. Plain `Hive.box` throws on a foreign
  /// type, which used to hide a stored choice in a lawful box.
  static Future<bool> _ensureOpen() async {
    if (!_storage) return false;
    if (Hive.isBoxOpen(boxName)) return true;
    try {
      await openBoxSafely(boxName);
      return true;
    } catch (e) {
      ErrorReporting.debug('[RemotePrefs] could not open $boxName ($e)');
      return false;
    }
  }

  static Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final get in <Object? Function(String)>[
      (k) => Hive.box<dynamic>(boxName).get(k),
      (k) => Hive.box<Object?>(boxName).get(k),
      (k) => Hive.box<Object>(boxName).get(k),
    ]) {
      try {
        return get(key);
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  static Future<bool> _putOrFalse(String key, Object? value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final put in <Future<void> Function(String, Object?)>[
      (k, v) => Hive.box<dynamic>(boxName).put(k, v),
      (k, v) => Hive.box<Object?>(boxName).put(k, v),
      (k, v) => Hive.box<Object>(boxName).put(k, v!),
    ]) {
      try {
        await put(key, value);
        return true;
      } catch (_) {
        continue;
      }
    }
    return false;
  }

  /// Loads stored choices; safe to call repeatedly and before Hive exists.
  static Future<void> init() async {
    _storage = true;
    await _ensureOpen();
    final stored = _getOrNull(_labelsKey);
    if (stored is bool && stored != instance._showLabels) {
      instance._showLabels = stored;
      instance.notifyListeners();
    }
  }

  /// Updates [showLabels], notifies listeners right away, then saves it to
  /// the box; a failed save is only logged and the in-memory value is kept.
  Future<void> setShowLabels(bool value) async {
    if (value == _showLabels) return;
    _showLabels = value;
    notifyListeners();
    try {
      await _ensureOpen();
      await _putOrFalse(_labelsKey, value);
    } catch (e) {
      ErrorReporting.debug('[RemotePrefs] could not save $_labelsKey ($e)');
    }
  }

  /// Puts the defaults back between tests.
  @visibleForTesting
  void resetForTest() {
    _showLabels = true;
    notifyListeners();
  }
}

