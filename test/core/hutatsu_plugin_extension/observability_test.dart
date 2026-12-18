import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

import 'fixture.dart';

// Fixture buatan sendiri, domain .example, nol situs/konten nyata.
final DateTime now = DateTime.utc(2026, 12, 19, 12, 30);

HutatsuExtPluginTelemetryRecordResult rec(
  HutatsuExtPluginTelemetryLedger ledger, {
  HutatsuExtPluginGateContext? ctx,
  String pluginId = 'contoh-film',
  HutatsuExtPluginTelemetryOutcome outcome =
      HutatsuExtPluginTelemetryOutcome.failure,
  HutatsuExtPluginFailureKind kind = HutatsuExtPluginFailureKind.hookError,
  bool nsfw = false,
  DateTime? at,
}) =>
    ledger.record(
      context: ctx ?? context(),
      pluginId: pluginId,
      category: HutatsuExtPluginCategory.film,
      phase: HutatsuExtPluginTelemetryPhase.dispatch,
      outcome: outcome,
      failureKind: kind,
      nsfw: nsfw,
      at: at ?? now,
      now: now,
    );

void main() {
  group('gate fail-closed pencatatan', () {
    test('identitas belum termuat / Kids / incognito: nol tersimpan', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      expect(rec(ledger, ctx: context(identityLoaded: false)),
          HutatsuExtPluginTelemetryRecordResult.droppedIdentityNotLoaded);
      expect(rec(ledger, ctx: context(isKids: true)),
          HutatsuExtPluginTelemetryRecordResult.droppedKids);
      expect(rec(ledger, ctx: context(incognito: true)),
          HutatsuExtPluginTelemetryRecordResult.droppedIncognito);
      expect(ledger.length, 0);
    });

    test('NSFW tanpa toggle dibuang; dengan toggle hanya teredaksi', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      expect(rec(ledger, pluginId: 'dewasa-contoh', nsfw: true),
          HutatsuExtPluginTelemetryRecordResult.droppedNsfwToggleOff);
      expect(ledger.length, 0);
      expect(
          rec(ledger,
              ctx: context(adultToggleEnabled: true),
              pluginId: 'dewasa-contoh',
              nsfw: true),
          HutatsuExtPluginTelemetryRecordResult.recordedRedacted);
      expect(ledger.events.single.pluginId, isNull);
      final text = ledger.serialize(
          context: context(adultToggleEnabled: true), now: now)!;
      expect(text.contains('dewasa-contoh'), isFalse);
    });

    test('id berisi URL/judul/token diredaksi, tidak pernah tersimpan', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      for (final bad in <String>[
        'https://film.example/judul-rahasia?token=abc123',
        'Judul Film Rahasia',
        'api-key-abc123',
        'x',
        '',
      ]) {
        expect(rec(ledger, pluginId: bad),
            HutatsuExtPluginTelemetryRecordResult.recordedRedacted,
            reason: bad);
      }
      final text = ledger.serialize(context: context(), now: now)!;
      expect(text.contains('judul-rahasia'), isFalse);
      expect(text.contains('abc123'), isFalse);
      expect(text.contains('Judul'), isFalse);
      expect(ledger.events.every((e) => e.pluginId == null), isTrue);
    });

    test('kombinasi outcome/kind tidak konsisten dibuang', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      expect(
          rec(ledger,
              outcome: HutatsuExtPluginTelemetryOutcome.success,
              kind: HutatsuExtPluginFailureKind.hookError),
          HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination);
      expect(
          rec(ledger,
              outcome: HutatsuExtPluginTelemetryOutcome.failure,
              kind: HutatsuExtPluginFailureKind.none),
          HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination);
      expect(
          rec(ledger,
              outcome: HutatsuExtPluginTelemetryOutcome.failure,
              kind: HutatsuExtPluginFailureKind.gateBlocked),
          HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination);
      expect(
          rec(ledger,
              outcome: HutatsuExtPluginTelemetryOutcome.blocked,
              kind: HutatsuExtPluginFailureKind.hookError),
          HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination);
      expect(ledger.length, 0);
    });
  });

  group('waktu, cap, retensi', () {
    test('waktu dibucket per jam; masa depan/basi dibuang', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      expect(rec(ledger, at: DateTime.utc(2026, 12, 19, 11, 59, 59)),
          HutatsuExtPluginTelemetryRecordResult.recorded);
      expect(ledger.events.single.hourEpoch,
          DateTime.utc(2026, 12, 19, 11).millisecondsSinceEpoch ~/ 3600000);
      expect(rec(ledger, at: now.add(const Duration(minutes: 6))),
          HutatsuExtPluginTelemetryRecordResult.droppedFuture);
      expect(rec(ledger, at: now.subtract(const Duration(days: 15))),
          HutatsuExtPluginTelemetryRecordResult.droppedStale);
      expect(ledger.length, 1);
    });

    test('cap event membuang tertua; cap plugin meredaksi berlebih', () {
      final ledger =
          HutatsuExtPluginTelemetryLedger(maxEvents: 3, maxPlugins: 2);
      rec(ledger, pluginId: 'plugin-a', at: now.subtract(Duration(hours: 2)));
      rec(ledger, pluginId: 'plugin-b', at: now.subtract(Duration(hours: 3)));
      expect(rec(ledger, pluginId: 'plugin-c'),
          HutatsuExtPluginTelemetryRecordResult.recordedRedacted);
      rec(ledger, pluginId: 'plugin-a');
      expect(ledger.length, 3);
      expect(
          ledger.events.map((e) => e.pluginId),
          isNot(contains('plugin-b')),
          reason: 'event tertua (plugin-b) terbuang saat cap');
    });

    test('retensi memangkas saat laporan; konstruktor di luar batas ditolak',
        () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      rec(ledger, at: now.subtract(const Duration(days: 13)));
      final report = ledger.report(
          context: context(), now: now.add(const Duration(days: 2)));
      expect(report.totalEvents, 0);
      expect(() => HutatsuExtPluginTelemetryLedger(maxEvents: 513),
          throwsArgumentError);
      expect(() => HutatsuExtPluginTelemetryLedger(maxPlugins: 65),
          throwsArgumentError);
      expect(
          () => HutatsuExtPluginTelemetryLedger(
              retention: const Duration(days: 15)),
          throwsArgumentError);
    });

    test('events tak bisa dimutasi; clear dan clearForPlugin bekerja', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      rec(ledger);
      rec(ledger, pluginId: 'plugin-lain');
      expect(() => ledger.events.add(ledger.events.first),
          throwsUnsupportedError);
      ledger.clearForPlugin('contoh-film');
      expect(ledger.length, 1);
      ledger.clear();
      expect(ledger.length, 0);
    });
  });

  group('laporan health jujur', () {
    test('tanpa data: unknown, failureRate null, plugin dikenal tampil', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      final report = ledger.report(
          context: context(),
          knownPluginIds: const <String>['contoh-film', 'https://x.example/'],
          now: now);
      expect(report.suppressed, isFalse);
      expect(report.overallStatus, HutatsuExtPluginHealthStatus.unknown);
      expect(report.entries, hasLength(1));
      expect(report.entries.single.status,
          HutatsuExtPluginHealthStatus.unknown);
      expect(report.entries.single.failureRate, isNull);
      expect(report.redactedEntry, isNull);
    });

    test('sampel <3 tetap unknown walau semua gagal/sukses', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      rec(ledger);
      rec(ledger);
      final entry =
          ledger.report(context: context(), now: now).entries.single;
      expect(entry.total, 2);
      expect(entry.status, HutatsuExtPluginHealthStatus.unknown);
      expect(entry.confidence, HutatsuExtPluginHealthConfidence.low);
    });

    test('healthy/degraded/failing/blocked dari rasio segar', () {
      HutatsuExtPluginHealthStatus statusOf(
          List<HutatsuExtPluginTelemetryOutcome> outcomes) {
        final ledger = HutatsuExtPluginTelemetryLedger();
        for (final outcome in outcomes) {
          rec(ledger,
              outcome: outcome,
              kind: switch (outcome) {
                HutatsuExtPluginTelemetryOutcome.success =>
                  HutatsuExtPluginFailureKind.none,
                HutatsuExtPluginTelemetryOutcome.blocked =>
                  HutatsuExtPluginFailureKind.gateBlocked,
                HutatsuExtPluginTelemetryOutcome.failure =>
                  HutatsuExtPluginFailureKind.hookError,
              });
        }
        return ledger.report(context: context(), now: now).entries.single.status;
      }

      const s = HutatsuExtPluginTelemetryOutcome.success;
      const f = HutatsuExtPluginTelemetryOutcome.failure;
      const b = HutatsuExtPluginTelemetryOutcome.blocked;
      expect(statusOf(<HutatsuExtPluginTelemetryOutcome>[s, s, s, f]),
          HutatsuExtPluginHealthStatus.healthy);
      expect(statusOf(<HutatsuExtPluginTelemetryOutcome>[s, s, f, f]),
          HutatsuExtPluginHealthStatus.degraded);
      expect(statusOf(<HutatsuExtPluginTelemetryOutcome>[f, f, f, f, s]),
          HutatsuExtPluginHealthStatus.failing);
      expect(statusOf(<HutatsuExtPluginTelemetryOutcome>[b, b, s, f]),
          HutatsuExtPluginHealthStatus.blocked);
    });

    test('data basi >7 hari kembali unknown, bukan healthy lama', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      for (var i = 0; i < 5; i++) {
        rec(ledger,
            outcome: HutatsuExtPluginTelemetryOutcome.success,
            kind: HutatsuExtPluginFailureKind.none,
            at: now.subtract(const Duration(days: 8)));
      }
      final report = ledger.report(context: context(), now: now);
      expect(report.entries.single.total, 5);
      expect(report.entries.single.status,
          HutatsuExtPluginHealthStatus.unknown);
      expect(report.overallStatus, HutatsuExtPluginHealthStatus.unknown);
    });

    test('overall adalah status terburuk; agregat per kind benar', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      for (var i = 0; i < 4; i++) {
        rec(ledger,
            pluginId: 'plugin-sehat',
            outcome: HutatsuExtPluginTelemetryOutcome.success,
            kind: HutatsuExtPluginFailureKind.none);
        rec(ledger, pluginId: 'plugin-rusak');
      }
      final report = ledger.report(context: context(), now: now);
      expect(report.overallStatus, HutatsuExtPluginHealthStatus.failing);
      final rusak =
          report.entries.firstWhere((e) => e.pluginId == 'plugin-rusak');
      expect(rusak.byFailureKind[HutatsuExtPluginFailureKind.hookError], 4);
      expect(rusak.lastFailureKind, HutatsuExtPluginFailureKind.hookError);
      expect(rusak.failureRate, 1.0);
      expect(() => rusak.byFailureKind.clear(), throwsUnsupportedError);
    });

    test('laporan tertekan Kids/incognito/identitas: nol bocor', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      rec(ledger);
      for (final ctx in <HutatsuExtPluginGateContext>[
        context(isKids: true),
        context(incognito: true),
        context(identityLoaded: false),
      ]) {
        final report = ledger.report(context: ctx, now: now);
        expect(report.suppressed, isTrue);
        expect(report.totalEvents, 0);
        expect(report.entries, isEmpty);
        expect(report.redactedEntry, isNull);
        expect(ledger.serialize(context: ctx, now: now), isNull);
      }
    });
  });

  group('adapter gate/diagnostik/HTTP', () {
    test('keputusan gate tercatat tanpa nama/URL manifest', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      final m = manifest();
      expect(
          ledger.recordGateDecision(
            context: context(),
            manifest: m,
            mode: HutatsuExtPluginGateMode.runtime,
            decision: const HutatsuExtPluginGateDecision(
                HutatsuExtPluginGateReason.consentMissing, 'pesan bebas'),
            capability: HutatsuExtPluginCapability.search,
            now: now,
          ),
          HutatsuExtPluginTelemetryRecordResult.recorded);
      final event = ledger.events.single;
      expect(event.outcome, HutatsuExtPluginTelemetryOutcome.blocked);
      expect(event.gateReason, HutatsuExtPluginGateReason.consentMissing);
      final text = ledger.serialize(context: context(), now: now)!;
      expect(text.contains('pesan bebas'), isFalse);
      expect(text.contains('film.example'), isFalse);
      expect(text.contains('Contoh Film'), isFalse);
    });

    test('diagnostik plugin lain ditolak; diagnostik sendiri terpetakan', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      final m = manifest();
      expect(
          ledger.recordDiagnostic(
            context: context(),
            manifest: m,
            diagnostic: const HutatsuExtPluginDiagnostic(
                'plugin-lain', HutatsuExtPluginDiagnosticKind.hookTimeout),
            now: now,
          ),
          HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination);
      expect(
          ledger.recordDiagnostic(
            context: context(),
            manifest: m,
            diagnostic: HutatsuExtPluginDiagnostic(
                m.id, HutatsuExtPluginDiagnosticKind.hookTimeout),
            now: now,
          ),
          HutatsuExtPluginTelemetryRecordResult.recorded);
      expect(ledger.events.single.failureKind,
          HutatsuExtPluginFailureKind.hookTimeout);
    });

    test('gateReason asing dan keputusan gate crafted ditolak', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      expect(
          ledger.record(
            context: context(),
            pluginId: 'contoh-film',
            category: HutatsuExtPluginCategory.film,
            phase: HutatsuExtPluginTelemetryPhase.dispatch,
            outcome: HutatsuExtPluginTelemetryOutcome.failure,
            failureKind: HutatsuExtPluginFailureKind.hookError,
            gateReason: HutatsuExtPluginGateReason.consentMissing,
            now: now,
          ),
          HutatsuExtPluginTelemetryRecordResult.droppedInvalidCombination);
      // Keputusan blocked tercatat blocked, bukan success.
      expect(
          ledger.recordGateDecision(
            context: context(),
            manifest: manifest(),
            mode: HutatsuExtPluginGateMode.runtime,
            decision: const HutatsuExtPluginGateDecision(
                HutatsuExtPluginGateReason.consentMissing, 'x'),
            now: now,
          ),
          HutatsuExtPluginTelemetryRecordResult.recorded);
      expect(ledger.events.single.outcome,
          HutatsuExtPluginTelemetryOutcome.blocked);
      final report = ledger.report(
          context: context(),
          knownPluginIds: List<String>.generate(
              5000, (i) => 'plugin-asing-$i'),
          now: now);
      expect(report.entries.length,
          lessThanOrEqualTo(hutatsuExtPluginTelemetryMaxPlugins));
    });

    test('pemetaan HTTP: 429/403 dibedakan, kode mentah tidak disimpan', () {
      expect(hutatsuExtPluginFailureKindForHttpStatus(429),
          HutatsuExtPluginFailureKind.rateLimited);
      expect(hutatsuExtPluginFailureKindForHttpStatus(403),
          HutatsuExtPluginFailureKind.httpBlocked);
      expect(hutatsuExtPluginFailureKindForHttpStatus(404),
          HutatsuExtPluginFailureKind.httpClientError);
      expect(hutatsuExtPluginFailureKindForHttpStatus(503),
          HutatsuExtPluginFailureKind.httpServerError);
      expect(hutatsuExtPluginFailureKindForHttpStatus(200),
          HutatsuExtPluginFailureKind.unknown);
    });
  });

  group('serialisasi ketat', () {
    HutatsuExtPluginTelemetryLedger seeded() {
      final ledger = HutatsuExtPluginTelemetryLedger();
      rec(ledger);
      rec(ledger,
          outcome: HutatsuExtPluginTelemetryOutcome.success,
          kind: HutatsuExtPluginFailureKind.none);
      return ledger;
    }

    test('roundtrip utuh', () {
      final ledger = seeded();
      final text = ledger.serialize(context: context(), now: now)!;
      final parsed = HutatsuExtPluginTelemetryLedger.parse(text,
          context: context(), now: now)!;
      expect(parsed.events, ledger.events);
    });

    test('parse tertekan konteks dan menolak BOM/kunci duplikat', () {
      final text = seeded().serialize(context: context(), now: now)!;
      expect(
          HutatsuExtPluginTelemetryLedger.parse(text,
              context: context(isKids: true), now: now),
          isNull);
      expect(
          HutatsuExtPluginTelemetryLedger.parse('\uFEFF$text',
              context: context(), now: now),
          isNull);
      final duplicate =
          text.replaceFirst('"schemaVersion":1', '"schemaVersion":1,"schemaVersion":1');
      expect(
          HutatsuExtPluginTelemetryLedger.parse(duplicate,
              context: context(), now: now),
          isNull);
    });

    test('field asing/kredensial, enum asing, tipe salah -> null utuh', () {
      final base = jsonDecode(
              seeded().serialize(context: context(), now: now)!)
          as Map<String, Object?>;
      Map<String, Object?> mutated(void Function(Map<String, Object?>) edit) {
        final copy = jsonDecode(jsonEncode(base)) as Map<String, Object?>;
        edit(copy);
        return copy;
      }

      final cases = <Map<String, Object?>>[
        mutated((m) => m['token'] = 'abc'),
        mutated((m) => (m['events'] as List<Object?>).first =
            <String, Object?>{
              ...((m['events'] as List<Object?>).first
                  as Map<String, Object?>),
              'title': 'Judul Rahasia',
            }),
        mutated((m) => ((m['events'] as List<Object?>).first
            as Map<String, Object?>)['failureKind'] = 'judulRahasia'),
        mutated((m) => ((m['events'] as List<Object?>).first
            as Map<String, Object?>)['hourEpoch'] = 1.5),
        mutated((m) => ((m['events'] as List<Object?>).first
            as Map<String, Object?>)['pluginId'] =
            'https://film.example/?token=abc'),
        mutated((m) => ((m['events'] as List<Object?>).first
            as Map<String, Object?>)['hourEpoch'] =
            now.millisecondsSinceEpoch ~/ 3600000 + 5),
        mutated((m) => m['schemaVersion'] = 2),
      ];
      for (final candidate in cases) {
        expect(
            HutatsuExtPluginTelemetryLedger.parse(jsonEncode(candidate),
                context: context(), now: now),
            isNull);
      }
    });

    test('event basi di serialisasi ditolak, bukan setengah dimuat', () {
      final ledger = HutatsuExtPluginTelemetryLedger();
      rec(ledger, at: now.subtract(const Duration(days: 13)));
      final text = ledger.serialize(
          context: context(),
          now: now.subtract(const Duration(days: 13)))!;
      expect(
          HutatsuExtPluginTelemetryLedger.parse(text,
              context: context(), now: now.add(const Duration(days: 2))),
          isNull);
    });
  });
}
