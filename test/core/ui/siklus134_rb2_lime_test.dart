import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/backdrop_focus.dart';

void main() {
  final base = List<double>.filled(20, 0.01);

  test('NaN interest column stays centred instead of extreme bias', () {
    expect(horizontalBias([...base]..[0] = double.nan, 0.4), 0);
    expect(horizontalBias([...base]..[10] = double.nan, 0.4), 0);
    expect(horizontalBias(List<double>.filled(20, double.nan), 0.4), 0);
  });

  test('infinite interest column stays centred', () {
    expect(horizontalBias([...base]..[18] = double.infinity, 0.4), 0);
    expect(
      horizontalBias([...base]..[18] = double.negativeInfinity, 0.4),
      0,
    );
  });

  test('finite interest is unchanged', () {
    expect(
      horizontalBias([...base]..[18] = 1.0, 0.4),
      closeTo(0.8333333333333333, 1e-12),
    );
    expect(horizontalBias(base, 0.4), 0);
  });
}
