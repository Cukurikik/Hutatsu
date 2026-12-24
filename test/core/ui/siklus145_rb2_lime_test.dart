import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus145 TV press does not scale or animate', () {
    const tv = MotionPolicy(reduced: false, isTv: true);
    expect(tv.pressScale(true), 1.0);
    expect(tv.duration(MotionDurations.press), Duration.zero);
    expect(tv.autoAdvanceAllowed, isTrue);
  });

  test('siklus145 phone press and reduced unchanged', () {
    const phone = MotionPolicy(reduced: false, isTv: false);
    expect(phone.pressScale(true), 0.97);
    expect(phone.pressScale(false), 1.0);
    expect(phone.duration(MotionDurations.press), MotionDurations.press);
    const reduced = MotionPolicy(reduced: true, isTv: false);
    expect(reduced.pressScale(true), 1.0);
    expect(reduced.duration(MotionDurations.press), Duration.zero);
  });
}
