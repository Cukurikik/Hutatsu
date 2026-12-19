// Ronde 35: typed navigation caller side.
//
// Locks three things:
// 1. Each per-route helper forwards the exact static route name and the
//    identical arguments object (required, optional-omitted as null, and
//    no-arguments routes), so the stamped settings.name behind Analytics
//    screen_view (ronde 13) and the route breadcrumb (ronde 24) cannot
//    drift, and the generic pop result is handed back untouched.
// 2. Replacement helpers forward the result to the replaced route, and
//    the cover route pushed through the helper still lands unnamed via
//    the real table.
// 3. Raw named pushes exist only in app_navigator.dart, and its method
//    set (name, arguments type, required/optional/none) matches the
//    route table exactly, so adding a route without its typed caller
//    fails here.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';

class _Recorder extends NavigatorObserver {
  final pushes = <RouteSettings>[];
  final replaces = <RouteSettings>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes.add(route.settings);
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) replaces.add(newRoute.settings);
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

Future<NavigatorState> _pumpHarness(
  WidgetTester tester,
  _Recorder recorder,
) async {
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: key,
      navigatorObservers: [recorder],
      onGenerateRoute: (settings) {
        // Reader and cover go through the real table: the reader page is
        // the caller's own builder, and cover must stay unnamed.
        if (settings.name == AppRoutes.reader ||
            settings.name == AppRoutes.cover) {
          return AppRoutes.onGenerateRoute(settings);
        }
        if (settings.name == AppRoutes.tvPair) {
          return MaterialPageRoute<bool>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('tv-pair-page')),
          );
        }
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Scaffold(body: Text('page:${settings.name}')),
        );
      },
      home: const Scaffold(body: Text('home')),
    ),
  );
  await tester.pumpAndSettle();
  recorder.pushes.clear();
  recorder.replaces.clear();
  return key.currentState!;
}

void main() {
  group('typed helpers forward name and arguments exactly', () {
    testWidgets('required-arguments route', (tester) async {
      final recorder = _Recorder();
      final nav = await _pumpHarness(tester, recorder);
      final args = TrailerRouteArgs(videoId: 'abc123');
      final pushed = nav.pushTrailer<void>(args);
      await tester.pumpAndSettle();
      expect(find.text('page:/trailer'), findsOneWidget);
      expect(recorder.pushes.single.name, AppRoutes.trailer);
      expect(identical(recorder.pushes.single.arguments, args), isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      await pushed;
    });

    testWidgets('optional-arguments route: omitted is null, given is '
        'identical', (tester) async {
      final recorder = _Recorder();
      final nav = await _pumpHarness(tester, recorder);
      final bare = nav.pushSearch<void>();
      await tester.pumpAndSettle();
      expect(recorder.pushes.single.name, AppRoutes.search);
      expect(recorder.pushes.single.arguments, isNull);
      nav.pop();
      await tester.pumpAndSettle();
      await bare;
      recorder.pushes.clear();
      final args = SearchRouteArgs(initialQuery: 'query');
      final pushed = nav.pushSearch<void>(args);
      await tester.pumpAndSettle();
      expect(recorder.pushes.single.name, AppRoutes.search);
      expect(identical(recorder.pushes.single.arguments, args), isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      await pushed;
    });

    testWidgets('no-arguments route and generic pop result', (tester) async {
      final recorder = _Recorder();
      final nav = await _pumpHarness(tester, recorder);
      final login = nav.pushLogin<void>();
      await tester.pumpAndSettle();
      expect(recorder.pushes.single.name, AppRoutes.login);
      expect(recorder.pushes.single.arguments, isNull);
      nav.pop();
      await tester.pumpAndSettle();
      await login;
      final paired = nav.pushTvPair<bool>();
      await tester.pumpAndSettle();
      expect(find.text('tv-pair-page'), findsOneWidget);
      nav.pop(true);
      await tester.pumpAndSettle();
      expect(await paired, isTrue);
    });

    testWidgets('replacement forwards arguments and result', (tester) async {
      final recorder = _Recorder();
      final nav = await _pumpHarness(tester, recorder);
      final paired = nav.pushTvPair<bool>();
      await tester.pumpAndSettle();
      final args = CompanionRouteArgs(showBack: false);
      final replaced = nav.pushReplacementCompanion<void, bool>(
        args: args,
        result: true,
      );
      await tester.pumpAndSettle();
      expect(await paired, isTrue);
      expect(find.text('page:/companion'), findsOneWidget);
      expect(recorder.replaces.single.name, AppRoutes.companion);
      expect(identical(recorder.replaces.single.arguments, args), isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      await replaced;
    });

    testWidgets('reader is stamped and cover stays unnamed through the '
        'real table', (tester) async {
      final recorder = _Recorder();
      final nav = await _pumpHarness(tester, recorder);
      final args = PageBuilderRouteArgs(
        builder: (_) => const Scaffold(body: Text('reader-page')),
      );
      final pushed = nav.pushReader<void>(args);
      await tester.pumpAndSettle();
      expect(find.text('reader-page'), findsOneWidget);
      expect(recorder.pushes.single.name, AppRoutes.reader);
      expect(identical(recorder.pushes.single.arguments, args), isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      await pushed;
      recorder.pushes.clear();
      final cover = nav.pushCover<void>();
      await tester.pumpAndSettle();
      expect(recorder.pushes.single.name, isNull);
      expect(recorder.pushes.single.arguments, isNull);
      nav.pop();
      await tester.pumpAndSettle();
      await cover;
    });
  });

  group('source sweep (ronde 35 map)', () {
    String codeOf(File f) {
      // Line comments only, as in the ronde 24 sweep: stripping block
      // comments would eat real code after a `/*` inside a string.
      return f
          .readAsStringSync()
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
    }

    test('raw named pushes exist only in app_navigator.dart', () {
      final pattern = RegExp(r'\bpushNamed\b|\bpushReplacementNamed\b');
      final found = <String>[];
      var helperCalls = 0;
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final rel = entity.path.replaceAll(r'\', '/');
        final count = pattern.allMatches(codeOf(entity)).length;
        if (count == 0) continue;
        found.add(rel);
        if (rel == 'lib/core/routing/app_navigator.dart') {
          helperCalls = count;
        }
      }
      expect(found, ['lib/core/routing/app_navigator.dart']);
      // One raw call per helper method: 64 pushes + 64 replacements.
      expect(helperCalls, 128);
    });

    test('helper method set matches the route table exactly', () {
      final table = File('lib/core/routing/app_routes.dart')
          .readAsStringSync();
      final constants = RegExp(r"static const String (\w+) = '([^']+)';")
          .allMatches(table)
          .map((m) => m.group(1)!)
          .toList();
      expect(constants.length, 64);

      // Route -> (kind, arguments type) from the table switch, following
      // fallthrough cases (downloadedChapters/.../mangayomiSourcePrefs).
      final body = table.substring(
        table.indexOf('switch (routeSettings.name)'),
        table.indexOf('static Route<dynamic>? onUnknownRoute'),
      );
      final caseMatches = RegExp(r'\n      case (\w+):').allMatches(body).toList();
      final expected = <String, (String, String?)>{};
      var pending = <String>[];
      for (var i = 0; i < caseMatches.length; i++) {
        final name = caseMatches[i].group(1)!;
        final chunk = body.substring(
          caseMatches[i].end,
          i + 1 < caseMatches.length ? caseMatches[i + 1].start : body.length,
        );
        if (chunk.trim().isEmpty) {
          pending.add(name);
          continue;
        }
        final argType = RegExp(r'args is! (\w+)').firstMatch(chunk)?.group(1);
        final kind = argType == null
            ? 'none'
            : chunk.contains('args != null')
            ? 'optional'
            : 'required';
        for (final route in [...pending, name]) {
          expected[route] = (kind, argType);
        }
        pending = [];
      }
      expect(expected.keys.toSet(), constants.toSet());

      String cap(String n) => n[0].toUpperCase() + n.substring(1);
      final helper = File('lib/core/routing/app_navigator.dart')
          .readAsStringSync();
      // UR15: pushDetail/pushDetailPlain wrap the verbatim forward in
      // runWithTvFocusRestore (focus memory on pop); every other
      // helper stays a bare forward. The wrapper count is locked so
      // it cannot spread silently.
      expect('runWithTvFocusRestore'.allMatches(helper).length, 2);
      final methodPattern = RegExp(
        r'Future<T\?> (push\w+)<T(?:, TO)?>\(([^)]*)\)\s*=>\s*'
        r'(?:runWithTvFocusRestore<T>\(\s*\(\) =>\s*)?'
        r'(push\w+)<[^>]+>\(AppRoutes\.(\w+)',
      );
      final methods = methodPattern.allMatches(helper).toList();
      expect(methods.length, 128);
      final seen = <String>{};
      for (final m in methods) {
        final method = m.group(1)!;
        final params = m.group(2)!;
        final rawCall = m.group(3)!;
        final route = m.group(4)!;
        final (kind, argType) = expected[route]!;
        final replacement = method.startsWith('pushReplacement');
        expect(
          method,
          replacement
              ? 'pushReplacement${cap(route)}'
              : 'push${cap(route)}',
          reason: method,
        );
        expect(
          rawCall,
          replacement ? 'pushReplacementNamed' : 'pushNamed',
          reason: method,
        );
        final wantParams = switch ((replacement, kind)) {
          (false, 'required') => '$argType args',
          (false, 'optional') => '[$argType? args]',
          (false, _) => '',
          (true, 'required') => '{required $argType args, TO? result}',
          (true, 'optional') => '{$argType? args, TO? result}',
          (true, _) => '{TO? result}',
        };
        expect(params, wantParams, reason: method);
        expect(seen.add(method), isTrue, reason: 'duplicate $method');
      }
      expect(seen.length, 128);
    });
  });
}
