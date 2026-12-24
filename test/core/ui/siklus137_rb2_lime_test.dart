import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/backdrop_focus.dart';

void main() {
  final base = List<double>.filled(20, 0.05);

  test('siklus137: interest column above 1 stays centred', () {
    expect(horizontalBias(<double>[...base]..[0] = 2.0, 0.4), 0);
    expect(horizontalBias(<double>[...base]..[19] = 2.0, 0.4), 0);
    expect(horizontalBias(<double>[...base]..[10] = 1.0001, 0.4), 0);
  });

  test('siklus137: exact spike and flat profile are unchanged', () {
    expect(horizontalBias(<double>[...base]..[0] = 1.0, 0.4), -1.0);
    expect(horizontalBias(<double>[...base]..[19] = 1.0, 0.4), 1.0);
    expect(horizontalBias(base, 0.4), 0);
  });
}
