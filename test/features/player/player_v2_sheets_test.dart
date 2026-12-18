import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/player_v2_sheets.dart';

void main() {
  testWidgets('SpeedSheet shows presets and fine slider, chip selects',
      (tester) async {
    double? picked;
    double? fine;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpeedSheet(
            currentRate: 1.0,
            onSelect: (r) => picked = r,
            onFineSelect: (r) => fine = r,
          ),
        ),
      ),
    );
    expect(find.text('Playback Speed'), findsOneWidget);
    expect(find.text('Fine speed'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    await tester.tap(find.text('1.5x'));
    expect(picked, 1.5);
    expect(fine, isNull);
  });
}
