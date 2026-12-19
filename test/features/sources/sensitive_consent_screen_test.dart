import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/'
    'sensitive_consent_screen.dart';

const _profileA = 'owner-a:default';

HutatsuPluginManifest _manifest({bool nsfw = false}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.resmi',
    name: 'Contoh Resmi',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
      HutatsuPluginCapability.downloadWrite,
    ],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: hutatsuPluginSha256Hex(
      utf8.encode('artefak'),
    ),
    entrySha256: hutatsuPluginSha256Hex(
      utf8.encode('entry'),
    ),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext _context({
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: true,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
  );
}

Widget _app({
  HutatsuPluginGateContext? context,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  int? quarantineUntil,
  bool isTv = false,
  bool initiallyConsented = false,
  Future<bool> Function()? onRevoke,
  void Function(SensitiveConsentOutcome)? onOutcome,
  HutatsuSensitiveConsentSessionStore? sessionStore,
}) {
  return MaterialApp(
    home: Builder(
      builder: (buildContext) => Scaffold(
        body: FilledButton(
          onPressed: () async {
            final outcome = await showSensitiveConsent(
              buildContext,
              manifest: _manifest(),
              provenance: provenance,
              quarantineUntilWallClockMs:
                  quarantineUntil,
              contextProvider: () =>
                  context ?? _context(),
              profileKeyProvider: () => _profileA,
              isTv: isTv,
              sessionStore: sessionStore,
              initiallyConsented: initiallyConsented,
              onRevoke: onRevoke,
              wallClockMs: () => 1000000,
            );
            onOutcome?.call(outcome);
          },
          child: const Text('Buka'),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'izin sensitif spesifik satu per satu; lanjut '
    'mati sampai semua disetujui; grant terikat '
    'profil',
    (tester) async {
      SensitiveConsentOutcome? outcome;
      final sessionStore =
          HutatsuSensitiveConsentSessionStore();
      await tester.pumpWidget(
        _app(
          onOutcome: (o) => outcome = o,
          sessionStore: sessionStore,
        ),
      );
      await _open(tester);
      expect(find.text('Contoh Resmi'), findsOneWidget);
      expect(
        find.text('Mengambil data dari jaringan'),
        findsOneWidget,
      );
      expect(
        find.textContaining('alamat IP'),
        findsOneWidget,
      );
      expect(find.text('Menulis unduhan'), findsOneWidget);
      expect(
        find.textContaining('terima semua'),
        findsOneWidget,
      );
      // Nol tercentang bawaan, lanjut mati.
      final switches = tester
          .widgetList<Switch>(find.byType(Switch))
          .toList();
      expect(switches, hasLength(2));
      expect(switches.every((s) => !s.value), isTrue);
      FilledButton confirm() => tester.widget<FilledButton>(
            find.widgetWithText(
              FilledButton,
              'Setujui & lanjutkan',
            ),
          );
      expect(confirm().onPressed, isNull);

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(confirm().onPressed, isNull);

      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      expect(confirm().onPressed, isNotNull);
      await tester.tap(
        find.text('Setujui & lanjutkan'),
      );
      await tester.pumpAndSettle();
      expect(outcome, isNotNull);
      expect(outcome!.isGranted, isTrue);
      expect(outcome!.grant!.profileKey, _profileA);
      expect(outcome!.grant!.sessionOnly, isFalse);
      expect(sessionStore.length, 1);
    },
  );

  testWidgets('tolak = tanpa grant', (tester) async {
    SensitiveConsentOutcome? outcome;
    await tester.pumpWidget(
      _app(onOutcome: (o) => outcome = o),
    );
    await _open(tester);
    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();
    expect(outcome, isNotNull);
    expect(outcome!.isGranted, isFalse);
    expect(outcome!.revoked, isFalse);
  });

  testWidgets(
    'Kids tidak melihat nama/izin sensitif',
    (tester) async {
      await tester.pumpWidget(
        _app(context: _context(isKids: true)),
      );
      await _open(tester);
      expect(find.text('Contoh Resmi'), findsNothing);
      expect(
        find.text('Mengambil data dari jaringan'),
        findsNothing,
      );
      expect(find.byType(Switch), findsNothing);
      expect(
        find.textContaining('profil Kids'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'komunitas berlabel belum terverifikasi + '
    'karantina; tanpa karantina lanjut mati',
    (tester) async {
      await tester.pumpWidget(
        _app(
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
        ),
      );
      await _open(tester);
      expect(
        find.text('Belum terverifikasi'),
        findsWidgets,
      );
      expect(
        find.textContaining('wajib masa karantina'),
        findsOneWidget,
      );
      await tester.tap(find.byType(Switch).first);
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      final confirm = tester.widget<FilledButton>(
        find.widgetWithText(
          FilledButton,
          'Setujui & lanjutkan',
        ),
      );
      expect(confirm.onPressed, isNull);
    },
  );

  testWidgets(
    'incognito sesi-saja berlabel jujur',
    (tester) async {
      SensitiveConsentOutcome? outcome;
      await tester.pumpWidget(
        _app(
          context: _context(isIncognito: true),
          onOutcome: (o) => outcome = o,
        ),
      );
      await _open(tester);
      expect(
        find.textContaining('sesi ini saja'),
        findsWidgets,
      );
      expect(
        find.textContaining('tidak disimpan'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byType(Switch).first);
      await tester.tap(find.byType(Switch).first);
      await tester.ensureVisible(find.byType(Switch).last);
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('Setujui sesi ini'),
      );
      await tester.tap(find.text('Setujui sesi ini'));
      await tester.pumpAndSettle();
      expect(outcome!.grant!.sessionOnly, isTrue);
    },
  );

  testWidgets(
    'cabut persetujuan memanggil onRevoke dan '
    'membersihkan grant sesi',
    (tester) async {
      SensitiveConsentOutcome? outcome;
      var revokeCalls = 0;
      final sessionStore =
          HutatsuSensitiveConsentSessionStore();
      final manifest = _manifest();
      sessionStore.remember(
        HutatsuSensitiveConsentGrant(
          binding:
              HutatsuPluginConsentBinding.fromManifest(
            manifest,
          ),
          approvedCapabilities:
              manifest.sensitiveCapabilities,
          profileKey: _profileA,
          sessionOnly: false,
        ),
      );
      await tester.pumpWidget(
        _app(
          initiallyConsented: true,
          onRevoke: () async {
            revokeCalls++;
            return true;
          },
          onOutcome: (o) => outcome = o,
          sessionStore: sessionStore,
        ),
      );
      await _open(tester);
      await tester.ensureVisible(
        find.text('Cabut persetujuan & nonaktifkan'),
      );
      await tester.tap(
        find.text('Cabut persetujuan & nonaktifkan'),
      );
      await tester.pumpAndSettle();
      expect(revokeCalls, 1);
      expect(outcome!.revoked, isTrue);
      expect(sessionStore.length, 0);
    },
  );

  testWidgets(
    'TV: baris izin fokus D-pad, ketuk baris '
    'mengubah persetujuan',
    (tester) async {
      await tester.pumpWidget(_app(isTv: true));
      await _open(tester);
      expect(
        find.text('Mengambil data dari jaringan'),
        findsOneWidget,
      );
      await tester.tap(
        find.text('Mengambil data dari jaringan'),
      );
      await tester.pumpAndSettle();
      final switches = tester
          .widgetList<Switch>(find.byType(Switch))
          .toList();
      expect(switches.first.value, isTrue);
      expect(switches.last.value, isFalse);
    },
  );
}
