// P0 RB4 isi ulang 12: Genres TV open deadline/honest failure,
// phone tile tap without a registered repository.
import 'package:bloc/bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/metadata_repository.dart';
import 'package:hutatsu/features/home/genres_screen.dart';
import 'package:hutatsu/features/home/genres_screen_tv.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _Mode extends Cubit<ContentMode> implements ContentModeCubit {
  _Mode(super.i);
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Repo implements MetadataRepository {
  _Repo(this.behavior);
  final Future<List<MediaItem>> Function() behavior;
  int calls = 0;
  @override
  bool get supportsFilters => true;
  @override
  Future<List<MediaItem>> searchFiltered(String q,
      {MetaFilters? filters, int page = 1, PreferredProvider? prefer}) {
    calls++;
    return behavior();
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _app(Widget home) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

void main() {
  setUp(() {
    sl.registerSingleton<ContentModeCubit>(_Mode(ContentMode.anime));
  });
  tearDown(() async => sl.reset());

  testWidgets('TV genre open failure: toast, stays on grid, tiles live',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _Repo(() => Future.error(StateError('down')));
    sl.registerSingleton<MetadataRepository>(repo);
    await tester.pumpWidget(_app(const GenresScreenTv()));
    await tester.pump();
    await tester.tap(find.text('Action'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Failed to load'), findsOneWidget);
    // Still on the genre grid (no false-empty See All pushed).
    expect(find.text('Comedy'), findsOneWidget);
    // Tiles live again: a second tap reaches the provider again.
    await tester.tap(find.text('Comedy'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.calls, 2);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone genre tap without repository refuses, no crash',
      (tester) async {
    await tester.pumpWidget(_app(const GenresScreen()));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('genre_Action')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('AniList'), findsWidgets);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });
}
