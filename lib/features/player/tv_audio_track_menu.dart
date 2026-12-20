import 'package:flutter/material.dart';

import 'tv_track_menu.dart';

/// D-pad audio/subtitle track menu for the media_kit TV player.
///
/// The TV controls' "Audio & subs" button used to open the phone's
/// touch bottom sheet: two columns of InkWell rows with no autofocus,
/// so a remote could not reliably reach or see the audio tracks. The
/// ExoPlayer TV path already has a proper D-pad menu; this gives the
/// media_kit TV path the same treatment, reusing [TvTrackMenu].
///
/// The section builder is pure (plain values in, options out) so the
/// labelling/selection rules are unit-tested without a PlayerCubit.

/// One selectable track row's plain data.
class TvTrackChoice {
  const TvTrackChoice({
    required this.label,
    this.detail,
    this.selected = false,
    required this.onSelect,
  });

  final String label;

  /// Secondary detail (codec/channels), shown as the row trailing.
  final String? detail;
  final bool selected;
  final VoidCallback onSelect;
}

/// Build the Audio + Subtitles sections for the TV menu.
///
/// Audio always renders (even with zero/one track, as a selected
/// "Default" row) so the menu never looks broken on a single-audio
/// file — same rule as the ExoPlayer TV menu. Category rows (Sub/Dub)
/// precede the tracks when the title offers more than one.
List<TvMenuSection> tvAudioSubsSections({
  required String audioTitle,
  required String subtitlesTitle,
  required String defaultLabel,
  required String offLabel,
  List<({String label, bool selected, VoidCallback onSelect})> categories =
      const [],
  required List<TvTrackChoice> audioTracks,
  required List<TvTrackChoice> subtitleTracks,
  required bool subtitlesOff,
  required VoidCallback onSubtitlesOff,
}) {
  return [
    TvMenuSection(
      title: audioTitle,
      options: [
        for (final c in categories)
          TvMenuOption(
            label: c.label,
            selected: c.selected,
            onSelect: c.onSelect,
          ),
        if (audioTracks.isEmpty)
          TvMenuOption(
            label: defaultLabel,
            selected: true,
            // Sole Default row: info-only, skipped by D-pad focus
            // (TvMenuOption.enabled), bukan handler kosong.
            enabled: false,
          )
        else
          for (final t in audioTracks)
            TvMenuOption(
              label: t.label,
              trailing: t.detail,
              selected: t.selected,
              onSelect: t.onSelect,
            ),
      ],
    ),
    TvMenuSection(
      title: subtitlesTitle,
      options: [
        TvMenuOption(
          label: offLabel,
          selected: subtitlesOff,
          onSelect: onSubtitlesOff,
        ),
        for (final t in subtitleTracks)
          TvMenuOption(
            label: t.label,
            trailing: t.detail,
            selected: t.selected,
            onSelect: t.onSelect,
          ),
      ],
    ),
  ];
}

/// Full-screen D-pad panel hosting [tvAudioSubsSections]. Back/Escape
/// closes via [TvTrackMenu.onClose]; selection callbacks are the
/// caller's (they typically apply the track and pop).
class TvAudioSubsMenu extends StatelessWidget {
  const TvAudioSubsMenu({
    super.key,
    required this.title,
    required this.sections,
    required this.onClose,
    this.onInteract,
  });

  final String title;
  final List<TvMenuSection> sections;
  final VoidCallback onClose;
  final VoidCallback? onInteract;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      child: TvTrackMenu(
        title: title,
        sections: sections,
        onClose: onClose,
        onInteract: onInteract,
      ),
    );
  }
}
