import 'package:home_widget/home_widget.dart';

import 'continue_widget_snapshot.dart';

/// home_widget (pub.dev, BSD-3-Clause) transport seam for the
/// continue-watching home-screen widget.
///
/// The snapshot gate in [ContinueWidgetSnapshot] /
/// `buildContinueWidgetSnapshot` stays the single privacy
/// authority: Kids, incognito, unloaded identity, NSFW or
/// unproven sources and adult-marked titles never produce a
/// titled snapshot. This transport is defense in depth behind
/// that gate, not a second policy: it re-checks the payload
/// shape before anything reaches the plugin's shared storage
/// (`HomeWidgetPreferences` on Android), so a malformed or
/// future payload cannot smuggle identity fields onto the
/// home screen:
///
/// * Only an allowlist of keys is written; anything else in
///   the payload (cover URLs, headers, account ids) is dropped.
/// * `cover`/`source`/`show` survive only on a `titled`
///   payload. Generic/empty payloads write them as null, so a
///   downgrade erases the previous title's identity here too.
/// * An unknown or missing `kind` is treated as `clear`
///   (fail-closed): every key is written null.
/// * Titles are re-capped and control-stripped at this seam.
///
/// Android only for now. iOS home_widget data needs an App
/// Group shared with a widget extension; that provisioning is
/// an owner gate (Apple team / App Group id), so this seam
/// deliberately never calls `HomeWidget.setAppGroupId` and the
/// existing iOS sender stays untouched until the owner
/// provisions it.
typedef HomeWidgetSave = Future<bool?> Function(String id, Object? data);
typedef HomeWidgetUpdate = Future<bool?> Function(String qualifiedAndroidName);

class HomeWidgetTransport {
  const HomeWidgetTransport({HomeWidgetSave? save, HomeWidgetUpdate? update})
    : _save = save ?? _pluginSave,
      _update = update ?? _pluginUpdate;

  final HomeWidgetSave _save;
  final HomeWidgetUpdate _update;

  /// The two Android providers declared in the manifest.
  static const List<String> androidProviders = [
    'com.hutatsu.app.ContinueWidgetWide',
    'com.hutatsu.app.ContinueWidgetSmall',
  ];

  /// Storage keys, namespaced so they can never collide with
  /// another widget's data in the shared preferences file.
  static const String keyPrefix = 'hutatsu_continue_';
  static const List<String> keys = [
    'kind',
    'title',
    'sub',
    'progress',
    'cover',
    'source',
    'show',
  ];

  static Future<bool?> _pluginSave(String id, Object? data) =>
      // deleteFile: false — the cover file is owned by
      // ContinueWidgetService, which deletes it on downgrade;
      // the plugin must never delete files on our behalf.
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
    final titled = kind == 'titled';
    return {
      'kind': kind,
      'title': _cleanText(payload['title']),
      'sub': _cleanText(payload['sub']),
      'progress': _clampProgress(payload['progress']),
      'cover': titled ? _textOrNull(payload['cover']) : null,
      'source': titled ? _textOrNull(payload['source']) : null,
      'show': titled ? _textOrNull(payload['show']) : null,
    };
  }

  static String? _textOrNull(Object? value) =>
      value is String && value.isNotEmpty ? value : null;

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

  static int _clampProgress(Object? value) =>
      value is num ? value.round().clamp(0, 100) : 0;

  /// Writes the sanitized payload, then asks both Android
  /// providers to re-render. A plugin refusal (`false`) throws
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
