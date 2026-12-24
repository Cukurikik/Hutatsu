import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/backdrop_focus.dart';

void main() {
  final base = List<double>.filled(20, 0.01);

  test('negative interest column stays centred instead of extreme bias', () {
    expect(horizontalBias(List<double>.filled(20, -0.05), 0.4), 0);
    expect(horizontalBias([...base]..[10] = -5.0, 0.4), 0);
    expect(horizontalBias([...base]..[0] = -1.0, 0.4), 0);
  });

  test('non-negative finite interest is unchanged', () {
    expect(
      horizontalBias([...base]..[18] = 1.0, 0.4),
      closeTo(0.8333333333333333, 1e-12),
    );
    expect(horizontalBias(base, 0.4), 0);
    expect(horizontalBias(List<double>.filled(20, 0), 0.4), 0);
  });
}
