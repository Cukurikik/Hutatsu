import 'package:flutter/foundation.dart';

/// Leaf diagnostic trace: console only at the call site, mirrored
/// into the log file in production by the `debugPrint` wrapper in
/// boot. Lives in its own leaf module so low-level stores (Hive
/// box recovery) can trace without importing the full logging
/// module, which itself reads Hive for crash reports.
void debugLog(String message, {String? context}) {
  debugPrint(taggedDebugMessage(message, context));
}

/// The `[context] message` tagging [debugLog] and the logging
/// module share: a message that already carries a `[tag]` prefix
/// passes through untouched.
String taggedDebugMessage(String message, String? context) {
  if (context == null || context.isEmpty) return message;
  if (message.startsWith('[')) return message;
  return '[$context] $message';
}
