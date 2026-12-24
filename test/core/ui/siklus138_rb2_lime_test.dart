import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus138 non-finite offset stays centred at scale 1', () {
    expect(parallaxForOffset(double.nan, MotionPlan.full), 0);
    expect(parallaxScaleForOffset(double.nan, MotionPlan.full), 1);
    expect(parallaxForOffset(double.infinity, MotionPlan.full), 0);
    expect(parallaxScaleForOffset(double.infinity, MotionPlan.full), 1);
    expect(parallaxForOffset(double.negativeInfinity, MotionPlan.full), 0);
    expect(parallaxScaleForOffset(double.negativeInfinity, MotionPlan.full), 1);
  });

  test('siklus138 finite offset unchanged', () {
    expect(parallaxForOffset(0.5, MotionPlan.full), 0.5);
    expect(parallaxForOffset(2, MotionPlan.full), 1);
    expect(parallaxScaleForOffset(0, MotionPlan.full), 1);
    expect(parallaxScaleForOffset(1, MotionPlan.full), closeTo(0.94, 1e-9));
    expect(parallaxForOffset(0.8, MotionPlan.reduced), 0);
    expect(parallaxScaleForOffset(0.8, MotionPlan.reduced), 1);
  });
}
