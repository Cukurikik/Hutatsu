// God-file ronde 4: diekstrak jadi library terpisah, tanpa
// perubahan perilaku.
import 'dart:async';
import 'package:media_kit/media_kit.dart' show AudioTrack, SubtitleTrack;
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/skip_service.dart';
import '../../core/theme/app_colors.dart';
import '../companion/tv_remote_settings.dart';
import 'player_controller.dart';
import 'player_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// Cast remote panel — shown full-screen while a Chromecast session is active.
// Hides the Video widget behind it and provides a seek bar + play/pause / ±10s
// / Stop casting controls bound to CastController's live position/duration.
// ─────────────────────────────────────────────────────────────────────────────

/// One static skeleton bar for the portrait loading shell.
class ShellBar extends StatelessWidget {
  const ShellBar({super.key, required this.width, required this.height, this.radius = 6});

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
/// Phone-remote adapter for this screen's mpv player on Android TV.
///
/// Reports the shared player state keys and runs the phone's playback
/// commands and TV settings through the same controller calls the in-player
/// controls and sheets make. Registered with [TvRemotePlayers] only on
/// Android TV.
class ScreenRemotePlayer implements TvRemotePlayer {
  /// Wraps the player screen [s].
  ScreenRemotePlayer(this.s);

  /// The player screen whose mpv player this adapter drives.
  final PlayerScreenState s;

  @override
  String get kind => 'mpv';

  /// True once the screen is mounted and its player session exists.
  bool get isReady => s.mounted && s.ready;

  /// Audio tracks offered to the phone, the same list as the in-player audio
  /// sheet (no 'auto' / 'no' entries).
  List<AudioTrack> get psAudio => s.psC.mediaAudioTracks;

  /// Subtitle tracks offered to the phone, the same list as the in-player
  /// subtitle sheet (no 'auto' / 'no' entries).
  List<SubtitleTrack> get psSubs => s.psC.mediaSubtitleTracks;

  /// Reads a JSON number (or numeric string) as an int, 0 when missing.
  static int psInt(Object? v) =>
      v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

  /// Episode label in the in-player episodes panel's style:
  /// `Episode N · title`, or `Episode N` when there is no real name.
  static String psEpisodeLabel(Episode e, int i) {
    final rawNumber = e.number;
    final n =
        (rawNumber != null && rawNumber.isFinite ? rawNumber.toInt() : null) ??
            (i + 1);
    final title = episodeDisplayTitle(e, number: n) ?? '';
    return title.isEmpty ? 'Episode $n' : 'Episode $n · $title';
  }

  /// The detected skip interval under [pos], or null when there is none.
  /// Unknown types fail closed, so the remote never offers a bare "Skip".
  SkipInterval? skipAt(Duration pos) => manualSkipAt(s.psC.currentSkips, pos);

  /// Opaque fingerprint of the episode, stream and track lists, so a source
  /// or track pick made from a stale phone list is refused.
  String optionsVersion() {
    final st = s.psC.state;
    return '${identityHashCode(this)}:${st.currentIndex}:'
        '${st.active?.url.hashCode}:'
        '${Object.hashAll([for (final t in psAudio) t.id, for (final t in psSubs) t.id, for (final q in st.qualities) q.quality])}';
  }

  /// Refuses a source or track pick made from an older list or episode.
  void guardOptions(Map<String, dynamic> cmd, String list) {
    if (cmd['optionsVersion'] != optionsVersion()) {
      throw StateError('Player options changed. Open the $list list again.');
    }
    if (psInt(cmd['episodeIndex']) != s.psC.state.currentIndex) {
      throw StateError('Episode changed. Refresh and try again.');
    }
  }

  /// Refuses a seek while the stream has no known length.
  void guardSeek() {
    if (s.psC.player.state.duration <= Duration.zero) {
      throw StateError('This stream cannot seek');
    }
  }

  @override
  Map<String, dynamic> state() {
    if (!isReady) return {'active': false};
    final c = s.psC;
    final st = c.state;
    final ps = c.player.state;
    final episodes = [
      for (final (i, e) in c.episodes.indexed) psEpisodeLabel(e, i),
    ];
    final index = st.currentIndex;
    final skip = s.skipIntroEnabled ? skipAt(ps.position) : null;
    final audio = psAudio;
    final subs = psSubs;
    return {
      'active': true,
      'playerForeground': ModalRoute.of(s.context)?.isCurrent == true,
      'title': s.widget.showTitle ?? 'Hutatsu',
      'episodeLabel': index >= 0 && index < episodes.length
          ? episodes[index]
          : '',
      'episodeIndex': index,
      'episodes': episodes,
      'optionsVersion': optionsVersion(),
      'positionMs': ps.position.inMilliseconds,
      'durationMs': ps.duration.inMilliseconds < 0
          ? 0
          : ps.duration.inMilliseconds,
      'playing': ps.playing,
      'buffering': st.loadingSources || ps.buffering,
      'volume': ps.volume.round().clamp(0, 100),
      'playbackError': st.error,
      'megaSkipEnabled': s.psMegaSkipEnabled,
      'megaSkipSeconds': s.psMegaSkipSeconds,
      'canSkipIntro': skip != null,
      'skipLabel': skip != null ? skipLabel(skip.type) : 'Skip Intro',
      'qualitySelection': st.qualities.isNotEmpty,
      'sources': [
        for (final (i, src) in st.sources.indexed)
          {
            'index': i,
            'label': src.label ?? 'Source ${i + 1}',
            // Optional extras: older phones ignore them.
            'selected': st.active != null && src.url == st.active!.url,
            if (src.kind != AudioKind.unknown) 'kind': src.kind.name,
          },
      ],
      'tracks': [
        for (final (i, t) in audio.indexed)
          {
            'group': i,
            'track': 0,
            'type': 1,
            'label': t.title ?? t.language ?? 'Track ${i + 1}',
            'selected': t.id == ps.track.audio.id,
          },
        for (final (i, q) in st.qualities.indexed)
          {
            'group': i,
            'track': 0,
            'type': 2,
            'label': q.quality,
            'selected': identical(q, st.activeQuality),
          },
        for (final (i, t) in subs.indexed)
          {
            'group': i,
            'track': 0,
            'type': 3,
            'label': t.title ?? t.language ?? 'Track ${i + 1}',
            'selected': t.id == ps.track.subtitle.id,
          },
      ],
    };
  }

  @override
  Future<void> command(Map<String, dynamic> cmd) async {
    if (cmd['action'] == 'closePlayer') {
      // The phone's Stop button, or a catalogue 'play' that needs the TV free.
      if (!s.mounted) return;
      final route = ModalRoute.of(s.context);
      if (route == null) return;
      if (route.isCurrent) {
        unawaited(Navigator.of(s.context).maybePop());
      } else {
        Navigator.of(s.context).removeRoute(route);
      }
      return;
    }
    if (!isReady) throw StateError('Player is not ready');
    final c = s.psC;
    final st = c.state;
    switch (cmd['action']) {
      case 'toggle':
        c.togglePlay();
      case 'playing':
        if ((cmd['value'] == true) != c.player.state.playing) c.togglePlay();
      case 'rewind':
        guardSeek();
        c.seekBy(const Duration(seconds: -10));
      case 'forward':
        guardSeek();
        c.seekBy(const Duration(seconds: 10));
      case 'seek':
        guardSeek();
        final dur = c.player.state.duration.inMilliseconds;
        c.seekTo(Duration(milliseconds: psInt(cmd['positionMs']).clamp(0, dur)));
      case 'seekBy':
        guardSeek();
        c.seekBy(
          Duration(milliseconds: psInt(cmd['deltaMs']).clamp(-60000, 60000)),
        );
      case 'volume':
        await c.player.setVolume(psInt(cmd['value']).clamp(0, 100).toDouble());
      case 'previous':
        if (st.loadingSources) {
          throw StateError('An episode is already loading');
        }
        if (st.currentIndex <= 0) {
          throw StateError('No episode in that direction');
        }
        unawaited(c.playPrevious());
      case 'next':
        if (st.loadingSources) {
          throw StateError('An episode is already loading');
        }
        if (!c.hasPlayableNext) {
          throw StateError('No episode in that direction');
        }
        unawaited(c.playNext());
      case 'episode':
        final index = psInt(cmd['index']);
        if (index < 0 || index >= c.episodes.length) {
          throw StateError('No episode in that direction');
        }
        if (st.loadingSources) {
          throw StateError('An episode is already loading');
        }
        unawaited(c.openEpisode(index));
      case 'skipIntro':
        if (!s.skipIntroEnabled) {
          throw StateError('Skip Intro is disabled in settings.');
        }
        final iv = skipAt(c.player.state.position);
        // Nothing under the playhead is a quiet no-op, like the native player.
        if (iv != null) c.seekTo(iv.end);
      case 'megaSkip':
        if (!s.psMegaSkipEnabled) {
          throw StateError('Mega Skip is disabled in settings.');
        }
        s.megaSkip();
      case 'source':
        guardOptions(cmd, 'source');
        final index = psInt(cmd['index']);
        if (index < 0 || index >= st.sources.length) {
          throw StateError('Source unavailable');
        }
        unawaited(c.selectSource(st.sources[index]));
      case 'track':
        guardOptions(cmd, 'track');
        final group = psInt(cmd['group']);
        switch (psInt(cmd['type'])) {
          case 1:
            final audio = psAudio;
            if (group == -1) {
              await c.setAudioTrack(AudioTrack.auto());
            } else if (group >= 0 && group < audio.length) {
              await c.setAudioTrack(audio[group]);
            } else {
              throw StateError('Track list changed');
            }
          case 3:
            final subs = psSubs;
            if (group == -1) {
              await c.subtitlesOff();
            } else if (group >= 0 && group < subs.length) {
              await c.setSubtitle(subs[group]);
            } else {
              throw StateError('Track list changed');
            }
          case 2:
            if (group == -1) {
              unawaited(c.chooseQuality(null));
            } else if (group >= 0 && group < st.qualities.length) {
              unawaited(c.chooseQuality(st.qualities[group]));
            } else {
              throw StateError('Track list changed');
            }
          default:
            throw StateError('Track list changed');
        }
      default:
        throw StateError('Unknown playback command');
    }
  }

  @override
  Map<String, dynamic> liveValues() {
    if (!isReady) return {};
    final c = s.psC;
    final ends = s.sleepEndsAt;
    var sleepMinutes = 0;
    if (s.sleepEndOfEpisode) {
      sleepMinutes = -1;
    } else if (ends != null) {
      final left = (ends.difference(DateTime.now()).inSeconds + 59) ~/ 60;
      sleepMinutes = left < 1 ? 1 : left;
    }
    return {
      'speed': c.player.state.rate,
      'subtitleDelayMs': c.subtitleDelay.inMilliseconds,
      'audioDelayMs': c.audioDelay.inMilliseconds,
      'sleepMinutes': sleepMinutes,
    };
  }

  @override
  Future<void> applySetting(String key, Object value) async {
    if (!s.mounted) return;
    final p = sl<PlaybackPrefs>();
    switch (key) {
      case 'subtitleScale':
      case 'subtitlePosition':
      case 'subtitleFont':
      case 'subtitleColorHex':
      case 'subtitleTextOpacity':
      case 'subtitleOutlineColorHex':
      case 'subtitleOutlineType':
      case 'subtitleOutlineWidth':
      case 'subtitleBgOpacity':
        // Already saved by TvRemoteSettings; the next open picks it up.
        if (s.ready) await s.psC.applySubtitleStyle();
        return;
      case 'skipIntro':
      case 'megaSkip':
      case 'megaSkipSeconds':
        s.reloadSkipPrefs();
        return;
    }
    if (!s.ready) throw StateError('Player is not ready');
    final c = s.psC;
    switch (key) {
      case 'styledSubtitles':
        if (value != p.styledSubtitles) await c.toggleStyledSubtitles();
      case 'audioNormalize':
        if (value != p.audioNormalize) await c.toggleAudioNormalize();
      case 'subtitleDelayMs':
        await c.setSubtitleDelay(Duration(milliseconds: psInt(value)));
      case 'audioDelayMs':
        await c.setAudioDelay(Duration(milliseconds: psInt(value)));
      case 'speed':
        c.setRateRemembered((value as num).toDouble());
      case 'sleepMinutes':
        final minutes = psInt(value);
        if (minutes == 0) {
          s.setSleep(null);
        } else if (minutes == -1) {
          s.setSleep(null, endOfEpisode: true);
        } else {
          s.setSleep(Duration(minutes: minutes));
        }
      default:
        throw StateError('Unknown setting');
    }
  }
}
