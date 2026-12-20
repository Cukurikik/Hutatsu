// Redesign lanjutan (UI-OWNER-DESIGNS §1.4 + §4.4): My List — segmented
// Streaming/Manga/Novel (aktif flat aksen) dan empty state belum-masuk
// dengan tombol Masuk pill putih ke alur login yang sudah ada.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/ui/buttons.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/login_providers.dart';
import 'package:hutatsu/features/home/my_list_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _FakeContentModeCubit extends Cubit<ContentMode>
    implements ContentModeCubit {
  _FakeContentModeCubit(super.initial);
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeMyListStore implements MyListStore {
  _FakeMyListStore(this._items) : revision = ValueNotifier<int>(0);
  final List<MediaItem> _items;

  @override
  final ValueNotifier<int> revision;

  @override
  List<MediaItem> all() => List<MediaItem>.from(_items);

  @override
  bool contains(MediaItem m) => _items.any((i) => i.id == m.id);

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeListStatusStore implements ListStatusStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  @override
  WatchStatus? statusOf(MediaItem m) => null;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeSeriesGroupStore implements SeriesGroupStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  @override
  List<SeriesGroup> all() => const [];
  @override
  SeriesGroup? groupOf(String key) => null;
  @override
  Future<void> purgeTitle(String key) async {}
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _FakeAuthCubit(super.initial);
  // The login/signup screens ask which providers are enabled.
  @override
  Future<List<LoginProvider>> enabledLoginProviders() async => const [];

  @override
  Future<LoginProvidersResult> loginProvidersResult() async =>
      const LoginProvidersResult(providers: []);

  @override
  Future<bool> loginWithProvider(LoginProvider provider) async => false;

  @override
  bool get captchaConfigured => false;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  setUp(() async {
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<TrackerHub>(TrackerHub(const []));
    sl.registerSingleton<MyListStore>(_FakeMyListStore(const []));
    sl.registerSingleton<ListStatusStore>(_FakeListStatusStore());
    sl.registerSingleton<SeriesGroupStore>(_FakeSeriesGroupStore());
    sl.registerSingleton<ContentModeCubit>(
      _FakeContentModeCubit(ContentMode.anime),
    );
  });

  tearDown(() async {
    await sl.reset();
  });

  // The provider sits above MaterialApp, not inside `home`: the login
  // screen pushed by the Masuk button is a sibling route, and a provider
  // scoped to the home route is invisible to it — LoginScreen's
  // BlocBuilder<AuthCubit, AuthState> then throws ProviderNotFoundError
  // (CI #17). Production does the same: main.dart provides AuthCubit
  // above the app's router.
  Widget signedOut(Widget child) => BlocProvider<AuthCubit>.value(
    value: _FakeAuthCubit(
      const AuthState(status: AuthStatus.unauthenticated),
    ),
    child: MaterialApp(onGenerateRoute: AppRoutes.onGenerateRoute,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('id'),
      home: child,
    ),
  );

  Future<void> pumpMyList(WidgetTester tester) async {
    await tester.pumpWidget(signedOut(const MyListScreen()));
    await tester.pumpAndSettle();
  }

  testWidgets('segmented Streaming/Manga/Novel renders with an accent pill',
      (tester) async {
    await pumpMyList(tester);

    expect(find.text('Streaming'), findsOneWidget);
    expect(find.text('Manga'), findsOneWidget);
    expect(find.text('Novel'), findsOneWidget);
    // The selected kind sits on the flat-accent sliding pill.
    final pill = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).color == AppColors.accent,
    );
    expect(pill, findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Streaming')).style?.color,
      Colors.white,
    );
    expect(
      tester.widget<Text>(find.text('Manga')).style?.color,
      AppColors.textSecondary,
    );
  });

  testWidgets('signed-out empty state shows Masuk pill putih', (tester) async {
    await pumpMyList(tester);

    expect(find.text('Masuk untuk menyusun daftarmu'), findsOneWidget);
    expect(
      find.text('Simpan dan pantau anime, manga, dan novel favoritmu.'),
      findsOneWidget,
    );
    final button = tester.widget<PrimaryButton>(
      find.ancestor(
        of: find.text('Masuk'),
        matching: find.byType(PrimaryButton),
      ),
    );
    expect(button.label, 'Masuk');
    expect(button.pill, isTrue);
    final fill = find.ancestor(
      of: find.text('Masuk'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == Colors.white,
      ),
    );
    expect(fill, findsOneWidget);
  });

  testWidgets('tapping a kind switches the segmented control',
      (tester) async {
    await pumpMyList(tester);

    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('Manga')).style?.color,
      Colors.white,
    );
    expect(
      tester.widget<Text>(find.text('Streaming')).style?.color,
      AppColors.textSecondary,
    );
  });

  testWidgets('tapping Masuk opens the existing login screen',
      (tester) async {
    await pumpMyList(tester);

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat datang kembali'), findsOneWidget);
  });
}
