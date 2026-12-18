import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/managed_extension_catalog_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

const _openGate = ManagedExtensionCatalogGate(
  identityLoaded: true,
  isKidsProfile: false,
  incognito: false,
);

const _official = ManagedExtensionCatalogEntry(
  id: 'official.site',
  name: 'Official Site',
  origin: ManagedExtensionOrigin.official,
  ecosystem: 'Hutatsu',
  category: 'Anime',
  version: '1.0.0',
);

const _community = ManagedExtensionCatalogEntry(
  id: 'community.repo',
  name: 'Community Repo',
  origin: ManagedExtensionOrigin.community,
  ecosystem: 'Aniyomi',
  category: 'Manga',
  version: '2.0.0',
);

Widget _app(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
}

void main() {
  group('visibleManagedExtensionEntries', () {
    test('closed gates hide every entry', () {
      for (final gate in const [
        ManagedExtensionCatalogGate(),
        ManagedExtensionCatalogGate(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
        ),
        ManagedExtensionCatalogGate(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: true,
        ),
      ]) {
        expect(
          visibleManagedExtensionEntries(
            entries: const [_official, _community],
            gate: gate,
          ),
          isEmpty,
        );
      }
    });

    test('adult entries need the 18+ source toggle', () {
      const adult = ManagedExtensionCatalogEntry(
        id: 'community.adult',
        name: 'Adult Repo',
        origin: ManagedExtensionOrigin.community,
        needsAdultToggle: true,
      );
      expect(
        visibleManagedExtensionEntries(
          entries: const [adult],
          gate: _openGate,
        ),
        isEmpty,
      );
      expect(
        visibleManagedExtensionEntries(
          entries: const [adult],
          gate: const ManagedExtensionCatalogGate(
            identityLoaded: true,
            isKidsProfile: false,
            incognito: false,
            adultSourcesAllowed: true,
          ),
        ),
        [adult],
      );
    });

    test('duplicate IDs are dropped so community cannot impersonate official',
        () {
      const impersonator = ManagedExtensionCatalogEntry(
        id: 'official.site',
        name: 'Fake Official',
        origin: ManagedExtensionOrigin.community,
      );
      expect(
        visibleManagedExtensionEntries(
          entries: const [_official, impersonator, _community],
          gate: _openGate,
        ),
        [_community],
      );
    });

    test('origin filter and search use name ecosystem and category', () {
      expect(
        visibleManagedExtensionEntries(
          entries: const [_official, _community],
          gate: _openGate,
          origin: ManagedExtensionOrigin.community,
          query: 'aniyomi',
        ),
        [_community],
      );
      expect(
        visibleManagedExtensionEntries(
          entries: const [_official, _community],
          gate: _openGate,
          query: 'anime',
        ),
        [_official],
      );
    });
  });

  testWidgets('official is automatic and community installs only by tap',
      (tester) async {
    ManagedExtensionCatalogEntry? installed;
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        ManagedExtensionCatalogScreen(
          entries: const [_official, _community],
          gateOverride: _openGate,
          isTvOverride: false,
          onInstall: (entry) => installed = entry,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Official Site'), findsOneWidget);
    expect(find.text('Community Repo'), findsOneWidget);
    expect(find.text('Managed automatically'), findsOneWidget);
    expect(find.text('Unverified'), findsOneWidget);

    await tester.tap(find.text('Official Site'));
    await tester.pump();
    expect(installed, isNull);

    await tester.ensureVisible(find.text('Community Repo'));
    await tester.tap(find.text('Community Repo'));
    await tester.pump();
    expect(installed, _community);
  });

  testWidgets('closed gate shows generic unavailable without entry names',
      (tester) async {
    await tester.pumpWidget(
      _app(
        const ManagedExtensionCatalogScreen(
          entries: [_official, _community],
          gateOverride: ManagedExtensionCatalogGate(),
          isTvOverride: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Official Site'), findsNothing);
    expect(find.text('Community Repo'), findsNothing);
    expect(
      find.text('Extensions are unavailable for this profile or mode.'),
      findsOneWidget,
    );
  });

  testWidgets('empty production catalog is honest about missing index',
      (tester) async {
    await tester.pumpWidget(
      _app(
        const ManagedExtensionCatalogScreen(
          gateOverride: _openGate,
          isTvOverride: false,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text(
        'The managed extension index is not available yet. '
        'Nothing has been installed automatically.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('TV filter and community row are D-pad reachable',
      (tester) async {
    ManagedExtensionCatalogEntry? installed;
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        ManagedExtensionCatalogScreen(
          entries: const [_official, _community],
          gateOverride: _openGate,
          isTvOverride: true,
          onInstall: (entry) => installed = entry,
        ),
      ),
    );
    await tester.pump();

    // All chip autofocuses on TV. Right reaches Official, then Community.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Official Site'), findsNothing);
    expect(find.text('Community Repo'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(installed, _community);
  });
}
