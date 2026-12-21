import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/features/settings/source_priority_screen.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('source priority reason follows the app locale (id)', () async {
    final l10n = await AppLocalizations.delegate.load(
      const Locale('id'),
    );
    expect(
      reasonForSource(l10n: l10n, plays: 47, health: SourceHealth.ok),
      'diputar 47 kali',
    );
    expect(
      reasonForSource(l10n: l10n, plays: 99, health: SourceHealth.dead),
      'belum lama ini tidak bekerja',
    );
    expect(l10n.sourcePriorityUnpinAll, 'Lepas semua sematan');
    expect(l10n.sourcePriorityNoSources, 'Tidak ada sumber terpasang');
  });

  test('source priority keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.sourcePriorityDeadReason, isNotEmpty);
      expect(l10n.sourcePriorityPlayedTimes(3), contains('3'));
      expect(l10n.sourcePrioritySlow, isNotEmpty);
      expect(l10n.sourcePriorityMoveFootnote, isNotEmpty);
      expect(l10n.sourcePriorityDragFootnote, isNotEmpty);
      expect(l10n.sourcePriorityTryTopPrefix, isNotEmpty);
      expect(l10n.sourcePrioritySourceSingular, isNotEmpty);
      expect(l10n.sourcePrioritySourcePlural, isNotEmpty);
      expect(l10n.sourcePriorityTryFewer, isNotEmpty);
      expect(l10n.sourcePriorityTryMore, isNotEmpty);
      expect(l10n.sourcePriorityAutoResolveNote, isNotEmpty);
      expect(l10n.sourcePriorityUnpinAll, isNotEmpty);
      expect(l10n.sourcePriorityNoSources, isNotEmpty);
      expect(l10n.sourcePriorityStopsHereMove, isNotEmpty);
      expect(l10n.sourcePriorityStopsHereDrag, isNotEmpty);
      expect(l10n.sourcePriorityMoveUp('X'), contains('X'));
      expect(l10n.sourcePriorityMoveDown('X'), contains('X'));
    }
  });
}
