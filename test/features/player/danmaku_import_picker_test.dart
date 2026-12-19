// UI picker impor danmaku: gate Anak/incognito/identitas/NSFW
// fail-closed, opt-in + pengakuan hak eksplisit, sesi terikat pemilik.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/danmaku_import_picker.dart';
import 'package:hutatsu/features/player/danmaku_local_import.dart';

DanmakuImportGateContext baseGate({
  bool identityLoaded = true,
  bool isKidsProfile = false,
  bool incognito = false,
  bool contentProvenSafe = false,
  bool adultToggleEnabled = true,
}) => DanmakuImportGateContext(
  identityLoaded: identityLoaded,
  isKidsProfile: isKidsProfile,
  incognito: incognito,
  contentProvenSafe: contentProvenSafe,
  adultToggleEnabled: adultToggleEnabled,
);

File tempDanmaku(Directory dir, String name, String body) {
  final file = File('${dir.path}/$name');
  file.writeAsStringSync(body);
  return file;
}

Widget host({
  required DanmakuImportSession session,
  required DanmakuImportGateProvider gateProvider,
  required DanmakuFilePathPicker filePicker,
  String ownerKey = 'owner-a:default',
  Listenable? gateListenable,
}) => MaterialApp(
  home: Scaffold(
    body: DanmakuImportPickerSheet(
      episodeKey: 'src:show:ep1',
      ownerKey: ownerKey,
      gateProvider: gateProvider,
      session: session,
      filePicker: filePicker,
      gateListenable: gateListenable,
    ),
  ),
);

Future<void> enableOptInAndRights(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('danmaku-import-opt-in')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('danmaku-import-rights')));
  await tester.pump();
}


/// Tap picker + tunggu IO berkas nyata di zona async sungguhan
/// (pumpAndSettle macet menunggu IO di fake-async).
Future<void> pickAndSettle(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const Key('danmaku-import-pick')));
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });
  await tester.pump();
}

bool pickEnabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const Key('danmaku-import-pick')))
        .onPressed !=
    null;

void main() {
  testWidgets('gate Anak/incognito/identitas: picker tidak bisa dibuka',
      (tester) async {
    for (final gate in <DanmakuImportGateContext>[
      baseGate(isKidsProfile: true),
      baseGate(incognito: true),
      baseGate(identityLoaded: false),
    ]) {
      var pickerCalls = 0;
      final session = DanmakuImportSession();
      await tester.pumpWidget(
        host(
          session: session,
          gateProvider: () => gate,
          filePicker: () async {
            pickerCalls++;
            return '/tmp/never.xml';
          },
        ),
      );
      expect(
        find.byKey(const Key('danmaku-import-gate-closed')),
        findsOneWidget,
      );
      expect(pickEnabled(tester), isFalse);
      expect(pickerCalls, 0);
      expect(session.hasImport, isFalse);
    }
  });

  testWidgets('opt-in + pengakuan hak wajib sebelum picker aktif',
      (tester) async {
    final session = DanmakuImportSession();
    await tester.pumpWidget(
      host(
        session: session,
        gateProvider: baseGate,
        filePicker: () async => null,
      ),
    );
    expect(pickEnabled(tester), isFalse);
    await tester.tap(find.byKey(const Key('danmaku-import-opt-in')));
    await tester.pump();
    expect(pickEnabled(tester), isFalse);
    await tester.tap(find.byKey(const Key('danmaku-import-rights')));
    await tester.pump();
    expect(pickEnabled(tester), isTrue);
  });

  testWidgets('NSFW tertutup: berkas tak terverifikasi tidak bisa impor',
      (tester) async {
    final session = DanmakuImportSession();
    await tester.pumpWidget(
      host(
        session: session,
        gateProvider: () => baseGate(adultToggleEnabled: false),
        filePicker: () async => '/tmp/never.xml',
      ),
    );
    await enableOptInAndRights(tester);
    expect(
      find.byKey(const Key('danmaku-import-nsfw-closed')),
      findsOneWidget,
    );
    expect(pickEnabled(tester), isFalse);
  });

  testWidgets('impor sukses sesi saja + clear membuang', (tester) async {
    final dir = Directory.systemTemp.createTempSync('danmaku-picker-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = tempDanmaku(
      dir,
      'comments.xml',
      '<i><d p="3,1,25,255,0,0,0,0">halo</d>'
          '<d p="5,5,25,255,0,0,0,0">atas</d></i>',
    );
    final session = DanmakuImportSession();
    await tester.pumpWidget(
      host(
        session: session,
        gateProvider: baseGate,
        filePicker: () async => file.path,
      ),
    );
    await enableOptInAndRights(tester);
    await pickAndSettle(tester);
    expect(find.textContaining('Imported 2 comments'), findsOneWidget);
    expect(session.hasImport, isTrue);
    final items = session.itemsFor(
      ownerKey: 'owner-a:default',
      episodeKey: 'src:show:ep1',
      gate: const DanmakuImportGateContext(
        identityLoaded: true,
        isKidsProfile: false,
        incognito: false,
        optInEnabled: true,
        rightsAcknowledged: true,
        adultToggleEnabled: true,
      ),
    );
    expect(items.map((e) => e.text), <String>['halo', 'atas']);
    // Episode lain tidak menerima item.
    expect(
      session.itemsFor(
        ownerKey: 'owner-a:default',
        episodeKey: 'src:show:ep2',
        gate: const DanmakuImportGateContext(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          optInEnabled: true,
          rightsAcknowledged: true,
          adultToggleEnabled: true,
        ),
      ),
      isEmpty,
    );
    await tester.tap(find.byKey(const Key('danmaku-import-clear')));
    await tester.pump();
    expect(session.hasImport, isFalse);
  });

  testWidgets('batal picker: tidak ada impor, status jelas',
      (tester) async {
    final session = DanmakuImportSession();
    await tester.pumpWidget(
      host(
        session: session,
        gateProvider: baseGate,
        filePicker: () async => null,
      ),
    );
    await enableOptInAndRights(tester);
    await pickAndSettle(tester);
    expect(find.text('Import cancelled.'), findsOneWidget);
    expect(session.hasImport, isFalse);
  });

  testWidgets('XML berbahaya ditolak tanpa bocor path/isi',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('danmaku-picker-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = tempDanmaku(
      dir,
      'secret-name.xml',
      '<!DOCTYPE i [<!ENTITY x "boom">]><i></i>',
    );
    final session = DanmakuImportSession();
    await tester.pumpWidget(
      host(
        session: session,
        gateProvider: baseGate,
        filePicker: () async => file.path,
      ),
    );
    await enableOptInAndRights(tester);
    await pickAndSettle(tester);
    expect(find.textContaining('rejected for safety'), findsOneWidget);
    expect(find.textContaining('secret-name'), findsNothing);
    expect(session.hasImport, isFalse);
  });

  testWidgets('gate menutup selama picker: berkas tidak diimpor',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('danmaku-picker-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = tempDanmaku(
      dir,
      'comments.xml',
      '<i><d p="3,1,25,255,0,0,0,0">halo</d></i>',
    );
    var incognito = false;
    final session = DanmakuImportSession();
    await tester.pumpWidget(
      host(
        session: session,
        gateProvider: () => baseGate(incognito: incognito),
        filePicker: () async {
          incognito = true;
          return file.path;
        },
      ),
    );
    await enableOptInAndRights(tester);
    await pickAndSettle(tester);
    expect(session.hasImport, isFalse);
    expect(
      find.text('Danmaku import is unavailable right now.'),
      findsOneWidget,
    );
  });

  test('sesi: ganti pemilik atau gate identitas tertutup membuang impor',
      () {
    final session = DanmakuImportSession();
    const open = DanmakuImportGateContext(
      identityLoaded: true,
      isKidsProfile: false,
      incognito: false,
      optInEnabled: true,
      rightsAcknowledged: true,
      adultToggleEnabled: true,
    );
    expect(session.bind(ownerKey: 'a:default', gate: open), isTrue);
    session.store.importBytes(
      episodeKey: 'ep1',
      bytes: '<i><d p="1,1,25,255,0,0,0,0">halo</d></i>'.codeUnits,
      gate: open,
    );
    expect(session.hasImport, isTrue);
    // Pemilik lain: impor lama dibuang, tidak bocor lintas identitas.
    expect(session.bind(ownerKey: 'b:default', gate: open), isTrue);
    expect(session.hasImport, isFalse);
    session.store.importBytes(
      episodeKey: 'ep1',
      bytes: '<i><d p="1,1,25,255,0,0,0,0">halo</d></i>'.codeUnits,
      gate: open,
    );
    expect(
      session.bind(
        ownerKey: 'b:default',
        gate: baseGate(isKidsProfile: true),
      ),
      isFalse,
    );
    expect(session.hasImport, isFalse);
  });

  test('modul picker tanpa jaringan/persist/log isi berkas', () {
    final source = File(
      'lib/features/player/danmaku_import_picker.dart',
    ).readAsStringSync();
    for (final banned in <String>[
      'http',
      'Hive',
      'SharedPreferences',
      'print(',
      'debugPrint',
      'log(',
    ]) {
      expect(source, isNot(contains(banned)), reason: banned);
    }
    expect(source, contains("allowedExtensions: const <String>['xml', 'json']"));
  });
}
