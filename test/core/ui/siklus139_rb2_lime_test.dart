import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/ui/motion_system.dart";

void main() {
  const policy = MotionPolicy(reduced: false, isTv: false);

  test("siklus139 policy non-finite offset stays centred at scale 1", () {
    expect(policy.parallaxOffset(double.nan), 0);
    expect(policy.carouselScale(double.nan), 1);
    expect(policy.parallaxOffset(double.infinity), 0);
    expect(policy.carouselScale(double.infinity), 1);
    expect(policy.parallaxOffset(double.negativeInfinity), 0);
    expect(policy.carouselScale(double.negativeInfinity), 1);
  });

  test("siklus139 policy finite offset unchanged", () {
    expect(policy.parallaxOffset(0.5), 0.5);
    expect(policy.parallaxOffset(2), 1);
    expect(policy.carouselScale(0.5), closeTo(0.97, 1e-12));
    expect(policy.carouselScale(1), closeTo(0.94, 1e-12));
    const reduced = MotionPolicy(reduced: true, isTv: false);
    expect(reduced.parallaxOffset(0.5), 0);
    expect(reduced.carouselScale(0.5), 1);
  });
}
