import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/community/comment_moderation.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 5);

  CommentSubmission submit({
    CommentAuthorKind kind = CommentAuthorKind.signedIn,
    String body = 'Episode ini bagus sekali, pacing-nya rapi.',
    int? rating,
    int prior = 10,
    List<DateTime> recent = const [],
    List<String> bodies = const [],
    List<String> blocked = const [],
  }) {
    return evaluateCommentSubmission(
      authorKind: kind,
      body: body,
      rating: rating,
      authorPriorPosts: prior,
      recentPostTimes: recent,
      recentBodies: bodies,
      now: now,
      blockedTerms: blocked,
    );
  }

  ModeratedComment comment({
    CommentState state = CommentState.published,
    String body = 'Komentar yang wajar.',
    bool spoiler = false,
    int? rating,
  }) {
    return ModeratedComment(
      id: 'c1',
      authorId: 'author1',
      displayName: 'Penonton',
      body: body,
      state: state,
      createdAt: now,
      spoiler: spoiler,
      rating: rating,
    );
  }

  group('submission policy', () {
    test('guest and incognito cannot post', () {
      expect(submit(kind: CommentAuthorKind.guest).refusal,
          CommentRefusal.notSignedIn);
      expect(submit(kind: CommentAuthorKind.incognito).refusal,
          CommentRefusal.notSignedIn);
    });

    test('empty, over-cap, unsafe and bad rating are refused', () {
      expect(submit(body: '   ').refusal, CommentRefusal.emptyBody);
      expect(submit(body: 'a' * 2001).refusal, CommentRefusal.bodyTooLong);
      expect(submit(body: 'halo\u202Etersembunyi').refusal,
          CommentRefusal.unsafeText);
      expect(submit(rating: 0).refusal, CommentRefusal.ratingOutOfRange);
      expect(submit(rating: 6).refusal, CommentRefusal.ratingOutOfRange);
      expect(submit(rating: 5).accepted, isTrue);
    });

    test('rate limit and duplicate body are refused', () {
      final recent = [
        for (var i = 0; i < 5; i++) now.subtract(Duration(minutes: i + 1)),
      ];
      expect(submit(recent: recent).refusal, CommentRefusal.rateLimited);
      // Posts outside the window do not count.
      final old = [
        for (var i = 0; i < 5; i++) now.subtract(Duration(minutes: 30 + i)),
      ];
      expect(submit(recent: old).accepted, isTrue);
      expect(
        submit(bodies: ['episode ini BAGUS sekali, pacing-nya rapi.']).refusal,
        CommentRefusal.duplicateBody,
      );
    });

    test('new author, spam shape and blocked term are held, not published',
        () {
      final fresh = submit(prior: 0);
      expect(fresh.held, isTrue);
      expect(fresh.holdReasons, contains('newAuthor'));
      final spammy = submit(
        body: 'cek https://a.example https://b.example https://c.example '
            'https://d.example @satu @dua @tiga @empat @lima @enam',
      );
      expect(spammy.held, isTrue);
      expect(spammy.holdReasons, contains('spamShape'));
      final blocked = submit(blocked: ['judi']);
      expect(blocked.held, isFalse);
      expect(submit(body: 'promo judi online', blocked: ['judi']).held,
          isTrue);
      expect(submit().state, CommentState.published);
    });
  });

  group('moderation state machine', () {
    test('pending approve/reject, reason required, no self-moderation', () {
      final pending = comment(state: CommentState.pending);
      expect(
        pending
            .moderate(
                moderatorId: 'mod1',
                action: ModerationAction.approve,
                now: now)
            .state,
        CommentState.published,
      );
      expect(
        () => pending.moderate(
            moderatorId: 'mod1', action: ModerationAction.reject, now: now),
        throwsStateError,
      );
      expect(
        () => pending.moderate(
            moderatorId: 'author1',
            action: ModerationAction.approve,
            now: now),
        throwsStateError,
      );
      final rejected = pending.moderate(
        moderatorId: 'mod1',
        action: ModerationAction.reject,
        now: now,
        reason: 'spam',
      );
      expect(rejected.state, CommentState.rejected);
      expect(rejected.decisionReason, 'spam');
    });

    test('illegal transitions throw instead of silently passing', () {
      final published = comment();
      expect(
        () => published.moderate(
            moderatorId: 'mod1', action: ModerationAction.approve, now: now),
        throwsStateError,
      );
      final hidden = published.moderate(
        moderatorId: 'mod1',
        action: ModerationAction.hide,
        now: now,
        reason: 'dilaporkan',
      );
      expect(hidden.publicView(), isNull);
      final restored = hidden.moderate(
        moderatorId: 'mod1',
        action: ModerationAction.restore,
        now: now,
      );
      expect(restored.state, CommentState.published);
      expect(restored.decisionReason, isNull);
    });

    test('reports dedupe, self-report refused, threshold auto-hides', () {
      var c = comment();
      expect(
        () => c.report(
            reporterId: 'author1',
            reason: CommentReportReason.spam,
            now: now),
        throwsStateError,
      );
      c = c.report(
          reporterId: 'r1', reason: CommentReportReason.spam, now: now);
      expect(
        () => c.report(
            reporterId: 'r1', reason: CommentReportReason.other, now: now),
        throwsStateError,
      );
      expect(c.state, CommentState.published);
      c = c.report(
          reporterId: 'r2', reason: CommentReportReason.spam, now: now);
      c = c.report(
          reporterId: 'r3', reason: CommentReportReason.harassment, now: now);
      expect(c.state, CommentState.hidden);
      expect(c.body, isNotEmpty, reason: 'auto-hide never deletes');
      expect(c.publicView(), isNull);
    });

    test('appeal exactly once returns to pending, never straight public',
        () {
      final removed = comment().moderate(
        moderatorId: 'mod1',
        action: ModerationAction.remove,
        now: now,
        reason: 'melanggar aturan',
      );
      final appealed = removed.appeal(appellantId: 'author1', now: now);
      expect(appealed.state, CommentState.pending);
      expect(appealed.publicView(), isNull);
      final rejectedAgain = appealed.moderate(
        moderatorId: 'mod2',
        action: ModerationAction.reject,
        now: now,
        reason: 'tetap melanggar',
      );
      expect(
        () => rejectedAgain.appeal(appellantId: 'author1', now: now),
        throwsStateError,
      );
      expect(
        () => removed.appeal(
            appellantId: 'author1',
            now: now.add(const Duration(days: 31))),
        throwsStateError,
      );
      expect(
        () => removed.appeal(appellantId: 'oranglain', now: now),
        throwsStateError,
      );
    });
  });

  group('author edit/delete and public view', () {
    test('edit window, author only, spammy edit re-holds', () {
      final c = comment();
      final edited = c.edit(
        editorId: 'author1',
        newBody: 'Suntingan yang wajar.',
        now: now.add(const Duration(minutes: 5)),
      );
      expect(edited.state, CommentState.published);
      expect(edited.publicView()!.edited, isTrue);
      expect(
        () => c.edit(
            editorId: 'oranglain', newBody: 'x', now: now),
        throwsStateError,
      );
      expect(
        () => c.edit(
            editorId: 'author1',
            newBody: 'terlambat',
            now: now.add(const Duration(minutes: 16))),
        throwsStateError,
      );
      final spammy = c.edit(
        editorId: 'author1',
        newBody: 'https://a.example https://b.example https://c.example '
            'https://d.example @satu @dua @tiga @empat @lima @enam',
        now: now.add(const Duration(minutes: 1)),
      );
      expect(spammy.state, CommentState.pending);
    });

    test('delete is an anonymous tombstone with the body erased', () {
      final deleted = comment().deleteByAuthor(editorId: 'author1');
      expect(deleted.body, isEmpty);
      final view = deleted.publicView()!;
      expect(view.deleted, isTrue);
      expect(view.body, isNull);
      expect(view.displayName, isNull);
      expect(
        () => comment().deleteByAuthor(editorId: 'oranglain'),
        throwsStateError,
      );
    });

    test('spoiler body masked until revealed; non-public states hidden',
        () {
      final c = comment(spoiler: true, body: 'Tokohnya ternyata kembar.');
      expect(c.publicView()!.body, isNull);
      expect(c.publicView()!.spoiler, isTrue);
      expect(c.publicView(revealSpoiler: true)!.body,
          'Tokohnya ternyata kembar.');
      for (final s in [
        CommentState.pending,
        CommentState.hidden,
        CommentState.rejected,
        CommentState.removed,
      ]) {
        expect(comment(state: s).publicView(), isNull, reason: '$s');
      }
    });
  });

  group('strict persistence', () {
    test('round trip keeps state, reports and rating', () {
      final c = comment(rating: 4).report(
        reporterId: 'r1',
        reason: CommentReportReason.spoiler,
        now: now,
      );
      final back = ModeratedComment.fromJson(c.toJson());
      expect(back.state, CommentState.published);
      expect(back.rating, 4);
      expect(back.reports.single.reason, CommentReportReason.spoiler);
      expect(back.toJson().containsKey('email'), isFalse);
    });

    test('unknown state/reason, bad rating and duplicate reports refused',
        () {
      final base = comment().toJson();
      expect(
        () => ModeratedComment.fromJson({...base, 'state': 'viral'}),
        throwsFormatException,
      );
      expect(
        () => ModeratedComment.fromJson({...base, 'rating': 9}),
        throwsFormatException,
      );
      expect(
        () => ModeratedComment.fromJson({
          ...base,
          'reports': [
            {
              'reporterId': 'r1',
              'reason': 'spam',
              'at': now.toIso8601String(),
            },
            {
              'reporterId': 'r1',
              'reason': 'other',
              'at': now.toIso8601String(),
            },
          ],
        }),
        throwsFormatException,
      );
      expect(
        () => ModeratedComment.fromJson({
          ...base,
          'reports': [
            {
              'reporterId': 'r1',
              'reason': 'tidakdikenal',
              'at': now.toIso8601String(),
            },
          ],
        }),
        throwsFormatException,
      );
      expect(
        () => ModeratedComment.fromJson({
          ...base,
          'decidedAt':
              now.subtract(const Duration(days: 1)).toIso8601String(),
        }),
        throwsFormatException,
      );
    });
  });
}
