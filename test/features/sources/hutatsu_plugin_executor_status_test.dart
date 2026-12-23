import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_executor_status.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

HutatsuPluginExecutor executor() {
  final spec = hutatsuPluginParseOperations(
    {
      'search': {
        'url': 'https://api.example.com/search?q={query}',
        'items': 'results',
        'fields': {'id': 'slug', 'title': 'name'},
      },
    },
    const [
      HutatsuPluginCapability.searchProvide,
      HutatsuPluginCapability.networkFetch,
    ],
  )!;
  return HutatsuPluginExecutor(
    plan: HutatsuPluginDeclarativePlan(
      pluginId: 'contoh.ekstensi',
      version: '1.2.3',
      kind: HutatsuPluginKind.extension,
      hooks: const {
        HutatsuPluginCapability.searchProvide,
        HutatsuPluginCapability.networkFetch,
      },
      capabilities: const {
        HutatsuPluginCapability.searchProvide,
        HutatsuPluginCapability.networkFetch,
      },
      provides: const {},
      operations: spec,
    ),
    fetch: (_) async => utf8.encode(
      jsonEncode({
        'results': [
          {'slug': 'satu', 'name': 'Judul Satu'},
        ],
      }),
    ),
  );
}

Widget app(HutatsuPluginExecutor executor, Locale locale) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: HutatsuPluginExecutorStatusCard(executor: executor),
    ),
  );
}

void main() {
  testWidgets('status idle jujur + deklaratif saja (en)', (tester) async {
    final exec = executor();
    addTearDown(exec.dispose);
    await tester.pumpWidget(app(exec, const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Extension executor'), findsOneWidget);
    expect(find.text('Idle'), findsOneWidget);
    expect(find.text('contoh.ekstensi · 1.2.3'), findsOneWidget);
    expect(
      find.textContaining('third-party code is never run'),
      findsOneWidget,
    );
  });

  testWidgets('status berubah mengikuti operasi nyata (id)',
      (tester) async {
    final exec = executor();
    addTearDown(exec.dispose);
    await tester.pumpWidget(app(exec, const Locale('id')));
    await tester.pumpAndSettle();
    expect(find.text('Executor ekstensi'), findsOneWidget);
    expect(find.text('Siaga'), findsOneWidget);

    final result = await exec.search(
      HutatsuPluginGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        adultToggle18: false,
        currentAppVersion: '2.3.7',
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
      ),
      query: 'judul',
    );
    expect(result.isOk, isTrue);
    await tester.pump();
    expect(find.text('Berhasil'), findsOneWidget);
    expect(find.textContaining('Operasi terakhir'), findsOneWidget);
    expect(find.textContaining('Pencarian'), findsOneWidget);
  });

  testWidgets('incognito ditahan tampil sebagai Ditahan (id)',
      (tester) async {
    final exec = executor();
    addTearDown(exec.dispose);
    await tester.pumpWidget(app(exec, const Locale('id')));
    await tester.pumpAndSettle();
    final result = await exec.search(
      HutatsuPluginGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: true,
        adultToggle18: false,
        currentAppVersion: '2.3.7',
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
      ),
      query: 'judul',
    );
    expect(result.decision, HutatsuPluginExecutorDecision.incognito);
    await tester.pump();
    expect(find.text('Ditahan'), findsOneWidget);
  });
}
