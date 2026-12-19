import 'dart:convert';

/// Typed boundary for payloads arriving from JS extension code.
///
/// Extension JS is third-party code: whatever crosses the channel is
/// untrusted data, not a Dart object graph. Before this decoder the
/// host cast blindly (`jsonDecode(raw) as Map<String, Object?>`,
/// `payload['id'] as String`), so a malformed payload failed with a
/// bare cast error deep inside a handler — or worse, a non-JSON leaf
/// (a platform object, a NaN) travelled onward until something else
/// choked on it.
///
/// [decodeJsChannelPayload] is fail-closed: it returns a sanitized
/// JSON-shaped map, or null for anything that is not exactly that.
/// Callers treat null as a malformed message and drop/reject it;
/// no partial payload is ever handed to a handler.

/// A JSON object whose values are JSON-shaped: null, bool, finite
/// num, String, List of the same, or another [JsonMap].
typedef JsonMap = Map<String, Object?>;

/// Deepest nesting accepted. Real channel payloads (fetch/crypto/
/// timer/console) are at most a few levels deep; anything beyond
/// this is a hostile or broken sender, not a request.
const int kJsPayloadMaxDepth = 24;

/// Most nodes (map entries + list items + leaves) accepted in one
/// payload, so a crafted message cannot make the host walk an
/// unbounded structure before rejecting it.
const int kJsPayloadMaxNodes = 8192;

/// Decodes one channel payload into a sanitized [JsonMap], or null
/// when [raw] is not a JSON object.
///
/// Accepts the two shapes the engines actually deliver: an already
/// decoded map (in-process QuickJS hands the object back decoded)
/// and a JSON string (the isolate engine re-encodes so only
/// primitives cross the port; the polling outbox is JSON too).
JsonMap? decodeJsChannelPayload(Object? raw) {
  Object? value = raw;
  if (value is String) {
    try {
      value = jsonDecode(value);
    } on FormatException {
      return null;
    }
  }
  final budget = _Budget();
  final sanitized = _sanitize(value, 0, budget);
  return sanitized is JsonMap ? sanitized : null;
}

class _Budget {
  int nodes = 0;
  bool spend() => ++nodes <= kJsPayloadMaxNodes;
}

/// Returns the sanitized copy of [value], or [_invalid] when any
/// part of it is not JSON-shaped. A sentinel (not null) because
/// null is itself a valid JSON leaf.
const Object _invalid = Object();

Object? _sanitize(Object? value, int depth, _Budget budget) {
  if (!budget.spend()) return _invalid;
  switch (value) {
    case null:
    case bool():
    case String():
      return value;
    case num():
      // NaN/Infinity are not JSON and poison downstream encoders.
      return value.isFinite ? value : _invalid;
    case List():
      if (depth >= kJsPayloadMaxDepth) return _invalid;
      final out = <Object?>[];
      for (final item in value) {
        final clean = _sanitize(item, depth + 1, budget);
        if (identical(clean, _invalid)) return _invalid;
        out.add(clean);
      }
      return out;
    case Map():
      if (depth >= kJsPayloadMaxDepth) return _invalid;
      final out = <String, Object?>{};
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is! String) return _invalid;
        final clean = _sanitize(entry.value, depth + 1, budget);
        if (identical(clean, _invalid)) return _invalid;
        out[key] = clean;
      }
      return out;
    default:
      return _invalid;
  }
}

/// The string at [key], or null when absent or not a string.
/// Wrong-typed fields read as absent, never as a cast error.
String? jsString(JsonMap map, String key) {
  final value = map[key];
  return value is String ? value : null;
}

/// The number at [key], or null when absent or not a number.
num? jsNum(JsonMap map, String key) {
  final value = map[key];
  return value is num ? value : null;
}

/// The bool at [key], or null when absent or not a bool.
bool? jsBool(JsonMap map, String key) {
  final value = map[key];
  return value is bool ? value : null;
}

/// The nested object at [key], or null when absent or not an object.
/// Safe to hand out directly: [decodeJsChannelPayload] already
/// sanitized every nested map into a [JsonMap].
JsonMap? jsMap(JsonMap map, String key) {
  final value = map[key];
  return value is JsonMap ? value : null;
}
