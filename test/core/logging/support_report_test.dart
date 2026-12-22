import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/logging/support_report.dart';

SupportContext _context() => const SupportContext(
      appVersion: '2.3.7',
      build: '23781',
      device: 'Xiaomi 2209116AG - Android 15 (SDK 35)',
      form: 'phone',
      locale: 'id',
    );

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('support_report');
    Hive.init(dir.path);
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  group('SupportReportDraft', () {
    test('upload needs log consent or a note (AY19 note-only path)', () {
      final without = SupportReportDraft(
        category: SupportCategory.bug,
        note: '',
        includeLogs: false,
        context: _context(),
      );
      final noteOnly = SupportReportDraft(
        category: SupportCategory.bug,
        note: 'player freezes',
        includeLogs: false,
        context: _context(),
      );
      final withConsent = SupportReportDraft(
        category: SupportCategory.bug,
        note: 'player freezes',
        includeLogs: true,
        context: _context(),
      );
      expect(without.canUpload, isFalse);
      expect(noteOnly.canUpload, isTrue);
      expect(noteOnly.wireIncludeLog, isFalse);
      expect(withConsent.canUpload, isTrue);
      expect(withConsent.wireIncludeLog, isTrue);
      expect(withConsent.wireIncludeContext, isTrue);
    });

    test('note is redacted, flattened, and capped before sending', () {
      final draft = SupportReportDraft(
        category: SupportCategory.crash,
        note: 'mail me at a@b.com\ntoken=secret123 ${'x' * 2000}',
        includeLogs: true,
        context: _context(),
      );
      final clean = draft.sanitizedNote;
      expect(clean, isNot(contains('a@b.com')));
      expect(clean, isNot(contains('secret123')));
      expect(clean, isNot(contains('\n')));
      expect(clean.length, lessThanOrEqualTo(supportNoteMaxLength));
      expect(draft.noteForWorker, startsWith('[crash] '));
    });

    test('empty note still carries the category for triage', () {
      final draft = SupportReportDraft(
        category: SupportCategory.playback,
        note: '   ',
        includeLogs: true,
        context: _context(),
      );
      expect(draft.noteForWorker, '[playback]');
    });

    test('context map is allowlisted and drops empty values', () {
      const context = SupportContext(
        appVersion: '2.3.7',
        build: '',
        device: '',
        form: 'tv',
        locale: 'en',
      );
      expect(context.toMap(), {'app': '2.3.7', 'form': 'tv', 'locale': 'en'});
      expect(_context().toMap()['app'], '2.3.7+23781');
    });

    test('share text contains only the previewed fields', () {
      final draft = SupportReportDraft(
        category: SupportCategory.reader,
        note: 'page jumps back',
        includeLogs: false,
        context: _context(),
      );
      final text = draft.shareText();
      expect(text, contains('category: reader'));
      expect(text, contains('app: 2.3.7+23781'));
      expect(text, contains('note: page jumps back'));
      expect(text, isNot(contains('@')));
    });
  });

  group('SupportSendGate', () {
    test('first send and post-cooldown send are allowed', () {
      expect(SupportSendGate.canSendAt(lastSentMs: null, nowMs: 1000), isTrue);
      expect(
        SupportSendGate.canSendAt(lastSentMs: 1000, nowMs: 1000 + 60000),
        isTrue,
      );
    });

    test('inside the cooldown is blocked with remaining seconds', () {
      expect(
        SupportSendGate.canSendAt(lastSentMs: 1000, nowMs: 31000),
        isFalse,
      );
      expect(
        SupportSendGate.cooldownRemainingSeconds(
          lastSentMs: 1000,
          nowMs: 31000,
        ),
        30,
      );
    });

    test('a backwards clock never locks the user out', () {
      expect(SupportSendGate.canSendAt(lastSentMs: 999999, nowMs: 1000), isTrue);
      expect(
        SupportSendGate.cooldownRemainingSeconds(
          lastSentMs: 999999,
          nowMs: 1000,
        ),
        0,
      );
    });
  });

  group('CrashReports consent', () {
    tearDown(() => CrashReports.applyConsent(true));

    test('opting out closes the gate immediately', () async {
      await CrashReports.applyConsent(true);
      expect(CrashReports.consented, isTrue);
      await CrashReports.applyConsent(false);
      expect(CrashReports.consented, isFalse);
      expect(CrashReports.enabled, isFalse);
      // Recording while opted out is a no-op, never a throw.
      CrashReports.record(StateError('x'), StackTrace.current);
      CrashReports.note('breadcrumb');
    });

    test('enable while opted out stays off', () async {
      await CrashReports.applyConsent(false);
      expect(CrashReports.enabled, isFalse);
    });
  });
}
