import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_site_ext/hutatsu_site_ext.dart';
import 'package:hutatsu/features/sources/hutatsu_site_ext_screen.dart';

class _MemoryStore implements HutatsuSiteExtStore {
  String? document;

  @override
  Future<String?> read() async => document;

  @override
  Future<void> write(String value) async => document = value;
}

HutatsuSiteExtContext _adult() => const HutatsuSiteExtContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
  adultToggleEnabled: true,
  profileKey: 'owner:adult',
);

void main() {
  testWidgets('katalog tampil, install jujur ditahan index belum terbit', (
    tester,
  ) async {
    final manager = HutatsuSiteExtManager(store: _MemoryStore());
    await tester.pumpWidget(
      MaterialApp(
        home: HutatsuSiteExtScreen(manager: manager, contextProvider: _adult),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ekstensi per Situs'), findsOneWidget);
    expect(find.text('Samehadaku'), findsOneWidget);
    expect(find.textContaining('belum diterbitkan'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'drakor');
    await tester.pumpAndSettle();
    expect(find.text('Drakor.id'), findsOneWidget);
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    // Pesan jujur dari fetcher bawaan, bukan klaim terpasang.
    expect(find.textContaining('belum diterbitkan'), findsWidgets);
    expect(manager.installedCount, 0);
    expect(find.textContaining('Terpasang'), findsNothing);
  });

  testWidgets('banner Kids fail-closed tampil', (tester) async {
    final manager = HutatsuSiteExtManager(store: _MemoryStore());
    await tester.pumpWidget(
      MaterialApp(
        home: HutatsuSiteExtScreen(
          manager: manager,
          contextProvider: () => const HutatsuSiteExtContext(
            identityLoaded: true,
            isKids: true,
            incognito: false,
            adultToggleEnabled: false,
            profileKey: 'owner:kids',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Profil Anak'), findsOneWidget);
    // Entri belum-dinilai/18+ disembunyikan dari Kids.
    expect(find.text('Samehadaku'), findsNothing);
    // Sakelar 18+ dicabut total (gate umur dihapus).
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Sumber 18+ / belum dinilai'), findsNothing);
  });

  testWidgets('sakelar 18+ dicabut total dari layar', (tester) async {
    final manager = HutatsuSiteExtManager(store: _MemoryStore());
    await tester.pumpWidget(
      MaterialApp(
        home: HutatsuSiteExtScreen(
          manager: manager,
          contextProvider: _adult,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sumber 18+ / belum dinilai'), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });
}
