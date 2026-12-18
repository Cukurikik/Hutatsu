import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/image_gallery.dart';
import 'package:photo_view_pro/photo_view_pro.dart';

ImageGalleryGate gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool adultToggleOn = false,
}) => ImageGalleryGate(
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  adultToggleOn: adultToggleOn,
);

void main() {
  group('ImageGalleryGate', () {
    test('proven non-adult opens for anyone, Kids included', () {
      final g = gate(isKids: true, incognito: true, identityLoaded: false);
      expect(g.blockFor(isAdult: false, adultKnown: true), isNull);
    });

    test('adult needs identity, non-Kids, no incognito, toggle on', () {
      expect(
        gate(identityLoaded: false, adultToggleOn: true)
            .blockFor(isAdult: true, adultKnown: true),
        GalleryBlock.identityUnknown,
      );
      expect(
        gate(isKids: true, adultToggleOn: true)
            .blockFor(isAdult: true, adultKnown: true),
        GalleryBlock.kids,
      );
      expect(
        gate(incognito: true, adultToggleOn: true)
            .blockFor(isAdult: true, adultKnown: true),
        GalleryBlock.incognito,
      );
      expect(
        gate().blockFor(isAdult: true, adultKnown: true),
        GalleryBlock.adultToggleOff,
      );
      expect(
        gate(adultToggleOn: true).blockFor(isAdult: true, adultKnown: true),
        isNull,
      );
    });

    test('unknown adult status is treated as adult, never opens by default',
        () {
      expect(
        gate().blockFor(isAdult: false, adultKnown: false),
        GalleryBlock.adultToggleOff,
      );
      expect(
        gate(isKids: true, adultToggleOn: true)
            .blockFor(isAdult: false, adultKnown: false),
        GalleryBlock.kids,
      );
    });
  });

  group('dedupeGalleryImages', () {
    test('skips empty and duplicate urls, keeps order', () {
      final images = dedupeGalleryImages([
        'https://x/poster.jpg',
        null,
        '',
        '  ',
        'https://x/poster.jpg',
        ' https://x/banner.jpg ',
      ]);
      expect(images.map((i) => i.url), [
        'https://x/poster.jpg',
        'https://x/banner.jpg',
      ]);
    });

    test('caps the gallery', () {
      final images = dedupeGalleryImages(
        [for (var i = 0; i < 30; i++) 'https://x/$i.jpg'],
      );
      expect(images, hasLength(12));
    });

    test('strips native-client marker headers, keeps wire headers', () {
      final images = dedupeGalleryImages(
        ['https://x/poster.jpg'],
        headers: const {
          'x-ani-src': '7',
          'X-Mihon-Src': '9',
          'Referer': 'https://x/',
        },
      );
      expect(images.single.headers, {'Referer': 'https://x/'});
      expect(galleryWireHeaders(const {'x-kota-src': 'a'}), isNull);
      expect(galleryWireHeaders(null), isNull);
    });
  });

  group('openImageGallery', () {
    Future<BuildContext> pumpHost(WidgetTester tester) async {
      late BuildContext host;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      );
      return host;
    }

    testWidgets('blocked adult gallery opens nothing', (tester) async {
      final host = await pumpHost(tester);
      final opened = openImageGallery(
        host,
        images: const [GalleryImage(url: 'https://x/a.jpg')],
        title: 'T',
        isAdult: true,
        adultKnown: true,
        gate: gate(),
      );
      await tester.pump();
      expect(opened, isFalse);
      expect(find.byType(ImageGalleryScreen), findsNothing);
      expect(find.byType(PhotoViewGallery), findsNothing);
    });

    testWidgets('empty gallery opens nothing', (tester) async {
      final host = await pumpHost(tester);
      final opened = openImageGallery(
        host,
        images: const [],
        title: 'T',
        isAdult: false,
        adultKnown: true,
        gate: gate(),
      );
      await tester.pump();
      expect(opened, isFalse);
      expect(find.byType(ImageGalleryScreen), findsNothing);
    });

    testWidgets('proven non-adult gallery opens with zoom viewer',
        (tester) async {
      final host = await pumpHost(tester);
      final opened = openImageGallery(
        host,
        images: const [
          GalleryImage(url: 'https://x/a.jpg'),
          GalleryImage(url: 'https://x/b.jpg'),
        ],
        title: 'T',
        isAdult: false,
        adultKnown: true,
        gate: gate(isKids: true),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(opened, isTrue);
      expect(find.byType(PhotoViewGallery), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
    });

    testWidgets('gate flipping closed closes the open gallery',
        (tester) async {
      final host = await pumpHost(tester);
      final flip = ValueNotifier<int>(0);
      var current = gate(adultToggleOn: true);
      final opened = openImageGallery(
        host,
        images: const [GalleryImage(url: 'https://x/a.jpg')],
        title: 'T',
        isAdult: true,
        adultKnown: true,
        gate: current,
        gateListenable: flip,
        gateBuilder: () => current,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(opened, isTrue);
      expect(find.byType(PhotoViewGallery), findsOneWidget);

      // 18+ toggle flipped off under the open gallery.
      current = gate(adultToggleOn: false);
      flip.value++;
      await tester.pump();
      // No image renders while blocked, even before the pop lands.
      expect(find.byType(PhotoViewGallery), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(ImageGalleryScreen), findsNothing);
    });
  });
}
