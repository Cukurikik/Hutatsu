import 'package:alchemist/alchemist.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/player/next_up_pill.dart';

/// First Alchemist golden: the player Up Next pill in two countdown states.
/// CI mode only (see flutter_test_config.dart): Ahem font, obscured text,
/// no shadows, so the PNG is identical on every host. Empty thumbnail keeps
/// the scenario free of network image loading.
void main() {
  group('NextUpPill golden', () {
    goldenTest(
      'renders countdown states',
      fileName: 'next_up_pill',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 320),
        children: [
          GoldenTestScenario(
            name: 'six seconds left',
            child: _pill(remainingMs: 6000),
          ),
          GoldenTestScenario(
            name: 'one second left',
            child: _pill(remainingMs: 1000),
          ),
        ],
      ),
    );
  });
}

Widget _pill({required int remainingMs}) {
  return Theme(
    data: ThemeData.dark(),
    child: Material(
      color: Colors.transparent,
      child: NextUpPill(
        remainingMs: ValueNotifier<int>(remainingMs),
        totalMs: 10000,
        header: (seconds) => 'UP NEXT \u00b7 ${seconds}s',
        title: 'Episode 2',
        thumbUrl: const ImageUrl(''),
        onPlay: () {},
        onDismiss: () {},
      ),
    ),
  );
}
