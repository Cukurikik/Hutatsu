// Ronde 4: HutatsuApp listeners/sync extracted into controllers.
// Unit tests for HutatsuAppListenersController in isolation: the rebuild
// callback records calls, and a fake HomeCubit records the cubit work.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/boot/app_listeners_controller.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/network/network_status.dart';
import 'package:hutatsu/core/theme/app_font_prefs.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';

class _FakeHomeCubit extends Cubit<HomeState> implements HomeCubit {
  _FakeHomeCubit({bool offline = false}) : super(HomeLoaded(sections: const [], offline: offline));

  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> load({bool reset = false}) async =>
      calls.add('load reset=$reset');

  @override
  List<HomeSection>? sectionsFor(StreamKind kind) => null;

  @override
  Future<void> loadForStreamKindChange() async =>
      calls.add('loadForStreamKindChange');

  @override
  void clearStreamKindCache() => calls.add('clearStreamKindCache');

  @override
  void relayout() => calls.add('relayout');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int rebuilds;
  late HutatsuAppListenersController controller;

  setUp(() async {
    await sl.reset();
    rebuilds = 0;
    controller = HutatsuAppListenersController(onRebuild: () => rebuilds++);
    controller.attach();
  });

  tearDown(() async {
    controller.detach();
    await sl.reset();
    NetworkStatus.online.value = null;
  });

  test('attach registers listeners, detach removes them', () {
    // One bump per notifier before detach: each requests exactly one rebuild.
    ThemeController.revision.value++;
    AppFontPrefs.revision.value++;
    LocaleController.revision.value++;
    ZModePrefs.revision.value++;
    MetadataProviderPrefs.revision.value++;
    HomeRowsPrefs.revision.value++;
    expect(rebuilds, 6);

    controller.detach();

    // Same bumps after detach: nothing may fire anymore.
    ThemeController.revision.value++;
    AppFontPrefs.revision.value++;
    LocaleController.revision.value++;
    ZModePrefs.revision.value++;
    MetadataProviderPrefs.revision.value++;
    HomeRowsPrefs.revision.value++;
    NetworkStatus.online.value = false;
    NetworkStatus.online.value = true;
    expect(rebuilds, 6);
  });

  test('theme and font revision bumps request a rebuild', () {
    ThemeController.revision.value++;
    expect(rebuilds, 1);
    AppFontPrefs.revision.value++;
    expect(rebuilds, 2);
  });

  test('locale revision bump requests a rebuild', () {
    LocaleController.revision.value++;
    expect(rebuilds, 1);
  });

  test(
    'stream-kind change rebuilds and reloads Home when no rows cached',
    () async {
      final home = _FakeHomeCubit();
      sl.registerSingleton<HomeCubit>(home);
      ZModePrefs.revision.value++;
      await Future<void>.delayed(Duration.zero);
      expect(rebuilds, 1);
      expect(home.calls, ['loadForStreamKindChange']);
    },
  );

  test('stream-kind change does not rebuild on TV', () async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    final home = _FakeHomeCubit();
    sl.registerSingleton<HomeCubit>(home);
    ZModePrefs.revision.value++;
    await Future<void>.delayed(Duration.zero);
    expect(rebuilds, 0);
    expect(home.calls, ['loadForStreamKindChange']);
  });

  test('metadata-provider change clears the cache and hard-resets Home', () {
    final home = _FakeHomeCubit();
    sl.registerSingleton<HomeCubit>(home);
    MetadataProviderPrefs.revision.value++;
    expect(home.calls, ['clearStreamKindCache', 'load reset=true']);
    expect(rebuilds, 1);
  });

  test('home-rows change re-merges the layout without refetching', () {
    final home = _FakeHomeCubit();
    sl.registerSingleton<HomeCubit>(home);
    HomeRowsPrefs.revision.value++;
    expect(home.calls, ['relayout']);
    expect(rebuilds, 1);
  });

  test(
    'network flip to online retries Home only when it was offline',
    () async {
      final home = _FakeHomeCubit(offline: true);
      sl.registerSingleton<HomeCubit>(home);
      NetworkStatus.online.value = false;
      expect(home.calls, isEmpty);
      NetworkStatus.online.value = true;
      await Future<void>.delayed(Duration.zero);
      expect(home.calls, ['load reset=false']);
    },
  );

  test(
    'network flip to online does nothing when Home is not offline',
    () async {
      final home = _FakeHomeCubit(offline: false);
      sl.registerSingleton<HomeCubit>(home);
      NetworkStatus.online.value = false;
      NetworkStatus.online.value = true;
      await Future<void>.delayed(Duration.zero);
      expect(home.calls, isEmpty);
    },
  );

  test('preference bumps without HomeCubit registered do not throw', () {
    ZModePrefs.revision.value++;
    MetadataProviderPrefs.revision.value++;
    HomeRowsPrefs.revision.value++;
    expect(rebuilds, 3);
  });
}
