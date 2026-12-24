import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus146 TV animate off, timed rotation kept', () {
    const tv = MotionPolicy(reduced: false, isTv: true);
    expect(tv.animate, isFalse);
    expect(tv.autoAdvanceAllowed, isTrue);
    expect(tv.parallaxAllowed, isFalse);
    expect(tv.pressScale(true), 1.0);
  });

  test('siklus146 phone and reduced animate unchanged', () {
    const phone = MotionPolicy(reduced: false, isTv: false);
    expect(phone.animate, isTrue);
    expect(phone.autoAdvanceAllowed, isTrue);
    const reduced = MotionPolicy(reduced: true, isTv: false);
    expect(reduced.animate, isFalse);
    expect(reduced.autoAdvanceAllowed, isFalse);
  });
}
