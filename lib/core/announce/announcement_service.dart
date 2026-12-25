import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../app_config.dart';
import 'announcement.dart';

/// Fetches the developer announcements feed (a public JSON file in the app repo)
/// and records any not-yet-seen announcements that target the running version.
///
/// Read-only and fail-safe: offline, GitHub down, or malformed JSON all resolve
/// to "nothing new" — it never throws and never blocks launch.
class AnnouncementService {
  AnnouncementService(this._dio, this._store);

  final Dio _dio;
  final AnnouncementStore _store;

  /// Fetch + store new announcements. Returns the freshly-arrived ones (newest
  /// first) so the caller can pop the launch sheet; the history list reads from
  /// the store. Returns `[]` on any error.
  Future<List<Announcement>> check() async {
    try {
      final res = await _dio.get<String>(
        kAnnouncementsUrl,
        options: Options(
          // raw.githubusercontent serves .json as text/plain, so take the raw
          // body and decode it ourselves rather than trusting content-type.
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 12),
          sendTimeout: const Duration(seconds: 12),
        ),
      );
      final list = _extractList(res.data).take(AnnouncementCaps.maxFeedItems);
      if (list.isEmpty) return const [];

      final current = _normalize((await PackageInfo.fromPlatform()).version);
      final fresh = <Announcement>[];
      var stamp = DateTime.now().millisecondsSinceEpoch;
      for (final raw in list) {
        if (raw is! Map) continue;
        // One malformed entry never loses the rest of the feed.
        final Announcement? a;
        try {
          a = Announcement.fromJson(raw);
        } catch (_) {
          continue;
        }
        if (a == null) continue;
        if (_store.has(a.id)) continue; // already recorded on a prior run
        await _store.saveNew(a, stamp);
        stamp += 1; // keep insertion order stable for the history list
        if (_targetsVersion(raw, current)) {
          fresh.add(a);
        } else {
          // Out of the target version window → keep it in history but don't pop
          // it (and never pop it later, even after an app update).
          await _store.markSeen(a.id);
        }
      }
      return fresh;
    } catch (_) {
      return const [];
    }
  }

  List<Object?> _extractList(String? body) {
    if (body == null || body.trim().isEmpty) return const [];
    // Checked before decoding: an unbounded feed body is dropped whole,
    // fail-closed, instead of being parsed on every launch.
    if (body.length > AnnouncementCaps.maxFeedBytes) return const [];
    Object? data;
    try {
      data = jsonDecode(body);
    } catch (_) {
      return const [];
    }
    if (data is Map<Object?, Object?> && data['announcements'] is List<Object?>) {
      return data['announcements'] as List<Object?>;
    }
    if (data is List<Object?>) return data;
    return const [];
  }

  /// A version-targeted announcement shows only when the running version is
  /// within [minVersion, maxVersion] (either bound optional).
  ///
  /// A bound that is present must be a strict dotted version string
  /// (optional leading `v`, at most four segments of at most nine
  /// digits, as documented in announcements.json). Anything else —
  /// junk text, a bool/map, a `>=` range, an overflowing segment —
  /// used to normalize to "no bound" (or to 0) and pop the sheet on
  /// every version; it now fails closed: the entry is kept in
  /// history and marked seen, never popped (siklus201). A null or
  /// empty bound stays unbounded, and sane bounds compare exactly
  /// as before. A bounded entry with an unreadable running version
  /// cannot prove it is in window, so it does not pop either.
  bool _targetsVersion(Map<Object?, Object?> raw, String current) {
    final min = _parseBound(raw['minVersion']);
    final max = _parseBound(raw['maxVersion']);
    if (!min.valid || !max.valid) return false;
    if (min.parts == null && max.parts == null) return true;
    if (current.isEmpty) return false;
    if (min.parts != null && _cmp(current, min.parts!) < 0) return false;
    if (max.parts != null && _cmp(current, max.parts!) > 0) return false;
    return true;
  }

  /// Parses one feed bound: `valid` false for a present-but-junk
  /// bound, `parts` null for an absent/empty (unbounded) bound.
  static ({bool valid, List<int>? parts}) _parseBound(Object? raw) {
    if (raw == null) return (valid: true, parts: null);
    if (raw is! String) return (valid: false, parts: null);
    var s = raw.trim();
    if (s.isEmpty) return (valid: true, parts: null);
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    if (!RegExp(r'^\d+(\.\d+){0,3}$').hasMatch(s)) {
      return (valid: false, parts: null);
    }
    final segments = s.split('.');
    if (segments.any((e) => e.length > 9)) {
      return (valid: false, parts: null);
    }
    return (valid: true, parts: segments.map(int.parse).toList());
  }

  /// "v1.6.0+12" → "1.6.0" (digits and dots only).
  static String _normalize(String raw) {
    final m = RegExp(r'(\d+(?:\.\d+)*)').firstMatch(raw.trim());
    return m?.group(1) ?? '';
  }

  /// -1 / 0 / 1 comparison of dotted-int versions.
  static int _cmp(String a, List<int> pb) {
    final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x > y ? 1 : -1;
    }
    return 0;
  }
}
