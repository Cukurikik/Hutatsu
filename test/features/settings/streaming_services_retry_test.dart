import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/streaming_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/settings/streaming_services_screen.dart';
import 'package:hutatsu/features/settings/streaming_services_screen_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget _app(Widget home) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

void main() {
  testWidgets('phone: hung load times out to Retry, Retry reloads',
      (tester) async {
    var calls = 0;
    Future<List<StreamingService>> loader() {
      calls++;
      if (calls == 1) return Completer<List<StreamingService>>().future;
      return Future.value(const [
        StreamingService(
          id: EntityNumericId(8),
          name: 'Netflix',
          logoPath: null,
          priority: 1,
        ),
      ]);
    }

    await tester.pumpWidget(_app(StreamingServicesScreen(
      listOverride: loader,
      actionTimeout: const Duration(milliseconds: 50),
    )));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(calls, 2);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('TV: failed load shows autofocused Retry that reloads',
      (tester) async {
    var calls = 0;
    Future<List<StreamingService>> loader() async {
      calls++;
      if (calls == 1) throw StateError('boom');
      return const [];
    }

    await tester.pumpWidget(_app(StreamingServicesScreenTv(listOverride: loader)));
    await tester.pump();
    await tester.pump();
    final retry = find.text('Retry');
    expect(retry, findsOneWidget);
    await tester.tap(retry);
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
  });
}
