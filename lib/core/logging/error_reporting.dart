import 'package:flutter/foundation.dart';

import '../ui/global_messenger.dart';
import 'app_logger.dart';
import 'crash_reports.dart';

/// The single entry point for error handling and logging (ronde 14).
///
/// Before this module there were three scattered ways to say the same thing:
/// `AppLogger.instance.log` / `logError` (71 + 24 sites), raw `debugPrint`
/// (~350 sites, mirrored into the log file by the `debugPrint` wrapper in
/// [bootHutatsu]), and the `logError` + `CrashReports.record` pair in the
/// zone / framework handlers in `app_boot.dart`. Every call site now goes
/// through here; the sinks underneath ([AppLogger], [CrashReports],
/// [showGlobalSnack]) are unchanged.
///
/// NOL PERUBAHAN PERILAKU — output is identical by construction:
/// * [debug] still calls [debugPrint] with the same string, so the boot
///   mirror still lands it in the log file exactly as before.
/// * [info] / [warning] / [error] / [log] forward the same message and
///   level to [AppLogger]; [logError] forwards the same error and stack.
/// * [reportError] does the two steps the zone handlers already did, in the
///   same order: log the error, then record it to Crashlytics with the same
///   `fatal` flag — and it records the RAW error, never the tagged one, so
///   the crash report is byte-identical to before.
/// * [showError] is [showGlobalSnack] under an error name: same toast, same
///   text, same 2-second duration. Only failure notices use it; success and
///   info toasts keep calling [showGlobalSnack] directly.
///
/// [context] is the structured form of the `[tag]` prefix call sites used
/// to bake into the message string (`'[boot] ...'`). When it is given
/// and the message does not already carry a `[tag]`, the line is emitted as
/// `'[context] message'`; when it is absent (or the message already
/// starts with `[`) the message is passed through untouched, so migrated
/// call sites produce exactly the lines they produced before.
///
/// Privacy: nothing here adds user data to a log or a crash report. Text
/// is redacted inside [AppLogger] (emails, keys, JWTs, `token:` values)
/// exactly as before, and [CrashReports.record] sends only the error's
/// runtime type plus stack trace, never its message. Do
/// not pass tokens, content ids, message bodies, or user file paths to
/// these methods unless the call site already did.
class ErrorReporting {
  ErrorReporting._();

  /// Opens the on-disk log (best-effort). Same as `AppLogger.instance.init`.
  static Future<void> init() => AppLogger.instance.init();

  /// Diagnostic trace. Console only at the call site — in production the
  /// boot `debugPrint` wrapper mirrors it into the log file, as before.
  static void debug(String message, {String? context}) {
    debugPrint(_tagged(message, context));
  }

  /// Info line in the log file (level `I`).
  static void info(String message, {String? context}) {
    AppLogger.instance.log(_tagged(message, context));
  }

  /// Warning line in the log file (level `W`).
  static void warning(String message, {String? context}) {
    AppLogger.instance.log(_tagged(message, context), level: 'W');
  }

  /// Error line in the log file (level `E`).
  static void error(String message, {String? context}) {
    AppLogger.instance.log(_tagged(message, context), level: 'E');
  }

  /// Log line with an explicit level (`I`, `W` or `E`). Only for the sites
  /// whose level is a variable, not a literal — everything else uses
  /// [info] / [warning] / [error] so the level is visible at the call site.
  static void log(String message, {String level = 'I', String? context}) {
    AppLogger.instance.log(_tagged(message, context), level: level);
  }

  /// Logs an error object plus its stack to the log file only — the same
  /// as `AppLogger.instance.logError`. Does NOT report to Crashlytics:
  /// most caught errors are expected (offline, bad source, retryable) and
  /// were never reported before. Use [reportError] for the uncaught ones.
  static void logError(Object error, StackTrace? stack, {String? context}) {
    if (context == null || context.isEmpty) {
      AppLogger.instance.logError(error, stack);
    } else {
      AppLogger.instance.logError('[$context] $error', stack);
    }
  }

  /// The uncaught-error pair, now one call: log to the file, then record
  /// to Crashlytics with the same `fatal` flag the zone handlers used.
  /// This is the ONLY path that reports to Crashlytics.
  static void reportError(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
    String? context,
  }) {
    logError(error, stack, context: context);
    CrashReports.record(error, stack, fatal: fatal);
  }

  /// Shows a failure notice to the user. Same toast as [showGlobalSnack].
  static void showError(String message) => showGlobalSnack(message);

  static String _tagged(String message, String? context) {
    if (context == null || context.isEmpty) return message;
    if (message.startsWith('[')) return message;
    return '[$context] $message';
  }
}
