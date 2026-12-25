import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/ui/image_gallery.dart";

void main() {
  test("siklus141 image gallery gate carries no Kids leg", () {
    final src = File("lib/core/ui/image_gallery.dart").readAsStringSync();
    expect(src.contains("isKids"), isFalse);
    expect(src.contains("Kids"), isFalse);
    expect(src.contains("GalleryBlock.kids"), isFalse);
  });

  test("siklus141 detail gallery wiring carries no Kids leg", () {
    final src =
        File("lib/features/detail/detail_screen.dart").readAsStringSync();
    expect(src.contains("isKids: store?.activeProfile.isKids"), isFalse);
  });

  test("siklus141 identity incognito still fail-closed, no adult toggle", () {
    const unknown = ImageGalleryGate(
      identityLoaded: false,
      incognito: false,
    );
    expect(
      unknown.blockFor(isAdult: true, adultKnown: true),
      GalleryBlock.identityUnknown,
    );
    const incognito = ImageGalleryGate(
      identityLoaded: true,
      incognito: true,
    );
    expect(
      incognito.blockFor(isAdult: false, adultKnown: false),
      GalleryBlock.incognito,
    );
    const noAdultToggle = ImageGalleryGate(
      identityLoaded: true,
      incognito: false,
    );
    // Gate umur dihapus total: tidak ada adult toggle yang mengunci.
    expect(noAdultToggle.blockFor(isAdult: true, adultKnown: true), isNull);
    const open = ImageGalleryGate(
      identityLoaded: true,
      incognito: false,
    );
    expect(open.blockFor(isAdult: true, adultKnown: true), isNull);
    expect(open.blockFor(isAdult: false, adultKnown: true), isNull);
  });
}
