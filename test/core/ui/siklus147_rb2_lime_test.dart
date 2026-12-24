import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus147 negative duration collapses to zero, tokens exact', () {
    const phone = MotionPolicy(reduced: false, isTv: false);
    const neg = Duration(milliseconds: -250);
    expect(phone.duration(neg), Duration.zero);
    expect(motionDuration(neg, MotionPlan.full), Duration.zero);
    expect(phone.duration(Duration.zero), Duration.zero);
    expect(phone.duration(MotionDurations.standard),
        MotionDurations.standard);
    expect(motionDuration(MotionDurations.standard, MotionPlan.full),
        MotionDurations.standard);
    expect(motionDuration(MotionDurations.standard, MotionPlan.reduced),
        Duration.zero);
  });
}
