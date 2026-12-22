import 'app_logger.dart';

/// In-app support channel (D12): a bug report the user writes, previews,
/// and explicitly consents to send — instead of the old one-tap log upload
/// with no note, no category, and no chance to see what context rides
/// along.
///
/// This file is the pure half: sanitising, the consent gate, and the
/// anti-spam cooldown. The screen and the upload live elsewhere, so every
/// rule here is unit-testable without a device or a network.

/// What the report is about. The wire name prefixes the note that reaches
/// the intake Worker, so triage can sort without opening the log.
enum SupportCategory { bug, crash, playback, reader, other }

extension SupportCategoryWire on SupportCategory {
  String get wireName => switch (this) {
        SupportCategory.bug => 'bug',
        SupportCategory.crash => 'crash',
        SupportCategory.playback => 'playback',
        SupportCategory.reader => 'reader',
        SupportCategory.other => 'other',
      };
}

/// Hard cap on the free-text note. Long enough to describe a bug, short
/// enough that the intake query parameter stays sane and a pasted log
/// cannot ride in through the note field.
const int supportNoteMaxLength = 1000;

/// Minimum gap between two sent reports from one device. A stuck button
/// or an impatient double-tap must not flood the intake; a real second
/// bug a minute later still goes through.
const Duration supportSendCooldown = Duration(seconds: 60);

/// The non-identifying context a report may carry: app version/build,
/// device model class, form factor, UI locale. Nothing account-shaped —
/// no email, no user id, no profile name — by construction: there is no
/// field here that could hold one.
class SupportContext {
  const SupportContext({
    required this.appVersion,
    required this.build,
    required this.device,
    required this.form,
    required this.locale,
  });

  final String appVersion;
  final String build;
  final String device;
  final String form;
  final String locale;

  /// Allowlisted, capped, redacted key/value pairs for preview and for
  /// the share-sheet text. Empty values are dropped, never sent blank.
  Map<String, String> toMap() {
    final raw = <String, String>{
      'app': build.isEmpty ? appVersion : '$appVersion+$build',
      'device': device,
      'form': form,
      'locale': locale,
    };
    final out = <String, String>{};
    for (final entry in raw.entries) {
      final value = _clean(entry.value, 120);
      if (value.isNotEmpty) out[entry.key] = value;
    }
    return out;
  }
}

/// One report as the user composed it.
class SupportReportDraft {
  const SupportReportDraft({
    required this.category,
    required this.note,
    required this.includeLogs,
    required this.context,
  });

  final SupportCategory category;
  final String note;

  /// Explicit consent to attach the diagnostic log and the context
  /// above. Without it only the user's own note may upload (the
  /// note-only path); the log and context stay on the device.
  final bool includeLogs;

  final SupportContext context;

  /// The note after redaction, control-character stripping, and the
  /// length cap. This — never the raw field — is what may be sent.
  String get sanitizedNote => _clean(note, supportNoteMaxLength);

  /// Upload is allowed with explicit log consent (a category plus a
  /// log is a useful report even with no note), or note-only: the
  /// user's own words with no log and no context attached. An empty
  /// note without consent would send nothing but a category, so it
  /// stays blocked.
  bool get canUpload => includeLogs || sanitizedNote.isNotEmpty;

  /// Exactly what rides the wire, matching the consent switch text
  /// ("attach the in-app log and the context above"): both follow
  /// [includeLogs], never one without the other, never silently on.
  /// The screen must pass these to the upload service as-is; the
  /// service redacts the log and note before sending (scrubbed wire
  /// payload = previewed payload).
  bool get wireIncludeLog => includeLogs;
  bool get wireIncludeContext => includeLogs;

  /// Note as it reaches the intake Worker, category-prefixed for triage.
  String get noteForWorker {
    final clean = sanitizedNote;
    return clean.isEmpty
        ? '[${category.wireName}]'
        : '[${category.wireName}] $clean';
  }

  /// Plain-text report for the share sheet / clipboard path (no consent
  /// needed: the user picks the destination themselves). Contains the
  /// same redacted note and context the preview showed — nothing more.
  String shareText() {
    final lines = <String>[
      'Hutatsu support report',
      'category: ${category.wireName}',
      for (final entry in context.toMap().entries)
        '${entry.key}: ${entry.value}',
      if (sanitizedNote.isNotEmpty) 'note: $sanitizedNote',
    ];
    return lines.join('\n');
  }
}

/// Anti-spam gate over the persisted last-sent timestamp.
class SupportSendGate {
  SupportSendGate._();

  static bool canSendAt({required int? lastSentMs, required int nowMs}) {
    if (lastSentMs == null) return true;
    // A clock that moved backwards must not lock the user out forever.
    if (nowMs < lastSentMs) return true;
    return nowMs - lastSentMs >= supportSendCooldown.inMilliseconds;
  }

  static int cooldownRemainingSeconds({
    required int? lastSentMs,
    required int nowMs,
  }) {
    if (canSendAt(lastSentMs: lastSentMs, nowMs: nowMs)) return 0;
    final remainingMs =
        supportSendCooldown.inMilliseconds - (nowMs - lastSentMs!);
    return (remainingMs / 1000).ceil();
  }
}

String _clean(String value, int maxLength) {
  var out = AppLogger.redact(value);
  // Control characters (newlines included) collapse to single spaces:
  // the note rides in a query parameter and a Discord message, where a
  // crafted newline could fake extra fields.
  out = out.replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ');
  out = out.replaceAll(RegExp(r' {2,}'), ' ').trim();
  if (out.length > maxLength) out = out.substring(0, maxLength).trim();
  return out;
}

/// Fail-closed send gate (AY19): incognito on, or identity not loaded
/// for the current user, blocks uploading a report outright — the
/// note is the user's own words about what they were watching, so it
/// must not leave the device from a private or unloaded-identity
/// session. Sharing text the user picks a destination for stays
/// available; only the upload is gated.
bool supportSendBlocked({
  required bool incognitoOn,
  required bool identityLoaded,
}) =>
    incognitoOn || !identityLoaded;
