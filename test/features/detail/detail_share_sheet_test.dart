import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_share_sheet.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:qr_flutter/qr_flutter.dart';

// The QR payload itself is asserted in share_target_test.dart
// (ShareLink.deepLinkForItem round-trips season/episode/adult);
// QrImageView keeps its data private, so here we assert the
// sheet renders the QR and its pin/adult state honestly.
void main() {
  Future<void> openSheet(
    WidgetTester t, {
    bool adult = false,
    Episode? episode,
  }) async {
    final item = MediaItem(
      id: EntityId('https://example.com/frieren'),
      title: 'Frieren',
      url: WebUrl('https://example.com/frieren'),
      type: ProviderType.anime,
      sourceId: SourceId('cs:Example'),
      isAdult: adult,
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
                  adult: adult,
                  season: 2,
                  episode: episode,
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
  }

  Episode ep() => Episode(
    id: EntityId('ep-42'),
    title: 'Episode 7',
    number: 7,
    season: 2,
    url: WebUrl('https://example.com/ep-42'),
  );

  // AY30: the resume pin is the sender's progress, so it
  // defaults OFF; including it is an explicit choice.
  testWidgets('QR defaults title-only, pin is opt-in', (t) async {
    await openSheet(t, episode: ep());
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Scan to open this title in Hutatsu'), findsOneWidget);
    expect(find.text('Include S2 · Episode 7'), findsOneWidget);
  });

  testWidgets('turning the episode pin on pins the exact episode', (t) async {
    await openSheet(t, episode: ep());
    await t.ensureVisible(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Scan to open on S2 · Episode 7'), findsOneWidget);
  });

  testWidgets('adult title shows 18+ warning before sharing', (t) async {
    await openSheet(t, adult: true, episode: ep());
    expect(find.text('18+'), findsOneWidget);
    expect(
      find.text('18+ title — the link only opens with 18+ sources on.'),
      findsOneWidget,
    );
  });
}
