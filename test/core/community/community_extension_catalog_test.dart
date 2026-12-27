import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/community/community_extension_catalog.dart';
import 'package:hutatsu/features/sources/community_extensions_section.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

CommunityExtensionEntry entry({
  String id = 'cs:demo',
  String name = 'Demo Provider',
  bool? nsfwDeclared = false,
  String? packageSha256,
  String? signerFingerprint = 'AA:BB',
  bool? signerConsistent = true,
  CommunityScanStatus scanStatus = CommunityScanStatus.passed,
}) {
  return CommunityExtensionEntry(
    id: id,
    name: name,
    ecosystem: CommunityEcosystem.cloudstream,
    version: '1.2.3',
    sourceRepoLabel: 'demo-repo',
    nsfwDeclared: nsfwDeclared,
    packageSha256: packageSha256 ?? 'a' * 64,
    signerFingerprint: signerFingerprint,
    signerConsistent: signerConsistent,
    scanStatus: scanStatus,
  );
}

const openGate = CommunityGateContext(identityLoaded: true);

void main() {
  group('community catalogue view', () {
    test('identity not loaded hides the whole catalogue', () {
      final view = CommunityInstallPlanner.view(
        [entry()],
        const CommunityGateContext(),
      );
      expect(view.catalogHidden, isTrue);
      expect(view.visible, isEmpty);
    });

    test('kids and incognito hide the whole catalogue', () {
      for (final gate in [
        const CommunityGateContext(identityLoaded: true, isKids: true),
        const CommunityGateContext(identityLoaded: true, incognito: true),
      ]) {
        final view = CommunityInstallPlanner.view([entry()], gate);
        expect(view.catalogHidden, isTrue);
        expect(view.visible, isEmpty);
      }
    });

    test('nsfw declared and unmarked hidden while 18+ is off', () {
      final view = CommunityInstallPlanner.view(
        [
          entry(id: 'a'),
          entry(id: 'b', nsfwDeclared: true),
          entry(id: 'c', nsfwDeclared: null),
        ],
        openGate,
      );
      expect(view.visible.map((e) => e.id), ['a']);
      expect(view.hiddenNsfwCount, 2);
    });

    test('nsfw entries visible only with the 18+ toggle on', () {
      final view = CommunityInstallPlanner.view(
        [entry(nsfwDeclared: true), entry(id: 'u', nsfwDeclared: null)],
        const CommunityGateContext(identityLoaded: true, nsfwAllowed: true),
      );
      expect(view.visible, hasLength(2));
      expect(view.hiddenNsfwCount, 0);
    });

    test('quarantined and scan-failed entries counted, never shown', () {
      final view = CommunityInstallPlanner.view(
        [
          entry(id: 'q', scanStatus: CommunityScanStatus.quarantined),
          entry(id: 'f', scanStatus: CommunityScanStatus.failed),
          entry(id: 'ok'),
        ],
        openGate,
      );
      expect(view.visible.map((e) => e.id), ['ok']);
      expect(view.quarantinedCount, 2);
    });

    test('duplicate ids and malformed entries never shown', () {
      final view = CommunityInstallPlanner.view(
        [
          entry(id: 'dup', name: 'First'),
          entry(id: 'dup', name: 'Second'),
          entry(id: '  ', name: 'No Id'),
          entry(id: 'noname', name: ' '),
        ],
        openGate,
      );
      expect(view.visible.map((e) => e.name), ['First']);
      expect(view.quarantinedCount, 3);
    });

    test('every community entry stays unverified', () {
      expect(entry().unverified, isTrue);
    });
  });

  group('explicit install planning', () {
    test('no explicit tap means no install, even when all checks pass', () {
      final decision = CommunityInstallPlanner.planExplicitInstall(
        entry(),
        openGate,
        explicitUserTap: false,
        installerAvailable: true,
      );
      expect(decision.allowed, isFalse);
      expect(decision.reason, CommunityBlockReason.notExplicit);
    });

    test('explicit tap with all checks passing is allowed', () {
      final decision = CommunityInstallPlanner.planExplicitInstall(
        entry(),
        openGate,
        explicitUserTap: true,
        installerAvailable: true,
      );
      expect(decision.allowed, isTrue);
    });

    test('gate priority: identity, kids, incognito fail closed', () {
      final cases = <(CommunityGateContext, CommunityBlockReason)>[
        (
          const CommunityGateContext(isKids: true, incognito: true),
          CommunityBlockReason.identityNotLoaded,
        ),
        (
          const CommunityGateContext(
            identityLoaded: true,
            isKids: true,
            incognito: true,
          ),
          CommunityBlockReason.kidsProfile,
        ),
        (
          const CommunityGateContext(identityLoaded: true, incognito: true),
          CommunityBlockReason.incognito,
        ),
      ];
      for (final (gate, reason) in cases) {
        final decision = CommunityInstallPlanner.planExplicitInstall(
          entry(),
          gate,
          explicitUserTap: true,
          installerAvailable: true,
        );
        expect(decision.allowed, isFalse);
        expect(decision.reason, reason);
      }
    });

    test('nsfw declared vs unmarked blocked distinctly while 18+ off', () {
      expect(
        CommunityInstallPlanner.assess(
          entry(nsfwDeclared: true),
          openGate,
          installerAvailable: true,
        ).reason,
        CommunityBlockReason.nsfwNotAllowed,
      );
      expect(
        CommunityInstallPlanner.assess(
          entry(nsfwDeclared: null),
          openGate,
          installerAvailable: true,
        ).reason,
        CommunityBlockReason.nsfwUnmarked,
      );
    });

    test('scan pending, quarantined, failed all block install', () {
      final cases = <(CommunityScanStatus, CommunityBlockReason)>[
        (
          CommunityScanStatus.notScanned,
          CommunityBlockReason.scanPending,
        ),
        (
          CommunityScanStatus.quarantined,
          CommunityBlockReason.quarantined,
        ),
        (CommunityScanStatus.failed, CommunityBlockReason.scanFailed),
      ];
      for (final (status, reason) in cases) {
        expect(
          CommunityInstallPlanner.assess(
            entry(scanStatus: status),
            openGate,
            installerAvailable: true,
          ).reason,
          reason,
        );
      }
    });

    test('signer changed, unchecked, or missing blocks install', () {
      expect(
        CommunityInstallPlanner.assess(
          entry(signerConsistent: false),
          openGate,
          installerAvailable: true,
        ).reason,
        CommunityBlockReason.signerChanged,
      );
      expect(
        CommunityInstallPlanner.assess(
          entry(signerConsistent: null),
          openGate,
          installerAvailable: true,
        ).reason,
        CommunityBlockReason.signerUnchecked,
      );
      expect(
        CommunityInstallPlanner.assess(
          entry(signerFingerprint: '  '),
          openGate,
          installerAvailable: true,
        ).reason,
        CommunityBlockReason.signerUnchecked,
      );
    });

    test('missing or malformed hash blocks install', () {
      for (final hash in ['', 'xyz', 'a' * 63]) {
        expect(
          CommunityInstallPlanner.assess(
            entry(packageSha256: hash),
            openGate,
            installerAvailable: true,
          ).reason,
          CommunityBlockReason.hashMissing,
        );
      }
    });

    test('unwired installer blocks honestly instead of pretending', () {
      expect(
        CommunityInstallPlanner.assess(
          entry(),
          openGate,
          installerAvailable: false,
        ).reason,
        CommunityBlockReason.installerUnavailable,
      );
    });
  });

  group('community section widget', () {
    Widget harness(Widget child) {
      return MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      );
    }

    testWidgets('shows unverified label and installs only after confirm',
        (tester) async {
      final installed = <String>[];
      await tester.pumpWidget(
        harness(
          CommunityExtensionsSection(
            state: CommunityCatalogReady([entry()]),
            gate: openGate,
            onInstallRequested: (e) => installed.add(e.id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unverified'), findsOneWidget);
      expect(find.textContaining('never install automatically'),
          findsOneWidget);
      expect(installed, isEmpty);

      await tester.tap(find.text('Download & install'));
      await tester.pumpAndSettle();
      // Dialog open: still nothing installed before confirmation.
      expect(installed, isEmpty);
      expect(find.text('Community extension warning'), findsOneWidget);
      expect(find.textContaining('not an official Hutatsu'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(installed, ['cs:demo']);
    });

    testWidgets('cancelling the confirm dialog installs nothing',
        (tester) async {
      final installed = <String>[];
      await tester.pumpWidget(
        harness(
          CommunityExtensionsSection(
            state: CommunityCatalogReady([entry()]),
            gate: openGate,
            onInstallRequested: (e) => installed.add(e.id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download & install'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(installed, isEmpty);
    });

    testWidgets('unwired installer disables the button with honest reason',
        (tester) async {
      await tester.pumpWidget(
        harness(
          CommunityExtensionsSection(
            state: CommunityCatalogReady([entry()]),
            gate: openGate,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = tester.widget<FilledButton>(
        find.byType(FilledButton),
      );
      expect(button.onPressed, isNull);
      expect(find.text('Installer not available yet'), findsOneWidget);
    });

    testWidgets('failed catalogue shows honest failure and retry',
        (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        harness(
          CommunityExtensionsSection(
            state: const CommunityCatalogFailed('network down'),
            gate: openGate,
            onRetry: () => retries++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Could not load the community catalogue.'),
        findsOneWidget,
      );
      expect(find.text('network down'), findsNothing);
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
    });

    testWidgets('kids profile sees no catalogue entries', (tester) async {
      await tester.pumpWidget(
        harness(
          CommunityExtensionsSection(
            state: CommunityCatalogReady([entry()]),
            gate: const CommunityGateContext(
              identityLoaded: true,
              isKids: true,
            ),
            onInstallRequested: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Demo Provider'), findsNothing);
      expect(
        find.text('Community extensions are unavailable for this profile.'),
        findsOneWidget,
      );
    });

    testWidgets('quarantined entries counted, not offered for install',
        (tester) async {
      await tester.pumpWidget(
        harness(
          CommunityExtensionsSection(
            state: CommunityCatalogReady([
              entry(
                id: 'q',
                name: 'Quarantined One',
                scanStatus: CommunityScanStatus.quarantined,
              ),
            ]),
            gate: openGate,
            onInstallRequested: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quarantined One'), findsNothing);
      expect(
        find.text('1 quarantined after basic scan'),
        findsOneWidget,
      );
    });
  });
}
