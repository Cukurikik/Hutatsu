import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extensions/secondary_extension_client.dart';
import 'package:hutatsu/features/sources/secondary_extension_compatibility_tile.dart';

Map<Object?, Object?> _map(Object? apiVersion, {String? status}) => {
  'packageName': 'com.example.ext',
  'extensionId': 'example',
  'category': 'ANIME',
  'language': 'id',
  'apiVersion': apiVersion,
  'nsfw': false,
  'compatibilityStatus': ?status,
};

void main() {
  group('matriks versi API extension sekunder (MIN=1 MAX=1)', () {
    test('apiVersion 1 compatible dan bisa bind', () {
      final e = DiscoveredSecondaryExtension.fromMap(_map(1));
      expect(e.compatibility, SecondaryExtensionCompatibility.compatible);
      expect(e.canBind, isTrue);
      expect(e.incompatibilityReason, isNull);
    });

    test('apiVersion 0 tooOld, terlihat, tidak bisa bind', () {
      final e = DiscoveredSecondaryExtension.fromMap(_map(0));
      expect(e.compatibility, SecondaryExtensionCompatibility.tooOld);
      expect(e.canBind, isFalse);
      expect(e.incompatibilityReason, contains('terlalu lama'));
    });

    test('apiVersion 2 tooNew (celah MAX), terlihat, tidak bisa bind', () {
      final e = DiscoveredSecondaryExtension.fromMap(_map(2));
      expect(e.compatibility, SecondaryExtensionCompatibility.tooNew);
      expect(e.canBind, isFalse);
      expect(e.incompatibilityReason, contains('lebih baru'));
    });

    test('apiVersion hilang invalid', () {
      final e = DiscoveredSecondaryExtension.fromMap(_map(null));
      expect(e.compatibility, SecondaryExtensionCompatibility.invalid);
      expect(e.canBind, isFalse);
      expect(e.incompatibilityReason, isNotNull);
    });

    test('apiVersion negatif dan non-angka invalid', () {
      for (final v in [-1, 'satu', 1.5]) {
        final e = DiscoveredSecondaryExtension.fromMap(_map(v));
        expect(
          e.compatibility,
          SecondaryExtensionCompatibility.invalid,
          reason: 'apiVersion=$v',
        );
        expect(e.canBind, isFalse);
      }
    });

    test('status dari native dihormati, alasan native diteruskan', () {
      final e = DiscoveredSecondaryExtension.fromMap({
        ..._map(2, status: 'tooNew'),
        'incompatibilityReason': 'alasan native',
      });
      expect(e.compatibility, SecondaryExtensionCompatibility.tooNew);
      expect(e.incompatibilityReason, 'alasan native');
    });

    test('status native tak dikenal jatuh ke hitungan apiVersion', () {
      final e = DiscoveredSecondaryExtension.fromMap(_map(1, status: 'aneh'));
      expect(e.compatibility, SecondaryExtensionCompatibility.compatible);
    });
  });

  testWidgets('tile manager menampilkan alasan dan menonaktifkan bind', (
    tester,
  ) async {
    final e = DiscoveredSecondaryExtension.fromMap(_map(2));
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SecondaryExtensionCompatibilityTile(
            extension: e,
            onBind: () => tapped = true,
          ),
        ),
      ),
    );
    expect(find.textContaining('lebih baru'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    await tester.tap(find.byType(FilledButton));
    expect(tapped, isFalse);
  });
}
