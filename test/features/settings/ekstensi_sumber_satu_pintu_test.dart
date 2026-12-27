// Wilayah B (27 Des 2026): Pengaturan sumber satu pintu.
// - Permukaan Pengaturan: hanya "Ekstensi & Sumber" (istilah manusiawi),
//   bukan pintu terpisah Penyedia/Plugin/Prioritas Sumber/Dasbor kesehatan.
// - Di dalam hub: "Tambah sumber" + baris merek di permukaan; istilah
//   developer tetap hidup di seksi "LANJUTAN" (fitur tidak dihapus).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/mihon/mihon_manager.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/providers_hub_screen.dart';

class _FakeRegistry implements ProviderRegistry {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  List<ProviderRegistryEntry> getAll() => [
    ProviderRegistryEntry(
      name: 'anime1',
      url: WebUrl('bundled://anime1'),
      displayName: 'Anime One',
    ),
  ];
  @override
  ProviderRegistryEntry? entryFor(SourceId id) => null;
  @override
  Set<SourceId> nsfwSourceIds() => const {};
  @override
  String? typeOf(SourceId id) => 'anime';
  @override
  Stream<BoxEvent> watch() => const Stream<BoxEvent>.empty();
}

class _FakeRepos implements ProviderReposRegistry {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  List<ProviderRepo> getAll() => const [];
  @override
  Stream<BoxEvent> watch() => const Stream<BoxEvent>.empty();
}

void main() {
  final sl = GetIt.instance;

  test('permukaan Pengaturan: satu pintu Ekstensi & Sumber', () {
    final src = File(
      'lib/features/settings/settings_entries.dart',
    ).readAsStringSync();
    expect(src, contains("title: 'Ekstensi & Sumber'"));
    // Pintu developer terpisah sudah tidak ada di permukaan Pengaturan.
    for (final gone in [
      'title: l10n.providers',
      'title: l10n.settingsSourcePriority',
      'title: l10n.settingsSourceHealthDashboard',
      'title: l10n.settingsSourceSetupWizard',
      'title: l10n.sourceHealth,',
      'const PluginsScreen()',
    ]) {
      expect(src, isNot(contains(gone)), reason: gone);
    }
    // Pencarian istilah lama tetap menemukan pintu ini.
    expect(src, contains('penyedia'));
    expect(src, contains('prioritas sumber'));
    expect(src, contains('dasbor kesehatan sumber'));
  });

  group('hub Ekstensi & Sumber (phone)', () {
    setUp(() {
      sl
        ..registerSingleton<AppMode>(const AppMode(isTv: false))
        ..registerSingleton<ProviderRegistry>(_FakeRegistry())
        ..registerSingleton<ProviderReposRegistry>(_FakeRepos())
        ..registerSingleton<CloudStreamManager>(CloudStreamManager())
        ..registerSingleton<AniyomiManager>(AniyomiManager())
        ..registerSingleton<MihonManager>(MihonManager())
        ..registerSingleton<ActiveSourceCubit>(
          ActiveSourceCubit(fallback: ''),
        );
    });
    tearDown(() async => sl.reset());

    testWidgets('permukaan manusiawi, developer di LANJUTAN', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          home: const ProvidersHubScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ekstensi & Sumber'), findsOneWidget);
      expect(find.text('Tambah sumber'), findsOneWidget);
      expect(find.text('Sumber bawaan Hutatsu'), findsOneWidget);
      expect(find.text('1 sumber siap dipakai'), findsOneWidget);
      // Istilah developer hanya di bawah seksi LANJUTAN, sesudah
      // permukaan manusiawi (ListView membangun semua anak, jadi yang
      // diuji urutan posisinya, bukan ada/tidaknya di tree).
      final tambahY = tester.getTopLeft(find.text('Tambah sumber')).dy;
      final lanjutanY = tester.getTopLeft(find.text('LANJUTAN')).dy;
      expect(tambahY, lessThan(lanjutanY));
      for (final dev in [
        'Ekstensi Terkelola',
        'Katalog Paket Hutatsu',
        'Ekstensi per Situs',
        'Katalog Ekstensi Terkelola',
        'Plugin',
        'Prioritas Sumber',
        'Dasbor kesehatan sumber',
        'Status sumber',
        'Panduan penyiapan sumber',
      ]) {
        await tester.scrollUntilVisible(find.text(dev), 300);
        await tester.pumpAndSettle();
        expect(find.text(dev), findsWidgets, reason: dev);
      }
    });
  });
}
