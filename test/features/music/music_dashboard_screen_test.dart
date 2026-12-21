import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/echo/echo_track.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';
import 'package:hutatsu/features/music/music_dashboard_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('music_dashboard_test');
    Hive.init(dir.path);
    await MusicLibraryStore.init();
    if (!sl.isRegistered<MusicLibraryStore>()) {
      sl.registerSingleton<MusicLibraryStore>(
        MusicLibraryStore(profileId: () => 'default'),
      );
    }
  });

  tearDown(() async {
    if (sl.isRegistered<MusicLibraryStore>()) {
      await sl.unregister<MusicLibraryStore>();
    }
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('dashboard shows every EA2 section with honest empty states',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MusicDashboardScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Title + search + filters are the first screenful.
    expect(find.text('Musik'), findsOneWidget);
    expect(find.text('Lagu, album, artis, atau playlist'), findsOneWidget);
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Lagu'), findsOneWidget);
    expect(find.text('Lanjut dengar'), findsOneWidget);

    // Scroll the rest of the dashboard into view section by section.
    for (final label in [
      'Ekstensi musik',
      'Favorit',
      'Playlist kamu',
      'Riwayat',
      'Unduhan',
    ]) {
      await tester.scrollUntilVisible(
        find.text(label),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(label), findsWidgets, reason: label);
    }
    // Downloads UI is honest about EA5/R80 not being active yet.
    expect(
      find.textContaining('Belum ada unduhan. Unduh audiobook LibriVox'),
      findsOneWidget,
    );
  });

  testWidgets('explicit favourite stays visible (no age gate)',
      (tester) async {
    // Hive write is real IO: outside the fake-async zone.
    await tester.runAsync(
      () => sl<MusicLibraryStore>().toggleFavorite(
        const EchoTrack(
          extensionKey: 'repo@ext',
          id: 'x1',
          title: 'Adult Contemporary Favorit',
          artists: ['Artis'],
          album: 'Album',
          isExplicit: true,
          trackJson: {},
        ),
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MusicDashboardScreen(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Adult Contemporary Favorit'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Adult Contemporary Favorit'), findsWidgets);
  });
}
