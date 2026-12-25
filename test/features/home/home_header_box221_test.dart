import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/features/home/home_header.dart';
import 'package:hutatsu/features/home/source_catalogue_home_content.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home-header221');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pumpHeader(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: HomeHeader(
        sourceCatalogueSelected: false,
        sourceCatalogueSourceId: null,
        sourceCatalogueController: SourceCatalogueHomeController(),
        onOpenCataloguePicker: () async {},
        onSelectCatalogueSource: (_) {},
        onBrowse: () {},
        isMounted: () => true,
      )),
    ));
    await tester.pump();
  }

  testWidgets('221 box announcement Object? bell tampil tanpa throw',
      (tester) async {
    await tester.runAsync(() => Hive.openBox<Object?>(AnnouncementStore.boxName));
    await pumpHeader(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(IconButton), findsWidgets);
  });

  testWidgets('221 box announcement asing int inert bell tampil utuh',
      (tester) async {
    final foreign = await tester.runAsync(() async { final b = await Hive.openBox<int>(AnnouncementStore.boxName); await b.put('keep', 7); return b; });
    await pumpHeader(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(IconButton), findsWidgets);
    expect(foreign!.get('keep'), 7);
    expect(foreign.length, 1);
  });

  testWidgets('221 box announcement tertutup bell tampil tanpa reopen',
      (tester) async {
    await pumpHeader(tester);
    expect(tester.takeException(), isNull);
    expect(Hive.isBoxOpen(AnnouncementStore.boxName), isFalse);
  });
}
