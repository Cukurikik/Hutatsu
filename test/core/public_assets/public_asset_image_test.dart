import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/public_assets/public_asset_image.dart';
import 'package:hutatsu/core/public_assets/public_asset_resolver.dart';

void main() {
  const fallback = ColoredBox(
    key: Key('local-fallback'),
    color: Color(0xFF101014),
  );

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(home: SizedBox(width: 180, height: 270, child: child)),
      );

  testWidgets('placeholder resolves via variant chain, no headers',
      (tester) async {
    await pump(
      tester,
      const PublicAssetImage(
        assetKey: PublicAssetImage.placeholderCoverKey,
        fallback: fallback,
        resolver: PublicAssetResolver(baseUrl: 'https://cdn.example.com'),
      ),
    );
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(
      image.imageUrl,
      'https://cdn.example.com/placeholder/placeholder-v1.png?v=w320',
    );
    expect(image.httpHeaders, isNull);
  });

  testWidgets('unconfigured resolver is inert: fallback, no request',
      (tester) async {
    await pump(
      tester,
      const PublicAssetImage(
        assetKey: PublicAssetImage.placeholderCoverKey,
        fallback: fallback,
        resolver: PublicAssetResolver(baseUrl: ''),
      ),
    );
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byKey(const Key('local-fallback')), findsOneWidget);
  });

  testWidgets('user-bound and traversal keys never resolve', (tester) async {
    for (final key in [
      'avatar/user-1.png',
      'placeholder/../secret.png',
      'placeholder/cover.png?token=x',
      'https://evil.example/cover.png',
    ]) {
      await pump(
        tester,
        PublicAssetImage(
          assetKey: key,
          fallback: fallback,
          resolver: const PublicAssetResolver(
            baseUrl: 'https://cdn.example.com',
          ),
        ),
      );
      expect(find.byType(CachedNetworkImage), findsNothing, reason: key);
      expect(find.byKey(const Key('local-fallback')), findsOneWidget);
    }
  });

  testWidgets('failed variant falls through to original then fallback',
      (tester) async {
    await pump(
      tester,
      const PublicAssetImage(
        assetKey: PublicAssetImage.placeholderCoverKey,
        fallback: fallback,
        resolver: PublicAssetResolver(baseUrl: 'https://cdn.example.com'),
      ),
    );
    // Established pattern (source_picker_icons_test): the
    // errorWidget builder IS the fallback step, so invoking it
    // exercises the chain without cache-manager IO timing.
    final variant = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(variant.imageUrl, endsWith('?v=w320'));
    final original = variant.errorWidget!(
      tester.element(find.byType(CachedNetworkImage)),
      variant.imageUrl,
      Exception('quota'),
    ) as CachedNetworkImage;
    expect(
      original.imageUrl,
      'https://cdn.example.com/placeholder/placeholder-v1.png',
    );
    expect(original.httpHeaders, isNull);
    final landed = original.errorWidget!(
      tester.element(find.byType(CachedNetworkImage)),
      original.imageUrl,
      Exception('dead worker'),
    );
    expect(landed, same(fallback));
    expect(tester.takeException(), isNull);
  });
}
