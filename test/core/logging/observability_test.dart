// Ronde 24: observabilitas — breadcrumb Crashlytics + BlocObserver +
// context: terstruktur. Mengunci:
// 1. Hanya 4 key yang disetujui owner (mode, ekosistem, tahap boot, nama
//    rute), nilai statis/enum saja; nilai di luar allowlist dibuang, tidak
//    pernah dikirim. Id sumber/judul/query/URL tidak pernah muncul.
// 2. BlocObserver mencatat nama tipe saja, tanpa isi state/event/error,
//    dengan dedupe + cap sesi; transisi se-tipe tidak dicatat.
// 3. context: menghasilkan baris yang sama dengan prefix [tag] manual,
//    tanpa double-tag; jumlah situs termigrasi/sisa terkunci.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/logging/observability.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Notes {
  final List<String> notes = [];
  final List<(String, String)> keys = [];

  void install() {
    Observability.overrideSinksForTest(
      note: notes.add,
      setKey: (k, v) => keys.add((k, v)),
    );
  }
}

sealed class _State {
  const _State(this.secret);
  final String secret;
}

class _Loading extends _State {
  const _Loading(super.secret);
}

class _Loaded extends _State {
  const _Loaded(super.secret);
}

class _TestCubit extends Cubit<_State> {
  _TestCubit() : super(const _Loading('SECRET-STATE'));
  void load() => emit(const _Loaded('SECRET-STATE'));
  void refresh() => emit(const _Loaded('SECRET-STATE-2'));
  void back() => emit(const _Loading('SECRET-STATE'));
}

sealed class _Event {
  const _Event(this.secret);
  final String secret;
}

class _Fetch extends _Event {
  const _Fetch(super.secret);
}

class _TestBloc extends Bloc<_Event, _State> {
  _TestBloc() : super(const _Loading('SECRET-STATE')) {
    on<_Fetch>((event, emit) => emit(_Loaded(event.secret)));
  }
}

MaterialPageRoute<void> _route(String? name) => MaterialPageRoute<void>(
  builder: (_) => const SizedBox(),
  settings: RouteSettings(name: name),
);

void main() {
  late _Notes sink;

  setUp(() {
    sink = _Notes()..install();
  });
  tearDown(Observability.resetSinksForTest);

  group('owner-approved keys only', () {
    test('the approved set is exactly the four owner keys', () {
      expect(Observability.approvedKeys, {
        'mode',
        'ecosystem',
        'boot_stage',
        'route',
      });
    });

    test('mode/ecosystem/boot_stage/route emit key + breadcrumb', () {
      Observability.mode('manga');
      Observability.ecosystem('Mihon');
      Observability.bootStage('supabase', 'completed');
      Observability.route('/player');
      expect(sink.keys, [
        ('mode', 'manga'),
        ('ecosystem', 'Mihon'),
        ('boot_stage', 'supabase'),
        ('route', '/player'),
      ]);
      expect(sink.notes, [
        'mode=manga',
        'ecosystem=Mihon',
        'boot_stage=supabase:completed',
        'route=/player',
      ]);
    });

    test('values outside the allowlists are dropped, never sent', () {
      Observability.mode('SECRET');
      Observability.mode('user@example.com');
      Observability.ecosystem('ani:SECRET-ID');
      Observability.ecosystem('https://example.com/?token=SECRET');
      Observability.bootStage('SECRET', 'completed');
      Observability.bootStage('firebase', 'SECRET');
      Observability.route(null);
      Observability.route('/detail/12345');
      Observability.route('/search?q=SECRET');
      Observability.route('SECRET TITLE');
      Observability.route('/');
      // Slug/id-shaped strings are NOT table names: the closed set
      // rejects them even though they look like static route names.
      Observability.route('/12345');
      Observability.route('/secret-title-slug');
      Observability.route('/home');
      Observability.route('/cover'); // table constant, but unnamed
      expect(sink.keys, isEmpty);
      expect(sink.notes, isEmpty);
    });

    test('every enum-shaped value the app can produce is accepted', () {
      for (final m in ['anime', 'manga', 'novel']) {
        Observability.mode(m);
      }
      for (final s in [
        'firebase',
        'appleTv',
        'offlineProbe',
        'mediaKit',
        'hiveSplashBox',
        'supabase',
      ]) {
        for (final p in ['running', 'completed', 'failed']) {
          Observability.bootStage(s, p);
        }
      }
      expect(sink.keys.where((k) => k.$1 == 'mode'), hasLength(3));
      expect(sink.keys.where((k) => k.$1 == 'boot_stage'), hasLength(18));
    });
  });

  group('ecosystem from source id (id itself never emitted)', () {
    test('prefix mapping matches SourceRepository.ecosystemTag', () {
      const samples = {
        'cs:SECRET': 'CS',
        'ani:SECRET': 'Ani',
        'mihon:SECRET': 'Mihon',
        'lnr:SECRET': 'LNReader',
        'mg:SECRET': 'Mangayomi',
      };
      samples.forEach((id, tag) {
        expect(Observability.ecosystemTagFor(SourceId(id)), tag);
        expect(SourceRepository.ecosystemTag(EntityId(id)), tag);
      });
      // The two cases ecosystemTag leaves unmarked get static names here.
      expect(SourceRepository.ecosystemTag(EntityId('stremio')), isNull);
      expect(Observability.ecosystemTagFor(SourceId('stremio')), 'Stremio');
      expect(SourceRepository.ecosystemTag(EntityId('allanime')), isNull);
      expect(Observability.ecosystemTagFor(SourceId('allanime')), 'own');
      // Documented fallback, semantics unchanged: empty/unknown/future
      // ids also tag as `own` (only the tag is ever emitted).
      expect(Observability.ecosystemTagFor(SourceId('')), 'own');
      expect(Observability.ecosystemTagFor(SourceId('future:SECRET')), 'own');
      expect(Observability.ecosystemTagFor(SourceId('unknown')), 'own');
    });

    test('ecosystemForSource emits only the tag', () {
      Observability.ecosystemForSource(SourceId('ani:SECRET-ID'));
      expect(sink.keys, [('ecosystem', 'Ani')]);
      expect(sink.notes, ['ecosystem=Ani']);
      expect(sink.notes.join(), isNot(contains('SECRET')));
    });
  });

  group('AppBlocObserver records type names only', () {
    test('state-type change is noted without state contents', () async {
      final previous = Bloc.observer;
      Bloc.observer = AppBlocObserver();
      addTearDown(() => Bloc.observer = previous);
      final cubit = _TestCubit();
      cubit.load();
      cubit.refresh(); // same type: not a transition, no note
      expect(sink.notes, ['bloc_change=_TestCubit:_Loading>_Loaded']);
      expect(sink.notes.join(), isNot(contains('SECRET')));
      expect(sink.keys, isEmpty, reason: 'no custom key beyond the four');
      await cubit.close();
    });

    test('event type is noted without event contents', () async {
      final previous = Bloc.observer;
      Bloc.observer = AppBlocObserver();
      addTearDown(() => Bloc.observer = previous);
      final bloc = _TestBloc()..add(const _Fetch('SECRET-QUERY'));
      await bloc.stream.first;
      expect(
        sink.notes,
        containsAll([
          'bloc_event=_TestBloc:_Fetch',
          'bloc_change=_TestBloc:_Loading>_Loaded',
        ]),
      );
      expect(sink.notes.join(), isNot(contains('SECRET')));
      await bloc.close();
    });

    test('error type is noted without the error message', () {
      final observer = AppBlocObserver();
      final cubit = _TestCubit();
      observer.onError(cubit, StateError('SECRET-TITLE'), StackTrace.empty);
      expect(sink.notes, ['bloc_error=_TestCubit:StateError']);
      expect(sink.notes.join(), isNot(contains('SECRET')));
    });

    test('identical consecutive errors are always noted, never deduped', () {
      final observer = AppBlocObserver();
      final cubit = _TestCubit();
      observer.onError(cubit, StateError('SECRET-1'), StackTrace.empty);
      observer.onError(cubit, StateError('SECRET-2'), StackTrace.empty);
      observer.onError(cubit, StateError('SECRET-3'), StackTrace.empty);
      expect(sink.notes, [
        'bloc_error=_TestCubit:StateError',
        'bloc_error=_TestCubit:StateError',
        'bloc_error=_TestCubit:StateError',
      ]);
      expect(sink.notes.join(), isNot(contains('SECRET')));
    });

    test('consecutive duplicates collapse and notes are capped', () async {
      final previous = Bloc.observer;
      Bloc.observer = AppBlocObserver();
      addTearDown(() => Bloc.observer = previous);
      final cubit = _TestCubit();
      for (var i = 0; i < 200; i++) {
        cubit.load();
        cubit.back();
      }
      // Literal on purpose: raising the cap must fail this test, not
      // silently follow the constant.
      expect(AppBlocObserver.maxTransitionNotes, 128);
      expect(sink.notes, hasLength(128));
      await cubit.close();
    });
  });

  group('route closed set (anti-drift vs route table)', () {
    test('exactly the 63 stamped table names are accepted', () {
      final table = RegExp(r"static const String \w+ = '(/[^']*)';")
          .allMatches(
            File('lib/core/routing/app_routes.dart').readAsStringSync(),
          )
          .map((m) => m.group(1)!)
          .toSet();
      expect(table, hasLength(64));
      final stamped = table.difference({'/cover'});
      expect(stamped, hasLength(63));
      // The duplicated set in observability.dart must not drift.
      final src = File(
        'lib/core/logging/observability.dart',
      ).readAsStringSync();
      final block = RegExp(
        r'_routeNames = \{([^}]*)\}',
        dotAll: true,
      ).firstMatch(src)!.group(1)!;
      final locked = RegExp(
        r"'(/[^']*)'",
      ).allMatches(block).map((m) => m.group(1)!).toSet();
      expect(locked, stamped);
      for (final name in stamped) {
        Observability.route(name);
      }
      expect(sink.keys, hasLength(63));
      expect(sink.keys.map((k) => k.$2).toSet(), stamped);
      expect(sink.notes, hasLength(63));
    });
  });

  group('RouteBreadcrumbObserver', () {
    test('push/pop/replace record static names only', () {
      final observer = RouteBreadcrumbObserver();
      observer.didPush(_route('/search'), null);
      observer.didPush(_route('/player'), _route('/search'));
      observer.didPush(_route(null), _route('/player')); // unnamed: dropped
      observer.didPop(_route('/player'), _route('/search'));
      observer.didReplace(newRoute: _route('/settings'), oldRoute: null);
      expect(sink.notes, [
        'route=/search',
        'route=/player',
        'route=/search',
        'route=/settings',
      ]);
      expect(sink.keys.every((k) => k.$1 == 'route'), isTrue);
    });
  });

  group('context: structured tag', () {
    test('context produces the old [tag] line, never a double tag', () {
      final lines = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) {
        if (message != null) lines.add(message);
      };
      addTearDown(() => debugPrint = original);
      ErrorReporting.debug('gateway opening', context: 'discord');
      ErrorReporting.debug('[discord] gateway opening', context: 'discord');
      ErrorReporting.debug('[discord] gateway opening');
      expect(lines, [
        '[discord] gateway opening',
        '[discord] gateway opening',
        '[discord] gateway opening',
      ]);
    });
  });

  group('source sweep (ronde 24 map)', () {
    final libFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    String codeOf(File f) {
      // Line comments only: stripping block comments eats real code after
      // a `/*` inside a string (injector.dart's '*/*' Accept header),
      // which would blind this sweep in part of that file.
      return f
          .readAsStringSync()
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
    }

    String rel(File f) => f.path.replaceAll(r'\', '/');

    test('CrashReports.note/setKey are called only from observability', () {
      for (final f in libFiles) {
        if (rel(f) == 'lib/core/logging/observability.dart') continue;
        final code = codeOf(f);
        // No '(' required: a tear-off (final f = CrashReports.note;)
        // must be caught too, not just a direct call.
        expect(code, isNot(contains('CrashReports.note')), reason: rel(f));
        expect(code, isNot(contains('CrashReports.setKey')), reason: rel(f));
      }
    });

    test('Bloc.observer is installed exactly once, at boot', () {
      final found = <String>[];
      for (final f in libFiles) {
        if (codeOf(f).contains('Bloc.observer =')) found.add(rel(f));
      }
      expect(found, ['lib/core/boot/app_boot.dart']);
    });

    test('Observability call sites use only the approved entry points', () {
      const allowed = {
        'mode',
        'ecosystemForSource',
        'bootStage',
        'detailFunnel',
      };
      // No '(' required: tear-offs of entry points are caught too.
      final pattern = RegExp(r'Observability\.(\w+)');
      for (final f in libFiles) {
        if (rel(f) == 'lib/core/logging/observability.dart') continue;
        for (final m in pattern.allMatches(codeOf(f))) {
          expect(allowed, contains(m.group(1)), reason: rel(f));
          // The funnel breadcrumb may only be emitted by the
          // fail-closed DetailFunnel gate, never directly by a screen.
          if (m.group(1) == 'detailFunnel') {
            expect(rel(f), 'lib/core/analytics/detail_funnel.dart');
          }
        }
      }
    });

    test('context: migration count and remaining [tag] queue are locked', () {
      var migrated = 0;
      var remainingSingleLine = 0;
      final tagPattern = RegExp(
        r"ErrorReporting\.(?:debug|info|warning|error|log)\(\s*'\[",
      );
      for (final f in libFiles) {
        // Line comments only: the block-comment strip in codeOf eats a
        // real site in injector.dart (a `/*` inside a string), which
        // would undercount by one.
        final code = f
            .readAsStringSync()
            .split('\n')
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        migrated += "context: '".allMatches(code).length;
        remainingSingleLine += tagPattern.allMatches(code).length;
      }
      // Ronde 24 migrated 162 simple [tag] sites (core minus boot/provider/
      // playback/reading/download, plus home/detail/shell/sources/
      // onboarding) to context:. 247 tag-prefixed sites remain (the
      // pattern spans the multiline form too): player (101), zmode (35),
      // provider (29), playback (15), download (12), home (10), tv (8),
      // boot (6), repository (5), discord/detail (4 each), tracker/state
      // (3 each), companion (2), and one each in backup/mihon/aniyomi/
      // cast/logging/anilist/ui/reading/shell/watch_together. The ones in
      // migrated directories are the concatenated/interpolated forms the
      // simple transform deliberately skipped. Migrating more is a later
      // round; update both numbers with the reason, never silently.
      // Ronde 49: +1 migrated (the Nuvio fetch failure line uses
      // context: 'nuvio'); the [tag] queue is unchanged.
      // Ronde 51: +1 migrated (the Seanime fetch failure line uses
      // context: 'seanime'); the [tag] queue is unchanged.
      // Ronde 52: +3 migrated (DEX gate verdict context: 'dexgate' and
      // the two acceptQuarantined failure lines); one [tag] site left
      // the queue in the service rewrite, so 246 remain.
      // Ronde 53 tsundoku twins: +16, so 183.
      // Ronde 54 ireader twins: +16, so 199.
      // Ronde 55: four context sites deleted with the URL logs, so 195.
      // Ronde 58: +1 migrated (Hayase fetch failure, context:
      // 'hayase'); the [tag] queue is unchanged.
      // Ronde 59: +1 migrated (Echo boot-verify failure,
      // context: 'echo'); the [tag] queue is unchanged.
      // Ronde 60: +2 migrated (PushService no-Firebase warning and
      // start-failure logError, both context: 'push'); the [tag]
      // queue is unchanged.
      // Firebase F2: +1 migrated (Analytics gate sync failure,
      // context: 'analytics'); the [tag] queue is unchanged.
      // Firebase F5: +2 migrated (the App Check monitor's single
      // info/logError helper sites, context: 'app-check'); the
      // [tag] queue is unchanged.
      // Firebase F6: +2 migrated (the Performance monitor's single
      // info/logError helper sites, context: 'performance'); the
      // [tag] queue is unchanged.
      // Cloudflare C5: +5 migrated (sync engine run/conflict lines,
      // context: 'sync'; category/group seed failures, contexts
      // 'categories'/'series_groups'); the [tag] queue is unchanged.
      // Detail funnel: +1 migrated (the funnel log failure line,
      // context: 'analytics'); the [tag] queue is unchanged.

      // Firebase F3: +4 migrated (the remote_config_service
      // logError sites above); the [tag] queue is unchanged.
      // Firebase F4 fix: +1 migrated (the push message-handler
      // failure line, context: 'push'); the [tag] queue is
      // unchanged.
      // Wave10: -1 migrated (duplicate log site removed in the
      // B16/B8 semantic dedupe), so 224.
      // W12 fix audit: +1 situs context: dari stack merge gelombang 12
      // (situs migrasi sah), jadi 257; antrean [tag] di bawah +1 juga.
      // Audit R28: +2 situs context: 'source-repo' (kegagalan adapter
      // berkode), jadi 259. Audit R29: +113 situs warning catch
      // 'swallowed <runtimeType>' dengan context: statis, jadi 372;
      // antrean [tag] tidak berubah.
      // Fix CI vc23875: +4 situs warning dari catch kosong yang
      // kini mencatat kegagalannya, jadi 376; fix CI vc23880
      // +11 catch kosong RB5 jadi warning, jadi 387.
      // Fix CI vc23889: +2 situs ErrorReporting.error purge
      // riwayat terjemahan (context: 'translation') dari
      // vc23888, jadi 389.
      // Rotasi RB3 vc23895: +2 situs warning sync yang sama, jadi 391.
      // Rotasi RB4 vc23896: +4 situs warning catch kosong yang kini
      // mencatat kegagalannya (stack durian+yuzu + remoteMode), jadi 395.
      // Rotasi RB1 vc23906: +1 situs debug gateway HELLO malformed
      // bermigrasi, jadi 396.
      // Squash RB5 vc23915: +18 situs context: sah dari stack
      // plum119-336 (catch kosong jadi warning/info ber-context
      // statis, tanpa payload), diukur ulang fix CI vc23915,
      // jadi 414.
      expect(
        migrated,
        414,
      ); // R29 +113, vc23875 +4, vc23880 +11, vc23889 +2, rotasi RB3 +2, rotasi RB4 +4, rotasi RB1 +1, squash RB5 +18.
      // Ronde 54: one new [tag] line in ireader twin, so 248 remain.
      // Ronde 55: the [cloudstream] check-failure line was deleted
      // (it could carry the repo URL), so 247 remain.
      // Ronde 74 fix2: one new [download] line (journal marker
      // unprovable), so 248 remain.
      // Wave9 A3: one new [quality] line (HLS inspector safe
      // summary, no URL), so 249 remain.
      // W12 fix audit: +1 baris [tag] sah dari stack merge
      // gelombang 12, jadi 250 remain.
      // Rotasi RB4 vc23896: +1 baris [tag] sah dari stack gabungan
      // durian+yuzu, jadi 251 remain. Rotasi RB6 vc23901: +2 baris
      // [DefaultRepoSeed] kegagalan seed repo bawaan, jadi 253.
      expect(remainingSingleLine, 253);
    });
  });
}
