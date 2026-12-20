import 'package:home_widget/home_widget.dart';

import 'continue_widget_snapshot.dart' show continueWidgetTitleCap;
import 'home_widget_transport.dart'
    show HomeWidgetSave, HomeWidgetUpdate;

/// home_widget transport seam for the next-episode countdown
/// widget (D7), mirroring [HomeWidgetTransport] for Continue.
///
/// The snapshot gate in `buildNextEpisodeWidgetSnapshot` stays
/// the single privacy authority. This transport is defense in
/// depth behind that gate: it re-checks the payload shape
/// before anything reaches the plugin's shared storage
/// (`HomeWidgetPreferences` on Android, which the native
/// provider reads), so a malformed or future payload cannot
/// smuggle identity fields onto the home screen:
///
/// * Only an allowlist of keys is written; anything else in
///   the payload (source/show ids, urls, account ids) is
///   dropped. This widget never carries a tap identity: its
///   tap only opens the app, where Dart re-gates everything.
/// * An unknown or missing `kind` is treated as `clear`
///   (fail-closed): every key is written null.
/// * `episode`/`airsAtMs` survive only on a generic/titled
///   payload with a plausible future instant; a downgrade to
///   empty/clear erases the previous episode here too.
/// * Titles are re-capped and control-stripped at this seam.
///
/// Android only, like the Continue transport: iOS home_widget
/// data needs an App Group shared with a widget extension,
/// which is an owner provisioning gate, so this seam never
/// calls `HomeWidget.setAppGroupId`.
class NextEpisodeWidgetTransport {
  const NextEpisodeWidgetTransport({
    HomeWidgetSave? save,
    HomeWidgetUpdate? update,
  }) : _save = save ?? _pluginSave,
       _update = update ?? _pluginUpdate;

  final HomeWidgetSave _save;
  final HomeWidgetUpdate _update;

  /// The Android provider declared in the manifest.
  static const List<String> androidProviders = [
    'com.hutatsu.app.NextEpisodeWidgetWide',
  ];

  /// Storage keys, namespaced so they can never collide with
  /// another widget's data in the shared preferences file.
  static const String keyPrefix = 'hutatsu_next_';
  static const List<String> keys = [
    'kind',
    'title',
    'sub',
    'episode',
    'airsAtMs',
  ];

  static Future<bool?> _pluginSave(String id, Object? data) =>
      HomeWidget.saveWidgetData<Object?>(id, data, deleteFile: false);

  static Future<bool?> _pluginUpdate(String qualifiedAndroidName) =>
      HomeWidget.updateWidget(qualifiedAndroidName: qualifiedAndroidName);

  /// The exact key/value set that may reach widget storage for
  /// [payload]. Pure and total: any input maps to a safe set.
  static Map<String, Object?> sanitized(Map<String, Object?> payload) {
    final kind = payload['kind'];
    if (kind != 'titled' && kind != 'generic' && kind != 'empty') {
      // clear, unknown, or malformed: erase everything.
      return {for (final key in keys) key: null};
    }
    final episode = _episodeOrNull(payload['episode']);
    final airsAtMs = _airsAtMsOrNull(payload['airsAtMs']);
    // A countdown line without a plausible episode+instant is
    // a malformed payload, not a schedule: fail closed to the
    // empty shape rather than print a countdown to nothing.
    final live = kind != 'empty' && episode != null && airsAtMs != null;
    return {
      'kind': live ? kind : 'empty',
      'title': _cleanText(payload['title']),
      'sub': _cleanText(payload['sub']),
      'episode': live ? episode : null,
      'airsAtMs': live ? airsAtMs : null,
    };
  }

  static int? _episodeOrNull(Object? value) =>
      value is int && value >= 1 && value <= 99999 ? value : null;

  /// Epoch milliseconds as a decimal string (see the snapshot
  /// payload: a string parses identically on every side).
  /// Only the sane catalogue range survives, mirroring
  /// `ReleaseSchedule`'s 2000..2100 window.
  static String? _airsAtMsOrNull(Object? value) {
    if (value is! String) return null;
    final ms = int.tryParse(value);
    if (ms == null) return null;
    // 2000-01-01 .. 2100-01-01 UTC, in milliseconds.
    if (ms < 946684800000 || ms > 4102444800000) return null;
    return '$ms';
  }

  static String? _cleanText(Object? value) {
    if (value is! String) return null;
    final stripped = value
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (stripped.isEmpty) return null;
    return stripped.length <= continueWidgetTitleCap
        ? stripped
        : stripped.substring(0, continueWidgetTitleCap).trimRight();
  }

  /// Writes the sanitized payload, then asks the Android
  /// provider to re-render. A plugin refusal (`false`) throws
  /// so the service forgets its signature and retries honestly
  /// instead of believing the widget updated.
  Future<void> send(Map<String, Object?> payload) async {
    final data = sanitized(payload);
    for (final key in keys) {
      final ok = await _save('$keyPrefix$key', data[key]);
      if (ok == false) {
        throw StateError('home_widget save refused for $key');
      }
    }
    for (final provider in androidProviders) {
      final ok = await _update(provider);
      if (ok == false) {
        throw StateError('home_widget update refused for $provider');
      }
    }
  }
}
