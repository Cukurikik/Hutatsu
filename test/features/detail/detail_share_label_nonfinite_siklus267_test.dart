
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_share_sheet.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

// Siklus267: Episode.number non-finite must not kill the
// detail share sheet. Infinity equals its own
// truncateToDouble(), so the old label called toInt() and
// threw Unsupported operation during build; NaN baked
// "Episode NaN" into the sheet. ShareLink already drops a
// non-finite ep param, so the label treats non-finite like
// a null number (episode title), finite/null unchanged.
void main() {
  Future<void> openSheet(WidgetTester t, double? number) async {
    final item = MediaItem(
      id: EntityId('https://example.com/frieren'),
      title: 'Frieren',
      url: WebUrl('https://example.com/frieren'),
      type: ProviderType.anime,
      sourceId: SourceId('cs:Example'),
    );
    final ep = Episode(
      id: EntityId('ep-1'),
      title: 'The Battle',
      number: number,
      season: 2,
      url: WebUrl('https://example.com/ep-1'),
    );
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showDetailShareSheet(
                  ctx,
                  item: item,
                  adult: false,
                  season: 2,
                  episode: ep,
                  snack: (_) {},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    // AY30: resume pin defaults OFF; include it explicitly.
    await t.ensureVisible(find.byType(SwitchListTile));
    await t.pumpAndSettle();
    await t.tap(find.byType(SwitchListTile));
    await t.pumpAndSettle();
  }

  testWidgets('non-finite number falls back to episode title', (t) async {
    for (final n in [double.infinity, double.negativeInfinity, double.nan]) {
      await openSheet(t, n);
      expect(t.takeException(), isNull, reason: 'number=$n');
      expect(
        find.text('Scan to open on S2 · Episode The Battle'),
        findsOneWidget,
        reason: 'number=$n',
      );
      expect(find.textContaining('NaN'), findsNothing);
      expect(find.textContaining('Infinity'), findsNothing);
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
    }
  });

  testWidgets('finite and null numbers keep exact labels', (t) async {
    await openSheet(t, 7);
    expect(find.text('Scan to open on S2 · Episode 7'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await openSheet(t, 4.5);
    expect(find.text('Scan to open on S2 · Episode 4.5'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await openSheet(t, null);
    expect(
      find.text('Scan to open on S2 · Episode The Battle'),
      findsOneWidget,
    );
  });
}
