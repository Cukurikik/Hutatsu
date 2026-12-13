import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/features/sources/dex_trust_dialog.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/l10n/app_localizations_en.dart';

DexTrustChallenge challenge({
  DexTrustReason reason = DexTrustReason.firstInstall,
  List<String> permissions = const ['android.permission.INTERNET'],
}) => DexTrustChallenge(
  identity: 'aniyomi:com.example.ext',
  ecosystem: DexEcosystem.aniyomi,
  displayName: 'Example Ext',
  reason: reason,
  oldCode: 1,
  newCode: 2,
  hash: '54a9f25349deaad5a66ac3bb0b596a699b421216146f1881e6747fa002ce0c57',
  signers: ['aa' * 32],
  permissions: permissions,
  repoLabel: 'example.com',
);

Widget host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('dialog shows honest TOFU text, permissions, no safe claim', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showDexTrustConfirm(context, challenge());
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('never been verified'), findsOneWidget);
    expect(find.textContaining('full access'), findsOneWidget);
    expect(find.textContaining('android.permission.INTERNET'), findsOneWidget);
    expect(find.textContaining('example.com'), findsOneWidget);
    expect(find.text('Trust and install'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    // Cancel declines.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('dialog accept returns true; barrier tap declines', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showDexTrustConfirm(
                context,
                challenge(reason: DexTrustReason.signerChanged),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('different signer'), findsOneWidget);
    await tester.tap(find.text('Trust and install'));
    await tester.pumpAndSettle();
    expect(result, isTrue);

    result = null;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('cs3 challenge states no permissions could be read', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => FilledButton(
            onPressed: () => showDexTrustConfirm(
              context,
              challenge(permissions: const []),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No declared permissions could be read'),
      findsOneWidget,
    );
  });

  testWidgets('quarantine section lists entry and verify accepts', (
    tester,
  ) async {
    DexQuarantine.debugReset();
    addTearDown(DexQuarantine.debugReset);
    DexQuarantine.put(
      DexQuarantineEntry(
        identity: 'aniyomi:com.example.ext',
        ecosystem: DexEcosystem.aniyomi,
        displayName: 'com.example.ext',
        filePath: '/tmp/com.example.ext.apk',
        reason: DexTrustReason.legacyUnpinned,
        hash: '54a9f25349deaad5a66ac3bb0b596a699b421216146f1881e6747fa002ce0c57',
        signers: ['aa' * 32],
        code: 1,
        permissions: const [],
      ),
    );
    DexQuarantineEntry? accepted;
    await tester.pumpWidget(
      host(
        DexQuarantineSection(
          ecosystem: DexEcosystem.aniyomi,
          onAccept: (entry) async {
            accepted = entry;
            DexQuarantine.remove(entry.identity);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Extensions needing verification'), findsOneWidget);
    expect(find.text('com.example.ext'), findsOneWidget);
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(find.textContaining('before verification existed'), findsOneWidget);
    await tester.tap(find.text('Trust and install'));
    await tester.pumpAndSettle();
    expect(accepted?.identity, 'aniyomi:com.example.ext');
    expect(find.text('Extensions needing verification'), findsNothing);
  });

  testWidgets('quarantine section hidden when empty, verifying shown', (
    tester,
  ) async {
    DexQuarantine.debugReset();
    addTearDown(DexQuarantine.debugReset);
    await tester.pumpWidget(
      host(
        DexQuarantineSection(
          ecosystem: DexEcosystem.cloudstream,
          onAccept: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Extensions needing verification'), findsNothing);
    DexQuarantine.setVerifying(DexEcosystem.cloudstream, true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Verifying extensions'), findsOneWidget);
  });
  test('refusal messages are reason-specific, not one generic string', () {
    final l10n = AppLocalizationsEn();
    final messages = {
      for (final reason in [
        DexTrustReason.hashMismatchIndex,
        DexTrustReason.indexSignerMismatch,
        DexTrustReason.downgrade,
        DexTrustReason.unreadable,
        DexTrustReason.signerChanged,
      ])
        dexTrustRefusalMessage(l10n, DexTrustRefused(reason)),
    };
    expect(messages, hasLength(5));
    expect(messages.every((m) => m.isNotEmpty), isTrue);
  });
}
