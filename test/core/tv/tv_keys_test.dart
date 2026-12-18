import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show TraversalDirection;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_keys.dart';

KeyEvent _event(LogicalKeyboardKey key, String phase) {
  // The physical key is irrelevant to classification; only the logical
  // key and the event type matter.
  const physical = PhysicalKeyboardKey.keyA;
  return switch (phase) {
    'down' => KeyDownEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    ),
    'repeat' => KeyRepeatEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    ),
    _ => KeyUpEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    ),
  };
}

void main() {
  group('TvKeyEvent classification table (key x phase)', () {
    // (key, direction, isOk, isBack) for every key proven in lib/, plus
    // keys outside the classification that must stay unclassified.
    final table = <(LogicalKeyboardKey, TraversalDirection?, bool, bool)>[
      (LogicalKeyboardKey.arrowUp, TraversalDirection.up, false, false),
      (LogicalKeyboardKey.arrowDown, TraversalDirection.down, false, false),
      (LogicalKeyboardKey.arrowLeft, TraversalDirection.left, false, false),
      (LogicalKeyboardKey.arrowRight, TraversalDirection.right, false, false),
      (LogicalKeyboardKey.select, null, true, false),
      (LogicalKeyboardKey.enter, null, true, false),
      (LogicalKeyboardKey.gameButtonA, null, true, false),
      (LogicalKeyboardKey.goBack, null, false, true),
      (LogicalKeyboardKey.escape, null, false, true),
      // Outside the classification: handlers keep these explicit.
      (LogicalKeyboardKey.pageDown, null, false, false),
      (LogicalKeyboardKey.pageUp, null, false, false),
      (LogicalKeyboardKey.backspace, null, false, false),
      (LogicalKeyboardKey.contextMenu, null, false, false),
      (LogicalKeyboardKey.mediaTrackNext, null, false, false),
      (LogicalKeyboardKey.mediaTrackPrevious, null, false, false),
      (LogicalKeyboardKey.keyA, null, false, false),
      // Not Back today; classifying them would be a behavior change.
      (LogicalKeyboardKey.browserBack, null, false, false),
      (LogicalKeyboardKey.gameButtonB, null, false, false),
    ];
    for (final (key, direction, isOk, isBack) in table) {
      test('${key.keyLabel} classifies the same in every phase', () {
        for (final phase in ['down', 'repeat', 'up']) {
          final event = _event(key, phase);
          expect(event.direction, direction, reason: '$key $phase direction');
          expect(event.isOk, isOk, reason: '$key $phase isOk');
          expect(event.isBack, isBack, reason: '$key $phase isBack');
        }
      });
    }
  });

  group('TvKeyEvent phase gates', () {
    test('down/repeat/up are mutually exclusive and exact', () {
      final down = _event(LogicalKeyboardKey.arrowDown, 'down');
      expect((down.isDown, down.isRepeat, down.isUp), (true, false, false));
      final repeat = _event(LogicalKeyboardKey.arrowDown, 'repeat');
      expect((repeat.isDown, repeat.isRepeat, repeat.isUp), (false, true, false));
      final up = _event(LogicalKeyboardKey.arrowDown, 'up');
      expect((up.isDown, up.isRepeat, up.isUp), (false, false, true));
    });

    test('isDownOrRepeat equals the old down-or-repeat gate shapes', () {
      for (final phase in ['down', 'repeat', 'up']) {
        final event = _event(LogicalKeyboardKey.arrowUp, phase);
        // Positive shape (search backspace): is KeyDown || is KeyRepeat.
        expect(
          event.isDownOrRepeat,
          event is KeyDownEvent || event is KeyRepeatEvent,
          reason: phase,
        );
        // Negative shape (row-list/detail/layout): is! Down && is! Repeat.
        expect(
          !event.isDownOrRepeat,
          event is! KeyDownEvent && event is! KeyRepeatEvent,
          reason: phase,
        );
      }
    });

    test('isUp equals the negative not-up gate shape (my-list/schedule)', () {
      // Those handlers keep the negative shape as `event.isUp || ...`, so
      // down and repeat both pass and only up is ignored, exactly as the
      // old `event is KeyUpEvent || ...` gate behaved.
      for (final phase in ['down', 'repeat', 'up']) {
        final event = _event(LogicalKeyboardKey.arrowRight, phase);
        expect(event.isUp, event is KeyUpEvent, reason: phase);
      }
      expect(_event(LogicalKeyboardKey.arrowRight, 'down').isUp, isFalse);
      expect(_event(LogicalKeyboardKey.arrowRight, 'repeat').isUp, isFalse);
      expect(_event(LogicalKeyboardKey.arrowRight, 'up').isUp, isTrue);
    });

    test('okKeys and backKeys are exactly the proven sets', () {
      expect(okKeys, {
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.gameButtonA,
      });
      expect(backKeys, {
        LogicalKeyboardKey.goBack,
        LogicalKeyboardKey.escape,
      });
    });
  });

  group('migrated cluster sweep', () {
    const migrated = [
      'lib/core/tv/tv_focusable.dart',
      'lib/core/tv/tv_row_list_nav.dart',
      'lib/core/tv/tv_text_field.dart',
      'lib/core/tv/tv_episode_range_chips.dart',
      'lib/features/detail/detail_screen_tv.dart',
      'lib/features/detail/detail_tv_actions.dart',
      'lib/features/detail/detail_tv_backdrop.dart',
      'lib/features/detail/detail_tv_episode_card.dart',
      'lib/features/detail/detail_tv_episode_dialog.dart',
      'lib/features/detail/detail_tv_episode_list.dart',
      'lib/features/detail/detail_tv_hero_widgets.dart',
      'lib/features/detail/detail_tv_playback.dart',
      'lib/features/detail/detail_tv_rows.dart',
      'lib/features/detail/detail_tv_stage.dart',
      'lib/features/detail/detail_tv_synopsis.dart',
      'lib/features/home/my_list_screen_tv.dart',
      'lib/features/home/tv_search_input_screen.dart',
      'lib/features/schedule/schedule_screen_tv.dart',
      'lib/features/shell/root_shell_tv.dart',
    ];

    test('no raw arrow/back/ok classification left in migrated files', () {
      for (final path in migrated) {
        final source = File(path).readAsStringSync();
        expect(source.contains('LogicalKeyboardKey.arrow'), isFalse,
            reason: path);
        expect(source.contains('LogicalKeyboardKey.goBack'), isFalse,
            reason: path);
        expect(source.contains('LogicalKeyboardKey.escape'), isFalse,
            reason: path);
        expect(source.contains('okKeys.contains'), isFalse, reason: path);
      }
    });

    test('player back checks migrated to backKeys (god-file ronde 4)', () {
      // The exo player back checks (exactly {goBack, escape}) now go
      // through backKeys; arrow comparisons stay explicit because the
      // handlers branch per direction (hold-to-seek, row exit).
      var backSites = 0;
      for (final path in [
        'lib/features/player/tv_exo_keys.dart',
        'lib/features/player/tv_exo_build.dart',
        'lib/features/player/tv_exo_controls.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source.contains('LogicalKeyboardKey.goBack'), isFalse,
            reason: path);
        expect(source.contains('LogicalKeyboardKey.escape'), isFalse,
            reason: path);
        backSites += 'backKeys.contains'.allMatches(source).length;
      }
      expect(backSites, 3);
      for (final path in [
        'lib/features/player/player_tv_controls.dart',
        'lib/features/player/player_sheets_style.dart',
        'lib/features/player/tv_track_menu.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source.contains('LogicalKeyboardKey.arrow'), isTrue,
            reason: path);
      }
    });
  });
}
