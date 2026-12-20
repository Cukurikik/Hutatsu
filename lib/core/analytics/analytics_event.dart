/// BE7: custom Analytics events, allowlist-only.
///
/// There is deliberately no free-form `logEvent(String, Map)` surface for
/// callers: every event Hutatsu can send is a subtype below, built only
/// from enums and booleans. A title, search query, URL, token, account id
/// or profile id cannot be expressed as a parameter, so it cannot leak
/// through this API. [isSafeAnalyticsEvent] re-checks the rendered
/// name/parameters anyway (defense in depth) before anything reaches the
/// SDK, and the fail-closed gate in `analytics.dart` still decides
/// whether collection is open at all (incognito / Kids / unknown identity
/// / opt-out all stay closed).
library;

/// Where a push message reached the app. Coarse delivery bucket only;
/// never a message id or sender.
enum PushEventSource { foreground, background, opened, initial }

sealed class AnalyticsEvent {
  const AnalyticsEvent();

  /// Static snake_case event name, e.g. `push_received`.
  String get name;

  /// Enum/bucket parameters only. Values are short snake_case strings or
  /// small numbers; see [isSafeAnalyticsEvent] for the enforced shape.
  Map<String, Object> get parameters;
}

/// A broadcast push was received (foreground, or drained from the
/// background queue). [hasLink] says only whether the message carried an
/// http(s) action link, never the link itself.
final class PushReceivedEvent extends AnalyticsEvent {
  const PushReceivedEvent({required this.source, required this.hasLink});

  final PushEventSource source;
  final bool hasLink;

  @override
  String get name => 'push_received';

  @override
  Map<String, Object> get parameters => {
    'source': source.name,
    'has_link': hasLink ? 1 : 0,
  };
}

/// The user opened the app from a broadcast push (tray tap, or the tap
/// that cold-launched the app).
final class PushOpenedEvent extends AnalyticsEvent {
  const PushOpenedEvent({required this.source, required this.hasLink});

  final PushEventSource source;
  final bool hasLink;

  @override
  String get name => 'push_opened';

  @override
  Map<String, Object> get parameters => {
    'source': source.name,
    'has_link': hasLink ? 1 : 0,
  };
}

final RegExp _safeName = RegExp(r'^[a-z][a-z0-9_]{0,39}$');
final RegExp _safeValue = RegExp(r'^[a-z][a-z0-9_]{0,31}$');

/// Reserved Firebase event-name prefixes must never be sent as custom
/// events; reject them even though the allowlist cannot produce them.
bool _isReserved(String name) =>
    name.startsWith('firebase_') ||
    name.startsWith('google_') ||
    name.startsWith('ga_');

/// True only for a short snake_case [name] with at most 8 parameters
/// whose keys are snake_case and whose values are short snake_case
/// strings (enum names) or finite numbers in a small bucket range.
/// Anything resembling a title, query, URL or token (spaces, slashes,
/// mixed case, length) fails closed.
bool isSafeAnalyticsEvent(String name, Map<String, Object> parameters) {
  if (!_safeName.hasMatch(name) || _isReserved(name)) return false;
  if (parameters.length > 8) return false;
  for (final entry in parameters.entries) {
    if (!_safeName.hasMatch(entry.key) || _isReserved(entry.key)) {
      return false;
    }
    final value = entry.value;
    if (value is String) {
      if (!_safeValue.hasMatch(value)) return false;
    } else if (value is num) {
      if (!value.isFinite || value < -1000000 || value > 1000000) {
        return false;
      }
    } else {
      return false;
    }
  }
  return true;
}
