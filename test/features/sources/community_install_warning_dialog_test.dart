import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/features/sources/community_install_warning_dialog.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Widget host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets(
    'warning shows not-official, risk, name, signer, repo; Cancel installs nothing',
    (tester) async {
      bool? result;
      var installs = 0;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await showCommunityInstallWarning(
                  context,
                  name: 'Demo Ext',
                  signer: 'aabbcc',
                  repo: 'example.com/repo',
                );
                if (result == true) installs++;
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Community extension warning'), findsOneWidget);
      expect(find.textContaining('not an official Hutatsu'), findsOneWidget);
      expect(
        find.textContaining('security and content risks'),
        findsOneWidget,
      );
      expect(find.textContaining('Name: Demo Ext'), findsOneWidget);
      expect(find.textContaining('Signer: aabbcc'), findsOneWidget);
      expect(
        find.textContaining('Repository: example.com/repo'),
        findsOneWidget,
      );
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(installs, 0);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(installs, 0);
    },
  );

  testWidgets('Continue proceeds; barrier tap declines', (tester) async {
    bool? result;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showCommunityInstallWarning(
                context,
                name: 'Demo Ext',
                signer: '',
                repo: 'example.com/repo',
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Signer tidak dinyatakan tetap ditampilkan jujur, bukan kosong.
    expect(find.textContaining('not declared by the repository'),
        findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(result, isTrue);

    result = null;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  test('repo label keeps host and directory, drops file name', () {
    expect(
      communityRepoLabel(
        'https://raw.githubusercontent.com/owner/repo/apk/ext.apk',
      ),
      'raw.githubusercontent.com/owner/repo/apk',
    );
    expect(communityRepoLabel('bukan-url'), 'bukan-url');
  });

  group('signer gate R52 tetap sesudah peringatan komunitas', () {
    final hash = 'ab' * 32;
    test('signer cocok dengan index terverifikasi boleh', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: hash,
        signers: ['aa' * 32],
        code: 1,
        indexSigner: IntegrityField.valid('aa' * 32),
      );
      expect(d.verdict, DexTrustVerdict.allow);
    });

    test('signer beda dari index ditolak keras, bukan dialog', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: hash,
        signers: ['bb' * 32],
        code: 1,
        indexSigner: IntegrityField.valid('aa' * 32),
      );
      expect(d.verdict, DexTrustVerdict.reject);
      expect(d.reason, DexTrustReason.indexSignerMismatch);
    });

    test('signer tak terbaca ditolak keras', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: hash,
        signers: const [],
        code: 1,
        indexSigner: IntegrityField.valid('aa' * 32),
      );
      expect(d.verdict, DexTrustVerdict.reject);
      expect(d.reason, DexTrustReason.indexSignerMismatch);
      final unreadable = evaluateDexInstall(
        pin: null,
        hash: null,
        signers: const [],
        code: 1,
        unreadable: true,
      );
      expect(unreadable.verdict, DexTrustVerdict.reject);
      expect(unreadable.reason, DexTrustReason.unreadable);
    });

    test('tanpa signer index: TOFU konfirmasi, tidak otomatis', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: hash,
        signers: ['aa' * 32],
        code: 1,
      );
      expect(d.verdict, DexTrustVerdict.needConfirm);
      expect(d.reason, DexTrustReason.firstInstall);
    });
  });
}
