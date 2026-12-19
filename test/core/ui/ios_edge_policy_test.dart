import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/ios_edge_policy.dart';

void main() {
  group('swipeBackReservedWidth', () {
    test('iOS reserves at least the Cupertino edge width', () {
      expect(
        swipeBackReservedWidth(
          platform: TargetPlatform.iOS,
          systemGestureLeft: 0,
        ),
        kIosSwipeBackEdgeWidth,
      );
    });

    test('iOS widens to a larger reported system gesture inset', () {
      expect(
        swipeBackReservedWidth(
          platform: TargetPlatform.iOS,
          systemGestureLeft: 34,
        ),
        34,
      );
    });

    test('iOS reservation is capped', () {
      expect(
        swipeBackReservedWidth(
          platform: TargetPlatform.iOS,
          systemGestureLeft: 200,
        ),
        kIosSwipeBackEdgeCap,
      );
    });

    test('non-iOS reserves nothing, whatever the inset', () {
      for (final platform in [
        TargetPlatform.android,
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        expect(
          swipeBackReservedWidth(platform: platform, systemGestureLeft: 40),
          0,
          reason: '$platform must keep the existing edge behaviour',
        );
      }
    });

    test('bogus insets fall back to the edge width on iOS', () {
      for (final inset in [-5.0, double.nan, double.infinity]) {
        expect(
          swipeBackReservedWidth(
            platform: TargetPlatform.iOS,
            systemGestureLeft: inset,
          ),
          kIosSwipeBackEdgeWidth,
        );
      }
    });
  });

  group('edgeSwipeOwner', () {
    test('player edge belongs to swipe-back', () {
      expect(
        edgeSwipeOwner(EdgeSwipeSurface.player),
        EdgeSwipeOwner.routeSwipeBack,
      );
    });

    test('paged reader edge belongs to page-turn', () {
      expect(
        edgeSwipeOwner(EdgeSwipeSurface.readerPaged),
        EdgeSwipeOwner.contentPageTurn,
      );
    });

    test('scrolling reader edge belongs to swipe-back', () {
      expect(
        edgeSwipeOwner(EdgeSwipeSurface.readerScroll),
        EdgeSwipeOwner.routeSwipeBack,
      );
    });
  });

  group('floatingEdgeOffset', () {
    test('adds the safe inset to the base offset', () {
      expect(floatingEdgeOffset(base: 16, padding: 47), 63);
      expect(floatingEdgeOffset(base: 16, padding: 34), 50);
    });

    test('zero or bogus padding keeps the base offset', () {
      expect(floatingEdgeOffset(base: 16, padding: 0), 16);
      expect(floatingEdgeOffset(base: 16, padding: -3), 16);
      expect(floatingEdgeOffset(base: 16, padding: double.nan), 16);
    });
  });

  group('symmetricChromePadding', () {
    test('iOS landscape notch grows both margins to the larger inset', () {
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
          platform: TargetPlatform.iOS,
          base: 44,
          paddingLeft: 0,
          paddingRight: 47,
        ),
        47,
      );
    });

    test('iOS portrait keeps the base margin', () {
      expect(
        symmetricChromePadding(
          platform: TargetPlatform.iOS,
          base: 32,
          paddingLeft: 0,
          paddingRight: 0,
        ),
        32,
      );
    });

    test('Android cutout never shunts the bar', () {
      expect(
        symmetricChromePadding(
          platform: TargetPlatform.android,
          base: 32,
          paddingLeft: 80,
          paddingRight: 0,
        ),
        32,
      );
    });
  });

  group('clampFloatingPosition', () {
    ({double left, double top}) clampAt(double fx, double fy) =>
        clampFloatingPosition(
          fractionX: fx,
          fractionY: fy,
          screenWidth: 800,
          screenHeight: 400,
          size: 46,
          paddingLeft: 47,
          paddingTop: 0,
          paddingRight: 47,
          paddingBottom: 21,
        );

    test('keeps the button clear of notch and home indicator', () {
      final pos = clampAt(0, 1);
      expect(pos.left, 47 + 8);
      expect(pos.top, 400 - 21 - 8 - 46);
    });

    test('right edge clears the opposite notch side', () {
      final pos = clampAt(1, 0);
      expect(pos.left, 800 - 47 - 8 - 46);
      expect(pos.top, 8);
    });

    test('mid-screen position is untouched', () {
      final pos = clampAt(0.5, 0.5);
      expect(pos.left, 400);
      expect(pos.top, 200);
    });

    test('portrait status bar and home indicator bound the clamp', () {
      final pos = clampFloatingPosition(
        fractionX: 0,
        fractionY: 0,
        screenWidth: 390,
        screenHeight: 844,
        size: 46,
        paddingLeft: 0,
        paddingTop: 47,
        paddingRight: 0,
        paddingBottom: 34,
      );
      expect(pos.left, 8);
      expect(pos.top, 47 + 8);
    });

    test('tiny safe area pins instead of inverting', () {
      final pos = clampFloatingPosition(
        fractionX: 1,
        fractionY: 1,
        screenWidth: 100,
        screenHeight: 100,
        size: 46,
        paddingLeft: 47,
        paddingTop: 47,
        paddingRight: 47,
        paddingBottom: 47,
      );
      expect(pos.left, 47 + 8);
      expect(pos.top, 47 + 8);
    });

    test('bogus fractions clamp to the start edges', () {
      final pos = clampAt(double.nan, double.infinity);
      expect(pos.left, 47 + 8);
      expect(pos.top, 8);
    });
  });
}
