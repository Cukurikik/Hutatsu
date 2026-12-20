/// D10 user comments/reviews + moderation/spam: foundation only.
///
/// This file is the pure core policy for a future comments surface:
/// who may post, what is held for pre-moderation, how reports hide a
/// comment pending review, how a moderator decides, and how an author
/// appeals exactly once. Nothing here publishes anything.
///
/// Deliberately NOT here: any UI, server route, database table, push
/// path or public listing. Turning comments on in production is a
/// moderation + privacy gate for the owner (who moderates, what the
/// public identity is, retention); until then nothing in the app
/// creates these records. There is no age gate and no third-party
/// identity provider in this policy: a signed-in Hutatsu account is
/// the only author kind that may post, guests and incognito sessions
/// are read-only by construction.
///
/// Invariants, all pinned by tests:
///  * Fail closed to *held*, never to published: new authors, link
///    heavy bodies, duplicates and spammy shapes wait in
///    [CommentState.pending] for a human decision.
///  * A moderator can never moderate their own comment, and every
///    reject/hide/remove decision carries a reason.
///  * Reports dedupe per reporter, an author cannot report their own
///    comment, and enough distinct reporters auto-hide (never delete)
///    a published comment pending review.
///  * Deletion is a tombstone: the body is erased, the public view
///    carries no body and no author.
///  * The public view never carries an account id or email; a spoiler
///    body stays masked until the reader explicitly reveals it.
///  * Persistence is strict: unknown states/reasons, out-of-range
///    ratings, over-cap bodies, duplicate reports and impossible
///    timestamp order are refused, never repaired silently.
abstract final class CommentCaps {
  static const int maxBodyLength = 2000;
  static const int maxIdLength = 128;
  static const int maxDisplayNameLength = 60;
  static const int maxLinksBeforeHold = 3;
  static const int maxMentionsBeforeHold = 5;
  static const int minRating = 1;
  static const int maxRating = 5;

  /// First posts of a new author wait for a human (pre-moderation).
  static const int newAuthorHeldPosts = 3;

  /// Distinct reporters needed to auto-hide pending review.
  static const int autoHideReporters = 3;

  /// Rate limit: at most this many posts inside [rateWindow].
  static const int maxPostsPerWindow = 5;
  static const Duration rateWindow = Duration(minutes: 10);

  static const Duration editWindow = Duration(minutes: 15);
  static const Duration appealWindow = Duration(days: 30);
  static const int maxReportsKept = 100;
}

/// Who is trying to post. Only [signedIn] may; the others exist so a
/// caller cannot represent a guest/incognito post as a normal one.
enum CommentAuthorKind { signedIn, guest, incognito }

enum CommentState { pending, published, hidden, rejected, removed, deleted }

enum CommentReportReason { spam, harassment, spoiler, offTopic, other }

enum ModerationAction { approve, reject, hide, remove, restore }

/// Why a submission was refused outright (not merely held).
enum CommentRefusal {
  notSignedIn,
  emptyBody,
  bodyTooLong,
  unsafeText,
  ratingOutOfRange,
  rateLimited,
  duplicateBody,
}

/// Outcome of evaluating a fresh submission.
final class CommentSubmission {
  const CommentSubmission._(this.state, this.refusal, this.holdReasons);

  factory CommentSubmission.held(List<String> reasons) =>
      CommentSubmission._(CommentState.pending, null, List.unmodifiable(reasons));

  factory CommentSubmission.published() =>
      const CommentSubmission._(CommentState.published, null, []);

  factory CommentSubmission.refused(CommentRefusal refusal) =>
      CommentSubmission._(null, refusal, const []);

  /// Null when [refusal] is set.
  final CommentState? state;
  final CommentRefusal? refusal;

  /// Machine-readable reasons a post is held, for the moderator queue.
  final List<String> holdReasons;

  bool get accepted => refusal == null;
  bool get held => state == CommentState.pending;
}

bool _hasUnsafeChars(String text) => text.runes.any(
      (r) =>
          (r < 0x20 && r != 0x0a) ||
          (r >= 0x7f && r <= 0x9f) ||
          r == 0x061c ||
          r == 0x200e ||
          r == 0x200f ||
          (r >= 0x202a && r <= 0x202e) ||
          (r >= 0x2066 && r <= 0x2069) ||
          r == 0xfeff,
    );

final RegExp _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');
final RegExp _linkPattern = RegExp(r'https?://|www\.', caseSensitive: false);
final RegExp _mentionPattern = RegExp(r'@[A-Za-z0-9_]{2,}');

/// Deterministic spam shape score. This only ever *holds* a post for
/// a human; it never deletes or bans by itself.
int commentSpamScore(String body) {
  var score = 0;
  final links = _linkPattern.allMatches(body).length;
  if (links > CommentCaps.maxLinksBeforeHold) score += 2;
  if (_mentionPattern.allMatches(body).length >
      CommentCaps.maxMentionsBeforeHold) {
    score += 1;
  }
  final letters = body.runes.where((r) => (r >= 0x41 && r <= 0x5a) || (r >= 0x61 && r <= 0x7a)).toList();
  if (letters.length >= 20) {
    final upper = letters.where((r) => r >= 0x41 && r <= 0x5a).length;
    if (upper / letters.length > 0.8) score += 1;
  }
  if (RegExp(r'(.)\1{9,}').hasMatch(body)) score += 1;
  if (RegExp(r'(\b\w+\b)(?:\s+\1){4,}', caseSensitive: false).hasMatch(body)) {
    score += 1;
  }
  return score;
}

/// Evaluates a fresh comment/review before it exists as a record.
///
/// [authorPriorPosts] is the author's accepted post count so far,
/// [recentPostTimes] their post instants inside the rate window
/// horizon, [recentBodies] their recent bodies for duplicate checks,
/// and [blockedTerms] a caller-supplied term list (the owner owns
/// that list; this file ships no wordlist of its own).
CommentSubmission evaluateCommentSubmission({
  required CommentAuthorKind authorKind,
  required String body,
  int? rating,
  required int authorPriorPosts,
  required List<DateTime> recentPostTimes,
  required List<String> recentBodies,
  required DateTime now,
  List<String> blockedTerms = const [],
}) {
  if (authorKind != CommentAuthorKind.signedIn) {
    return CommentSubmission.refused(CommentRefusal.notSignedIn);
  }
  final trimmed = body.trim();
  if (trimmed.isEmpty) {
    return CommentSubmission.refused(CommentRefusal.emptyBody);
  }
  if (trimmed.runes.length > CommentCaps.maxBodyLength) {
    return CommentSubmission.refused(CommentRefusal.bodyTooLong);
  }
  if (_hasUnsafeChars(trimmed)) {
    return CommentSubmission.refused(CommentRefusal.unsafeText);
  }
  if (rating != null &&
      (rating < CommentCaps.minRating || rating > CommentCaps.maxRating)) {
    return CommentSubmission.refused(CommentRefusal.ratingOutOfRange);
  }
  final windowStart = now.subtract(CommentCaps.rateWindow);
  final inWindow =
      recentPostTimes.where((t) => t.isAfter(windowStart) && !t.isAfter(now)).length;
  if (inWindow >= CommentCaps.maxPostsPerWindow) {
    return CommentSubmission.refused(CommentRefusal.rateLimited);
  }
  final normalized = trimmed.toLowerCase();
  if (recentBodies.any((b) => b.trim().toLowerCase() == normalized)) {
    return CommentSubmission.refused(CommentRefusal.duplicateBody);
  }
  final holds = <String>[];
  if (authorPriorPosts < CommentCaps.newAuthorHeldPosts) {
    holds.add('newAuthor');
  }
  if (commentSpamScore(trimmed) >= 2) holds.add('spamShape');
  if (blockedTerms.any(
    (t) => t.trim().isNotEmpty && normalized.contains(t.trim().toLowerCase()),
  )) {
    holds.add('blockedTerm');
  }
  return holds.isEmpty
      ? CommentSubmission.published()
      : CommentSubmission.held(holds);
}

/// One report against a comment. Reporter ids are internal only and
/// never appear in the public view.
final class CommentReport {
  const CommentReport({
    required this.reporterId,
    required this.reason,
    required this.at,
  });

  final String reporterId;
  final CommentReportReason reason;
  final DateTime at;
}

/// What a public reader may see. No account id, no email, and a
/// spoiler body is masked unless [revealed] was requested.
final class PublicCommentView {
  const PublicCommentView({
    required this.id,
    required this.displayName,
    required this.body,
    required this.rating,
    required this.spoiler,
    required this.edited,
    required this.deleted,
  });

  final String id;
  final String? displayName;
  final String? body;
  final int? rating;
  final bool spoiler;
  final bool edited;
  final bool deleted;
}

/// A comment/review record plus its moderation state machine.
/// Mutations return a new record or throw [StateError] when the
/// transition is not allowed; nothing transitions silently.
final class ModeratedComment {
  ModeratedComment({
    required this.id,
    required this.authorId,
    required String displayName,
    required String body,
    required this.state,
    required this.createdAt,
    this.rating,
    this.spoiler = false,
    this.editedAt,
    this.decidedAt,
    this.decisionReason,
    this.appealedAt,
    List<CommentReport> reports = const [],
  })  : displayName = _checkedName(displayName),
        body = state == CommentState.deleted ? '' : _checkedBody(body),
        reports = List.unmodifiable(reports) {
    if (!_idPattern.hasMatch(id) || !_idPattern.hasMatch(authorId)) {
      throw ArgumentError('invalid id');
    }
    if (rating != null &&
        (rating! < CommentCaps.minRating || rating! > CommentCaps.maxRating)) {
      throw ArgumentError('rating out of range');
    }
    final reporters = <String>{};
    for (final r in reports) {
      if (!_idPattern.hasMatch(r.reporterId) || !reporters.add(r.reporterId)) {
        throw ArgumentError('duplicate or invalid reporter');
      }
      if (r.reporterId == authorId) {
        throw ArgumentError('author cannot report own comment');
      }
      if (r.at.isBefore(createdAt)) {
        throw ArgumentError('report before creation');
      }
    }
    if (reports.length > CommentCaps.maxReportsKept) {
      throw ArgumentError('too many reports');
    }
    for (final t in [editedAt, decidedAt, appealedAt]) {
      if (t != null && t.isBefore(createdAt)) {
        throw ArgumentError('timestamp before creation');
      }
    }
  }

  final String id;
  final String authorId;
  final String displayName;
  final String body;
  final CommentState state;
  final DateTime createdAt;
  final int? rating;
  final bool spoiler;
  final DateTime? editedAt;
  final DateTime? decidedAt;
  final String? decisionReason;
  final DateTime? appealedAt;
  final List<CommentReport> reports;

  static String _checkedName(String name) {
    final t = name.trim();
    if (t.isEmpty ||
        t.runes.length > CommentCaps.maxDisplayNameLength ||
        _hasUnsafeChars(t)) {
      throw ArgumentError('invalid display name');
    }
    return t;
  }

  static String _checkedBody(String body) {
    final t = body.trim();
    if (t.isEmpty ||
        t.runes.length > CommentCaps.maxBodyLength ||
        _hasUnsafeChars(t)) {
      throw ArgumentError('invalid body');
    }
    return t;
  }

  bool get isPublic => state == CommentState.published;

  ModeratedComment _copy({
    String? body,
    CommentState? state,
    DateTime? editedAt,
    DateTime? decidedAt,
    String? decisionReason,
    DateTime? appealedAt,
    List<CommentReport>? reports,
    bool clearDecision = false,
  }) {
    return ModeratedComment(
      id: id,
      authorId: authorId,
      displayName: displayName,
      body: body ?? this.body,
      state: state ?? this.state,
      createdAt: createdAt,
      rating: rating,
      spoiler: spoiler,
      editedAt: editedAt ?? this.editedAt,
      decidedAt: clearDecision ? null : (decidedAt ?? this.decidedAt),
      decisionReason:
          clearDecision ? null : (decisionReason ?? this.decisionReason),
      appealedAt: appealedAt ?? this.appealedAt,
      reports: reports ?? this.reports,
    );
  }

  /// Author edit: own comment only, inside the edit window, and only
  /// while pending/published. An edit that turns spammy re-holds a
  /// published comment instead of slipping past moderation.
  ModeratedComment edit({
    required String editorId,
    required String newBody,
    required DateTime now,
  }) {
    if (editorId != authorId) throw StateError('only the author may edit');
    if (state != CommentState.pending && state != CommentState.published) {
      throw StateError('comment is not editable in $state');
    }
    if (now.isAfter(createdAt.add(CommentCaps.editWindow))) {
      throw StateError('edit window closed');
    }
    final checked = _checkedBody(newBody);
    final rehold = state == CommentState.published &&
        commentSpamScore(checked) >= 2;
    return _copy(
      body: checked,
      state: rehold ? CommentState.pending : state,
      editedAt: now,
    );
  }

  /// Author deletion: tombstone, body erased, from any live state.
  ModeratedComment deleteByAuthor({required String editorId}) {
    if (editorId != authorId) throw StateError('only the author may delete');
    if (state == CommentState.deleted) return this;
    return _copy(body: '', state: CommentState.deleted);
  }

  /// Adds a report. Duplicate reporters and self-reports are refused.
  /// Reaching the distinct-reporter threshold auto-hides a published
  /// comment pending human review; it never deletes it.
  ModeratedComment report({
    required String reporterId,
    required CommentReportReason reason,
    required DateTime now,
  }) {
    if (reporterId == authorId) throw StateError('cannot report own comment');
    if (state == CommentState.deleted ||
        state == CommentState.removed ||
        state == CommentState.rejected) {
      throw StateError('comment is not reportable in $state');
    }
    if (reports.any((r) => r.reporterId == reporterId)) {
      throw StateError('already reported by this reporter');
    }
    final next = [
      ...reports,
      CommentReport(reporterId: reporterId, reason: reason, at: now),
    ];
    final autoHide = state == CommentState.published &&
        next.length >= CommentCaps.autoHideReporters;
    return _copy(
      reports: next,
      state: autoHide ? CommentState.hidden : state,
    );
  }

  /// A moderator decision. The moderator must not be the author, and
  /// reject/hide/remove require a non-empty reason. Restore is the
  /// only way back from hidden/removed, and it clears the decision.
  ModeratedComment moderate({
    required String moderatorId,
    required ModerationAction action,
    required DateTime now,
    String? reason,
  }) {
    if (moderatorId == authorId) {
      throw StateError('moderator cannot moderate own comment');
    }
    final needsReason = action == ModerationAction.reject ||
        action == ModerationAction.hide ||
        action == ModerationAction.remove;
    if (needsReason && (reason == null || reason.trim().isEmpty)) {
      throw StateError('decision reason required');
    }
    final CommentState next = switch ((state, action)) {
      (CommentState.pending, ModerationAction.approve) =>
        CommentState.published,
      (CommentState.pending, ModerationAction.reject) =>
        CommentState.rejected,
      (CommentState.published, ModerationAction.hide) => CommentState.hidden,
      (CommentState.published, ModerationAction.remove) =>
        CommentState.removed,
      (CommentState.hidden, ModerationAction.remove) => CommentState.removed,
      (CommentState.hidden, ModerationAction.restore) =>
        CommentState.published,
      (CommentState.removed, ModerationAction.restore) =>
        CommentState.published,
      _ => throw StateError('cannot $action a comment in $state'),
    };
    if (action == ModerationAction.restore) {
      return _copy(state: next, clearDecision: true);
    }
    return _copy(state: next, decidedAt: now, decisionReason: reason?.trim());
  }

  /// Author appeal of a reject/remove: exactly once, inside the
  /// appeal window. A successful appeal returns the comment to the
  /// pending queue for a fresh human decision; it does not publish.
  ModeratedComment appeal({required String appellantId, required DateTime now}) {
    if (appellantId != authorId) throw StateError('only the author may appeal');
    if (state != CommentState.rejected && state != CommentState.removed) {
      throw StateError('nothing to appeal in $state');
    }
    if (appealedAt != null) throw StateError('already appealed once');
    final decided = decidedAt;
    if (decided == null || now.isAfter(decided.add(CommentCaps.appealWindow))) {
      throw StateError('appeal window closed');
    }
    return _copy(
      state: CommentState.pending,
      appealedAt: now,
      clearDecision: true,
    );
  }

  /// Public projection, or null when the comment must not be shown
  /// at all (pending/hidden/rejected/removed). Deleted comments show
  /// as an anonymous tombstone so threads keep their shape.
  PublicCommentView? publicView({bool revealSpoiler = false}) {
    if (state == CommentState.deleted) {
      return PublicCommentView(
        id: id,
        displayName: null,
        body: null,
        rating: null,
        spoiler: false,
        edited: false,
        deleted: true,
      );
    }
    if (!isPublic) return null;
    return PublicCommentView(
      id: id,
      displayName: displayName,
      body: spoiler && !revealSpoiler ? null : body,
      rating: rating,
      spoiler: spoiler,
      edited: editedAt != null,
      deleted: false,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'authorId': authorId,
        'displayName': displayName,
        'body': body,
        'state': state.name,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'rating': rating,
        'spoiler': spoiler,
        'editedAt': editedAt?.toUtc().toIso8601String(),
        'decidedAt': decidedAt?.toUtc().toIso8601String(),
        'decisionReason': decisionReason,
        'appealedAt': appealedAt?.toUtc().toIso8601String(),
        'reports': [
          for (final r in reports)
            {
              'reporterId': r.reporterId,
              'reason': r.reason.name,
              'at': r.at.toUtc().toIso8601String(),
            },
        ],
      };

  /// Strict import: anything unrecognized or impossible is refused.
  factory ModeratedComment.fromJson(Map<String, Object?> json) {
    String reqString(String key) {
      final v = json[key];
      if (v is! String) throw FormatException('missing $key');
      return v;
    }

    DateTime? optTime(String key) {
      final v = json[key];
      if (v == null) return null;
      if (v is! String) throw FormatException('bad $key');
      final parsed = DateTime.tryParse(v);
      if (parsed == null) throw FormatException('bad $key');
      return parsed;
    }

    final stateName = reqString('state');
    final state = CommentState.values.where((s) => s.name == stateName);
    if (state.isEmpty) throw const FormatException('unknown state');
    final ratingRaw = json['rating'];
    if (ratingRaw != null && ratingRaw is! int) {
      throw const FormatException('bad rating');
    }
    final spoilerRaw = json['spoiler'];
    if (spoilerRaw is! bool) throw const FormatException('bad spoiler');
    final reportsRaw = json['reports'];
    if (reportsRaw is! List) throw const FormatException('bad reports');
    final reports = <CommentReport>[];
    for (final entry in reportsRaw) {
      if (entry is! Map) throw const FormatException('bad report');
      final map = entry.cast<String, Object?>();
      final reasonName = map['reason'];
      final reason =
          CommentReportReason.values.where((r) => r.name == reasonName);
      final reporter = map['reporterId'];
      final atRaw = map['at'];
      if (reason.isEmpty || reporter is! String || atRaw is! String) {
        throw const FormatException('bad report');
      }
      final at = DateTime.tryParse(atRaw);
      if (at == null) throw const FormatException('bad report time');
      reports.add(CommentReport(
        reporterId: reporter,
        reason: reason.first,
        at: at,
      ));
    }
    final created = optTime('createdAt');
    if (created == null) throw const FormatException('missing createdAt');
    final reasonRaw = json['decisionReason'];
    if (reasonRaw != null && reasonRaw is! String) {
      throw const FormatException('bad decisionReason');
    }
    try {
      return ModeratedComment(
        id: reqString('id'),
        authorId: reqString('authorId'),
        displayName: reqString('displayName'),
        body: reqString('body'),
        state: state.first,
        createdAt: created,
        rating: ratingRaw as int?,
        spoiler: spoilerRaw,
        editedAt: optTime('editedAt'),
        decidedAt: optTime('decidedAt'),
        decisionReason: reasonRaw as String?,
        appealedAt: optTime('appealedAt'),
        reports: reports,
      );
    } on ArgumentError catch (e) {
      throw FormatException('invalid comment: ${e.message}');
    }
  }
}
