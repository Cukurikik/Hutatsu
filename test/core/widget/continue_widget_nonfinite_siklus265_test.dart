import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';

void main() {
  group('continue widget non-finite episode number siklus265', () {
    String line(double? number) => continueEpisodeLine(
      number: number,
      duration: const Duration(minutes: 20),
      position: const Duration(minutes: 11),
      labels: ContinueWidgetLabels.english,
    );

    test('non-finite number is unnumbered, never throws', () {
      for (final number in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(line(number), 'Episode · 9 min left');
      }
    });

    test('finite and null numbers keep their exact line', () {
      expect(line(4.5), 'Episode 4.5 · 9 min left');
      expect(line(4), 'Episode 4 · 9 min left');
      expect(line(null), 'Episode · 9 min left');
    });
  });
}
