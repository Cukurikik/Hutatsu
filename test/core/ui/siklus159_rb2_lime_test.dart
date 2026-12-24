import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/ios_edge_policy.dart';

void main() {
  group('siklus159 ios_edge_policy junk numerik fail-closed', () {
    test('floatingEdgeOffset base junk collapse, sah persis', () {
      expect(floatingEdgeOffset(base: double.nan, padding: 10), 10);
      expect(floatingEdgeOffset(base: -20, padding: 0), 0);
      expect(floatingEdgeOffset(base: double.infinity, padding: 5), 5);
      expect(floatingEdgeOffset(base: 16, padding: 47), 63);
      expect(floatingEdgeOffset(base: 16, padding: 0), 16);
    });

    test('symmetricChromePadding base junk collapse, sah persis', () {
      expect(
        symmetricChromePadding(
          platform: TargetPlatform.android,
          base: double.nan,
          paddingLeft: 0,
          paddingRight: 0,
        ),
        0,
      );
      expect(
        symmetricChromePadding(
          platform: TargetPlatform.android,
          base: -8,
          paddingLeft: 0,
          paddingRight: 0,
        ),
        0,
      );
      expect(
        symmetricChromePadding(
          platform: TargetPlatform.iOS,
          base: double.nan,
          paddingLeft: 10,
          paddingRight: 0,
        ),
        10,
      );
      expect(
        symmetricChromePadding(
          platform: TargetPlatform.iOS,
          base: 32,
          paddingLeft: 47,
          paddingRight: 0,
        ),
        47,
      );
      expect(
        symmetricChromePadding(
          platform: TargetPlatform.android,
          base: 32,
          paddingLeft: 47,
          paddingRight: 0,
        ),
        32,
      );
    });

    test('clampFloatingPosition screen/gap/size junk finite, sah persis', () {
      final screenNaN = clampFloatingPosition(
        fractionX: 0.5,
        fractionY: 0.5,
        screenWidth: double.nan,
        screenHeight: 800,
        size: 56,
        paddingLeft: 0,
        paddingTop: 0,
        paddingRight: 0,
        paddingBottom: 0,
      );
      expect(screenNaN.left, 8);
      expect(screenNaN.top, 400);

      final gapNaN = clampFloatingPosition(
        fractionX: 0.5,
        fractionY: 0.5,
        screenWidth: 400,
        screenHeight: 800,
        size: 56,
        paddingLeft: 0,
        paddingTop: 0,
        paddingRight: 0,
        paddingBottom: 0,
        gap: double.nan,
      );
      expect(gapNaN.left, 200);
      expect(gapNaN.top, 400);

      final sizeNaN = clampFloatingPosition(
        fractionX: 1,
        fractionY: 0.5,
        screenWidth: 400,
        screenHeight: 800,
        size: double.nan,
        paddingLeft: 0,
        paddingTop: 0,
        paddingRight: 0,
        paddingBottom: 0,
      );
      expect(sizeNaN.left, 392);

      final valid = clampFloatingPosition(
        fractionX: 0.5,
        fractionY: 0.5,
        screenWidth: 400,
        screenHeight: 800,
        size: 56,
        paddingLeft: 0,
        paddingTop: 0,
        paddingRight: 0,
        paddingBottom: 0,
      );
      expect(valid.left, 200);
      expect(valid.top, 400);
    });
  });
}
