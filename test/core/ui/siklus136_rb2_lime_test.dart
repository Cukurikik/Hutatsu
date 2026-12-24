import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/backdrop_focus.dart';

Future<MemoryImage> _image(bool left) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 320, 180),
    ui.Paint()..color = const ui.Color(0xFF141414),
  );
  for (var y = 40; y < 140; y += 8) {
    for (var x = left ? 20 : 220; x < (left ? 100 : 300); x += 8) {
      canvas.drawRect(
        ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 8, 8),
        ui.Paint()
          ..color = ((x + y) ~/ 8).isEven
              ? const ui.Color(0xFFEBEBEB)
              : const ui.Color(0xFF282828),
      );
    }
  }
  final image = await recorder.endRecording().toImage(320, 180);
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  return MemoryImage(png.buffer.asUint8List());
}

void main() {
  testWidgets('blank key never shares a cached focus profile', (tester) async {
    await tester.runAsync(() async {
      expect(await backdropFocusFor(await _image(true), key: ''), isNull);
      expect(await backdropFocusFor(await _image(false), key: '  '), isNull);
      expect(backdropFocusCached(''), isNull);
      expect(backdropFocusCached('  '), isNull);
    });
  });

  testWidgets('a real key still computes and caches its own profile', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final focus = await backdropFocusFor(
        await _image(false),
        key: 'siklus136-right',
      );
      expect(focus, isNotNull);
      expect(focus!.biasFor(0.73), greaterThan(0.3));
      expect(backdropFocusCached('siklus136-right'), isNotNull);
    });
  });
}
