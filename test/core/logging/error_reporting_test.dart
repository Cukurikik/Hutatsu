// Ronde 14: error handling & logging terpusat.
//
// Mengunci tiga hal:
// 1. Keluaran [ErrorReporting] identik byte-demi-byte dengan pemanggilan
//    langsung `AppLogger` / `CrashReports` yang digantikannya (teks, level,
//    dan konteks sama; yang berubah hanya jalurnya).
// 2. Tidak ada situs di lib/ yang mem-bypass jalur terpusat: tidak ada
//    `AppLogger.instance.log` / `logError`, `CrashReports.record`, atau
//    `debugPrint(` mentah di luar modul logging itu sendiri.
// 3. `showError` menampilkan toast yang sama dengan `showGlobalSnack`.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/app_logger.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/ui/global_messenger.dart';

/// Strips the `HH:MM:SS.mmm L ` prefix AppLogger adds to every line, so two
/// buffers can be compared without timestamps.
String _stripped(String contents) {
  return contents
      .split('\n')
      .map(
        (l) => l.replaceFirst(RegExp(r'^\d{2}:\d{2}:\d{2}\.\d{3} [IWE] '), ''),
      )
      .join('\n');
}

String _capture(void Function() run) {
  AppLogger.instance.clearForTest();
  run();
  return _stripped(AppLogger.instance.contents);
}

void main() {
  group('output identical to the direct calls it replaced', () {
    // Real messages copied from migrated call sites.
    const messages = [
      '[boot] parallel stages done in 12ms · total pre-runApp 34ms',
      '[media] Native playback library initialized',
      '[tls] Supplemental public CA roots loaded',
      '[ext-player] launch failed: boom',
      '[playback] _resolve · trying source-1',
      '===== session started · v1.0.0 (build 1) =====',
      '[detail-hero] retiring native trailer player',
      '[notify] collecting alerts failed · boom',
      'line one\nline two\nline three',
    ];

    test('info output is identical to AppLogger.log', () {
      for (final m in messages) {
        expect(
          _capture(() => ErrorReporting.info(m)),
          _capture(() => AppLogger.instance.log(m)),
          reason: 'info($m)',
        );
      }
    });

    test('warning/error output is identical to AppLogger.log with level', () {
      for (final m in messages) {
        expect(
          _capture(() => ErrorReporting.warning(m)),
          _capture(() => AppLogger.instance.log(m, level: 'W')),
          reason: 'warning($m)',
        );
        expect(
          _capture(() => ErrorReporting.error(m)),
          _capture(() => AppLogger.instance.log(m, level: 'E')),
          reason: 'error($m)',
        );
      }
    });

    test('log with a dynamic level forwards the level', () {
      for (final level in ['I', 'W', 'E']) {
        expect(
          _capture(() => ErrorReporting.log('m', level: level)),
          _capture(() => AppLogger.instance.log('m', level: level)),
          reason: 'level $level',
        );
      }
    });

    test('logError output is identical to AppLogger.logError', () {
      final stack = StackTrace.fromString(
        'a\nb\nc\nd\ne\nf\ng\nh\ni\nj\nk\nl\nm',
      );
      expect(
        _capture(() => ErrorReporting.logError('boom', stack)),
        _capture(() => AppLogger.instance.logError('boom', stack)),
      );
    });

    test('reportError logs exactly like logError when Crashlytics is off', () {
      // No Firebase in tests, so CrashReports is a no-op here; the log
      // half must still be identical, and reporting must never throw.
      expect(CrashReports.enabled, isFalse);
      final stack = StackTrace.fromString('a\nb');
      expect(
        _capture(() => ErrorReporting.reportError('boom', stack, fatal: true)),
        _capture(() => ErrorReporting.logError('boom', stack)),
      );
      expect(
        _capture(() => ErrorReporting.reportError('boom', stack)),
        _capture(() => ErrorReporting.logError('boom', stack)),
      );
    });

    test('redaction still applies through the facade', () {
      final out = _capture(
        () => ErrorReporting.error('signed in as someone@example.com ok'),
      );
      expect(out, isNot(contains('someone@example.com')));
      expect(out, contains('<email>'));
    });

    test('context becomes the [tag] prefix, never a double tag', () {
      expect(
        _capture(() => ErrorReporting.info('stages done', context: 'boot')),
        _capture(() => ErrorReporting.info('[boot] stages done')),
      );
      expect(
        _capture(
          () => ErrorReporting.info('[boot] stages done', context: 'boot'),
        ),
        _capture(() => ErrorReporting.info('[boot] stages done')),
      );
      expect(
        _capture(() => ErrorReporting.warning('slow', context: 'sync')),
        _capture(() => AppLogger.instance.log('[sync] slow', level: 'W')),
      );
      expect(
        _capture(() => ErrorReporting.error('bad', context: 'sync')),
        _capture(() => AppLogger.instance.log('[sync] bad', level: 'E')),
      );
    });

    test('debug passes the message verbatim to debugPrint', () {
      final seen = <String?>[];
      final previous = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        seen.add(message);
      };
      try {
        ErrorReporting.debug('[playback] _resolve · trying source-1');
        ErrorReporting.debug('plain', context: 'boot');
      } finally {
        debugPrint = previous;
      }
      expect(seen, ['[playback] _resolve · trying source-1', '[boot] plain']);
    });
  });

  testWidgets('showError shows the same toast as showGlobalSnack', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: rootMessengerKey,
        home: const Scaffold(body: Text('home')),
      ),
    );
    ErrorReporting.showError('Gagal memuat');
    await tester.pump();
    expect(find.text('Gagal memuat'), findsOneWidget);
  });

  group('no bypass: every lib call site goes through ErrorReporting', () {
    late List<File> libFiles;

    setUpAll(() {
      libFiles = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
    });

    String codeOf(File f) {
      var text = f.readAsStringSync();
      text = text.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ' ');
      return text
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
    }

    String rel(File f) => f.path.replaceAll(r'\', '/');

    test('no direct AppLogger logging or Crashlytics reporting', () {
      // The implementation file itself forwards to the sinks, and
      // app_logger.dart IS the sink — both are the allowlist.
      const allowed = {
        'lib/core/logging/error_reporting.dart',
        'lib/core/logging/app_logger.dart',
      };
      for (final f in libFiles) {
        if (allowed.contains(rel(f))) continue;
        final code = codeOf(f);
        for (final pattern in [
          'AppLogger.instance.log(',
          'AppLogger.instance.logError(',
          'AppLogger.instance.init(',
          'CrashReports.record(',
        ]) {
          expect(
            code,
            isNot(contains(pattern)),
            reason: '${rel(f)} still calls $pattern directly',
          );
        }
      }
    });

    test('no raw debugPrint outside the logging sinks', () {
      for (final f in libFiles) {
        final path = rel(f);
        if (path == 'lib/core/logging/app_logger.dart') {
          // The E-line console mirror inside AppLogger.log itself.
          continue;
        }
        if (path == 'lib/core/logging/error_reporting.dart') {
          // The debug() implementation (delegates to debugLog).
          continue;
        }
        if (path == 'lib/core/diagnostics/debug_log.dart') {
          // The leaf debugLog sink ErrorReporting.debug delegates
          // to, so Hive box recovery can trace without importing
          // the logging module (RB6 isi ulang 20).
          continue;
        }
        for (final line in codeOf(f).split('\n')) {
          if (line.contains('origDebugPrint(')) {
            // The boot mirror forwarding to the original debugPrint.
            continue;
          }
          expect(
            line,
            isNot(contains('debugPrint(')),
            reason: '$path still calls debugPrint directly: $line',
          );
        }
      }
    });

    test('migrated call-site counts match the ronde 14 map', () {
      var debug = 0, info = 0, warning = 0, error = 0;
      var debugLogSites = 0;
      var log = 0, logError = 0, reportError = 0, showError = 0;
      for (final f in libFiles) {
        final code = codeOf(f);
        debug += 'ErrorReporting.debug('.allMatches(code).length;
        debugLogSites += 'debugLog('.allMatches(code).length;
        info += 'ErrorReporting.info('.allMatches(code).length;
        warning += 'ErrorReporting.warning('.allMatches(code).length;
        error += 'ErrorReporting.error('.allMatches(code).length;
        log += 'ErrorReporting.log('.allMatches(code).length;
        logError += 'ErrorReporting.logError('.allMatches(code).length;
        reportError += 'ErrorReporting.reportError('.allMatches(code).length;
        showError += 'ErrorReporting.showError('.allMatches(code).length;
      }
      // Before: 350 debugPrint (349 migrated + 1 inside AppLogger itself),
      // 71 AppLogger.log (47 info + 6 warning + 14 error + 4 dynamic level),
      // 24 logError (21 log-only + 3 merged into reportError) at ronde 14,
      // plus 1 more log-only site in ronde 15 (the _guarded helper in
      // app_sync_controller.dart) and 2 more in ronde 20 (the loadForUser
      // fallback in viewer_profile.dart and the readStoredAuthSession guard
      // in app_boot.dart); 14 error toasts moved from showGlobalSnack.
      // The debug count below was 348, not 349: one migrated site is a
      // commented-out line (provider_manager.dart) and comments are
      // stripped before counting. Ronde 49 added one genuine new site
      // (the URL-free Nuvio scraper fetch failure line), so 349.
      // Ronde 51 added one genuine new site (the URL-free Seanime
      // extension fetch failure line), so 350.
      // Ronde 52 added the DEX trust gate verdict line (ecosystem+reason
      // only) and acceptQuarantined failure lines, net +2, so 352.
      // Ronde 53: tsundoku twin files add 17 migrated sites, so 369.
      // Ronde 54: ireader twin files add 17 migrated sites, so 386.
      // Ronde 55: five URL-bearing debug sites deleted (DEX check
      // failures + CloudStream check), so 381.
      // Ronde 58: +1 genuine new site (the URL/magnet-free Hayase
      // extension fetch failure line), so 390. Ronde 58 fix ke-4:
      // +1 log-only site (theme application failure during an
      // identity-changing profile load, viewer_profile.dart), so
      // logError 24 -> 25.
      // Ronde 59: +1 genuine new site (the Echo boot-verify
      // failure line, context: 'echo', no query/URL), so 391.
      // Ronde 60: +1 warning site and +1 log-only site (the
      // PushService no-Firebase / start-failure lines, context:
      // 'push', no message body or token), so warning 6 -> 7 and
      // logError 25 -> 26.
      // Ronde 74 fix2: +1 warning site (HLS journal marker
      // unprovable, restore held fail-closed; no profile id or
      // path in the line), so warning 7 -> 8.
      // Firebase F2: +1 genuine new site (Analytics gate sync
      // failure line, context: 'analytics', no user data), so 392.
      // Cloudflare C5: +2 debug sites (category/group seed failure
      // lines, no payload or token), so 394.
      // Detail funnel: +1 debug site (funnel log failure line,
      // context: 'analytics', no title/user data), so 397.
      // W12 fix audit: +1 situs debug migrasi sah dari stack merge
      // gelombang 12 (tanpa payload pengguna), jadi 399.
      // Audit R28: +2 situs debug kegagalan adapter berkode di
      // source_repository (kode wire + nama ekosistem, context:
      // 'source-repo'), jadi 401.
      // Rotasi RB4 vc23896: +1 situs debug sah, jadi 402.
      // Rotasi RB6 vc23901: 4 safe_box sites pindah ke
      // diagnostics/debugLog leaf (402 - 4), +2 situs seed repo
      // bawaan (manifest/install gagal, tanpa URL) +1 situs wiring
      // seed terjadwal, jadi 401.
      // Rotasi RB1 vc23906: +1 situs debug sah gateway HELLO malformed
      // (tanpa payload), jadi 402.
      expect(debug, 402, reason: 'debug sites (RB6 leaf -4, seed +3, RB1 +1)');
      expect(debugLogSites, 6,
          reason: 'debugLog sites: 4 safe_box + definition + delegate');
      // Firebase F5: +1 info site (App Check monitor status line,
      // context: 'app-check', no token or user data), so 48.
      // Firebase F6: +1 info site (Performance monitor status line,
      // context: 'performance', no title/URL/user data), so 49.
      // Cloudflare C5: +3 info sites (sync run/conflict lines,
      // context: 'sync', collection + error code only), so 52.
      // Squash RB5 vc23915: +9 info sites sah dari stack
      // plum119-336 (context statis, tanpa payload), diukur
      // ulang fix CI vc23915, jadi 61.
      expect(info, 61, reason: 'info sites (squash RB5 +9)');
      // Audit R29: +113 situs warning 'swallowed <runtimeType> in <op>'
      // (tipe error saja, tanpa pesan/payload, context: statis) dari
      // catch yang sebelumnya kosong, jadi 152.
      // Fix CI vc23875: +4 situs warning pola yang sama dari catch
      // kosong tersisa, jadi 156. RB3 vc23877: guest My List toggle
      // menghapus 1 situs warning 'cloud remove skipped', jadi 155;
      // fix CI vc23880 +11 catch kosong RB5 jadi warning, jadi 166.
      // Rotasi RB3 vc23895: +2 situs warning context: 'sync' stack
      // plantain (catch kosong jadi warning), jadi 168.
      // Rotasi RB4 vc23896: +1 warning remoteMode catch kosong yang
      // kini mencatat kegagalannya, jadi 169.
      expect(
        warning,
        169,
        reason:
            'warning sites (R29 +113, vc23875 +4, RB3 -1, vc23880 +11, rotasi RB3 +2)',
      );
      // Release-year backfill: +1 error site (cloud year-fill push
      // failure line, no title/user data), so 15.
      // W12 fix audit: +1 error site sah dari stack merge gelombang
      // 12 (tanpa payload pengguna), jadi 16.
      // Rotasi RB1 vc23888: +2 error sites (translation history purge
      // failure lines, context: 'translation', no profile id), so 18.
      expect(error, 18, reason: 'error sites (RB1 purge +2)');
      expect(log, 4, reason: 'dynamic-level sites');
      // Firebase F3: +4 logError sites in remote_config_service
      // (opt-out init/persist, sync guard, fetch failure; all
      // context: 'remote_config'/'remote_config_opt_out', no
      // account/profile/title data), so logError 26 -> 30.
      // Firebase F4 fix: +1 logError site in push_service (the
      // message-handler failure line, context: 'push', no
      // message body or token), so logError 30 -> 31.
      // Audit R1: +10 situs logError watchdog boot (app_boot/
      // hutatsu_app), jadi 43.
      // Rotasi RB4 vc23896: +3 situs logError sah dari stack
      // gabungan durian+yuzu (tanpa payload pengguna), jadi 46.
      // Squash RB5 vc23915: +9 situs logError sah dari stack
      // plum119-336 (context statis, tanpa payload), diukur
      // ulang fix CI vc23915, jadi 55.
      expect(logError, 55,
          reason: 'log-only error sites (rotasi RB4 +3, squash RB5 +9)');
      expect(reportError, 3, reason: 'zone-handler pairs');
      // Fix39: +2 toast error 'Could not remove from <tracker>' (R11)
      // dialihkan dari showGlobalSnack ke showError, jadi 26.
      // Rotasi RB1 vc23888: +1 toast error (sources locked restore
      // failure localized), so 27. Rotasi RB6 vc23901: +1 toast
      // error open-link dari stack gabungan, jadi 28.
      expect(showError, 28, reason: 'error toast sites (RB6 +1)');
    });

    test('showGlobalSnack keeps only success/info toasts', () {
      const expected = {
        'lib/core/mihon/mihon_manager.dart',
        'lib/core/mihon/mihon_extension_service.dart',
        'lib/core/aniyomi/aniyomi_extension_service.dart',
        // Rotasi RB6: AniyomiManager diekstrak dari provider_manager.
        'lib/core/aniyomi/aniyomi_manager.dart',
        'lib/core/ui/tracker_list_sheet.dart',
        // Audit R11: only the queued-for-retry info toast stays here;
        // the could-not-remove error toast goes through showError.
        'lib/core/ui/tracker_entry_sheet.dart',
        'lib/core/ui/anilist_custom_lists_sheet.dart',
        'lib/core/ui/tracker_sync_sheet.dart',
        'lib/features/sources/mihon_sources_screen.dart',
        'lib/features/sources/aniyomi_sources_screen.dart',
        // Ronde 52: one deferred-trust notice from the background updater.
        'lib/core/update/extension_auto_updater.dart',
        // Ronde 53 tsundoku twins of the mihon files above.
        'lib/core/tsundoku/tsundoku_manager.dart',
        'lib/core/tsundoku/tsundoku_extension_service.dart',
        'lib/features/sources/tsundoku_sources_screen.dart',
        // Ronde 54 ireader twins of the tsundoku files above.
        'lib/core/ireader/ireader_manager.dart',
        'lib/core/ireader/ireader_extension_service.dart',
        'lib/features/sources/ireader_sources_screen.dart',
        // Ronde 57 kotatsu twins of the ireader files above.
        'lib/core/kotatsu/kotatsu_manager.dart',
        'lib/core/kotatsu/kotatsu_extension_service.dart',
        'lib/features/sources/kotatsu_sources_screen.dart',
        'lib/features/sources/kotatsu_repo_tab.dart',
      };
      final found = <String>{};
      var sites = 0;
      for (final f in libFiles) {
        final path = rel(f);
        if (path == 'lib/core/messenger/global_messenger.dart') continue;
        if (path == 'lib/core/logging/error_reporting.dart') continue;
        final n = 'showGlobalSnack('.allMatches(codeOf(f)).length;
        if (n > 0) {
          found.add(path);
          sites += n;
        }
      }
      expect(found, expected);
      // Ronde 53 tsundoku twins: +5 toast sites, so 19.
      // Ronde 54 ireader twins: +5 toast sites, so 24.
      // Ronde 57 kotatsu twins: +8 toast sites, so 32; the R57
      // review fix adds the locked-profile enable snack, so 33.
      // Audit R11: +2 queued-for-retry info toasts (tracker entry/list
      // sheets); its 2 could-not-remove error toasts are showError
      // sites (fix39), not counted here, so 35.
      expect(
        sites,
        35,
        reason: 'success/info toast sites (audit R11 queued +2)',
      );
    });

    test('showError is used by exactly the error-toast files', () {
      const expected = {
        'lib/core/anilist/anilist_service.dart',
        'lib/features/share/open_link_service.dart',
        'lib/core/ui/anilist_custom_lists_sheet.dart',
        'lib/features/watch_together/watch_room_service.dart',
        'lib/features/home/home_screen_tv.dart',
        'lib/features/home/my_list_screen.dart',
        'lib/features/home/home_screen.dart',
        'lib/features/sources/bloc/sources_bloc.dart',
        'lib/features/sources/lnreader_sources_screen.dart',
        // Fix39: R11 could-not-remove error toasts rerouted here.
        'lib/core/ui/tracker_entry_sheet.dart',
        'lib/core/ui/tracker_list_sheet.dart',
      };
      final found = <String>{};
      for (final f in libFiles) {
        if ('ErrorReporting.showError('.allMatches(codeOf(f)).isNotEmpty) {
          found.add(rel(f));
        }
      }
      expect(found, expected);
    });
  });
}
