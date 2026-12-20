import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../app_config.dart';
import '../app_mode.dart';
import '../di/injector.dart';
import '../mode/content_mode_cubit.dart';
import '../platform/platform_info.dart';
import '../repository/source_repository.dart';
import '../zmode/zmode_prefs.dart';
import 'app_logger.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Sends the in-app diagnostic log to the intake Worker
/// (`cloudflare/log-intake/`), which stores it and pings Discord.
///
/// Exists because the log was only ever reachable by asking the person to find
/// Settings, tap Share logs, and send the file somewhere — so in practice a bug
/// report arrived as a screen recording with no log at all.
///
/// Never throws: a failed upload falls back to the share sheet, which is what
/// the button did before.
class LogReportService {
  LogReportService(this._dio);

  final Dio _dio;

  /// True when there is somewhere to send to. False keeps the old share-sheet
  /// behaviour, so a build without the Worker deployed still works.
  bool get configured => kLogIntakeUrl.isNotEmpty;

  /// Sends one support report (D12). Returns the short reference to
  /// show the user, or null if it couldn't be sent.
  ///
  /// Fail-closed defaults: [includeContext] (version/device/form/
  /// mode/source counts) and [includeLog] (the diagnostic log) are
  /// both off unless the user explicitly switched them on for this
  /// report on the support page. The note is the user's own words,
  /// re-redacted and capped here as well as on the page.
  Future<String?> send({
    String note = '',
    bool includeContext = false,
    bool includeLog = false,
  }) async {
    if (!configured) return null;
    final rawLog = includeLog ? AppLogger.instance.contents : '';
    final text = rawLog.trim().isEmpty
        ? 'Hutatsu support report (diagnostic log not included).\n'
        : AppLogger.redact(rawLog);
    var cleanNote = AppLogger.redact(note.trim());
    if (cleanNote.length > 200) cleanNote = cleanNote.substring(0, 200);

    try {
      // Logs are highly repetitive text — this is roughly a tenfold saving,
      // which is the difference between a report costing nothing and a bucket
      // that needs watching.
      final body = gzip.encode(utf8.encode(text));
      final res = await _dio.post<dynamic>(
        '$kLogIntakeUrl/v1/logs',
        data: Stream<List<int>>.fromIterable([body]),
        queryParameters: {
          // A query parameter, not a header: people write these in their own
          // language and HTTP headers are ASCII.
          if (cleanNote.isNotEmpty) 'note': cleanNote,
        },
        options: Options(
          headers: {
            Headers.contentTypeHeader: 'application/gzip',
            Headers.contentLengthHeader: body.length,
            // Version/device context only after explicit opt-in (D12).
            if (includeContext)
              'X-App-Version':
                  kAppBuild.isEmpty ? kAppVersion : '$kAppVersion+$kAppBuild',
            // Every one of these is best-effort. Describing the device must
            // never be the reason a report doesn't arrive.
            if (includeContext) ...await _context(),
          },
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      return refOf(res.data);
    } catch (e) {
      ErrorReporting.debug('[logs] report upload failed: $e');
      return null;
    }
  }

  /// The reference out of the Worker's reply, or null if it answered with
  /// anything else. Tolerant on purpose — a proxy or captive portal can return
  /// 200 with a login page, and that must read as "didn't send", not as a
  /// reference the user is then asked to quote back.
  @visibleForTesting
  static String? refOf(dynamic data) {
    Map<dynamic, dynamic>? map;
    if (data is Map) {
      map = data;
    } else if (data is String) {
      // A captive portal answers 200 with HTML, so this has to survive being
      // handed something that isn't JSON at all.
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) map = decoded;
      } catch (_) {
        return null;
      }
    }
    final ref = map?['ref'];
    if (ref is! String) return null;
    final trimmed = ref.trim();
    // The Worker's format: six characters from a fixed alphabet.
    return RegExp(r'^[0-9A-Z]{4,12}$').hasMatch(trimmed) ? trimmed : null;
  }

  /// What the report says about the device and setup, on top of the log.
  ///
  /// Every field is gathered separately and swallowed on failure: a missing
  /// line in a Discord message costs nothing, a report that never arrives
  /// because a plugin threw costs the whole point of this.
  ///
  /// Nothing identifying goes in — model and device class, never an account,
  /// an id, or anything that would make a 30-day-old report trace to a person.
  Future<Map<String, String>> _context() async {
    final out = <String, String>{};
    void put(String key, String Function() build) {
      try {
        final v = ascii(build());
        if (v.isNotEmpty) out[key] = v;
      } catch (_) {
        /* leave the field out */
      }
    }

    try {
      out['X-Device'] = ascii(await deviceLabel());
    } catch (_) {
      out['X-Device'] = 'unknown';
    }
    put('X-Form', () => sl<AppMode>().isTv ? 'tv' : 'phone');
    put('X-Sources', () => sourcesSummary(
          sl<SourceRepository>().pickableSources.map((s) => s.id).toList(),
        ));
    put(
      'X-Mode',
      () => '${sl<ContentModeCubit>().state.name}'
          '${ZModePrefs.enabled ? ' + zmode' : ''}',
    );
    return out;
  }

  /// HTTP headers are ASCII — a device model with a non-Latin character would
  /// otherwise throw on the way out.
  @visibleForTesting
  static String ascii(String s) =>
      s.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();

  /// How many sources are installed, by ecosystem. Most reports are about a
  /// source, and asking "what have you got installed" every time was a round
  /// trip that told us what the app already knew.
  @visibleForTesting
  static String sourcesSummary(List<EntityId> ids) {
    var js = 0, cs = 0, ani = 0, mihon = 0, lnr = 0, tsun = 0, iread = 0, kota = 0, shos = 0;
    for (final id in ids) {
      if (id.startsWith('cs:')) {
        cs++;
      } else if (id.startsWith('ani:')) {
        ani++;
      } else if (id.startsWith('mihon:')) {
        mihon++;
      } else if (id.startsWith('lnr:')) {
        lnr++;
      } else if (id.startsWith('tsun:')) {
        tsun++;
      } else if (id.startsWith('iread:')) {
        iread++;
      } else if (id.startsWith('kota:')) {
        kota++;
      } else if (id.startsWith('shos:')) {
        shos++;
      } else {
        js++;
      }
    }
    return 'js:$js cs:$cs ani:$ani mihon:$mihon lnr:$lnr tsun:$tsun iread:$iread kota:$kota shos:$shos';
  }

  /// Model and OS, e.g. `Xiaomi 2209116AG - Android 15 (SDK 35)`.
  ///
  /// Separators are plain ASCII on purpose: this rides in an HTTP header, and
  /// [ascii] would strip a nicer '·' and run the words together.
  ///
  /// `Platform.operatingSystemVersion` alone said "android 15", which is no
  /// help at all when half the open bugs are specific to one TV.
  static Future<String> deviceLabel({PlatformInfo? platform}) async {
    try {
      final info = DeviceInfoPlugin();
      if (((platform ?? PlatformInfo.system()).isAndroid)) {
        final a = await info.androidInfo;
        return '${a.manufacturer} ${a.model} - Android '
            '${a.version.release} (SDK ${a.version.sdkInt})';
      }
      if (((platform ?? PlatformInfo.system()).isIos)) {
        final i = await info.iosInfo;
        return '${i.model} - iOS ${i.systemVersion}';
      }
    } catch (_) {
      /* fall through to the plain one */
    }
    try {
      return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    } catch (_) {
      return 'unknown';
    }
  }
}
