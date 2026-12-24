import '../models/episode.dart';
import '../models/episode_title.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Presence "details" line: episode number plus a real title when we have one.
/// Discord caps [details] at 128 characters.
String? discordEpisodeLabel(Episode ep, {int? fallbackNumber}) {
  final out = episodePresenceDetails(ep, fallbackNumber: fallbackNumber);
  if (out == null) return null;
  return _cap128(out);
}

/// Discord caps every presence text field (name, details, state and the
/// asset texts) at 128 characters; an overlong title must not reach the
/// gateway uncapped just because it skipped [discordEpisodeLabel].
/// Truncation never splits a surrogate pair.
String _cap128(String out) => _cap(out, 128);

/// Discord caps a presence button label at 32 characters; the label comes
/// from a user setting, so an overlong one must not reach the gateway.
String _cap32(String out) => _cap(out, 32);

String _cap(String out, int max) {
  if (out.length <= max) return out;
  var cut = max - 1;
  final last = out.codeUnitAt(cut - 1);
  if (last >= 0xD800 && last <= 0xDBFF) cut--;
  return '${out.substring(0, cut)}…';
}

/// Unix-ms timestamps Discord uses to draw a Rich Presence progress bar.///
/// Both [startMs] and [endMs] must be set for a bar; start-only is elapsed
/// time; omitting both (paused / unknown) shows no timer so the bar cannot
/// keep marching on wall-clock time after a pause.
({int? startMs, int? endMs}) discordPlaybackTimestamps({
  required Duration position,
  required Duration duration,
  required bool playing,
  DateTime? now,
}) {
  if (!playing) return (startMs: null, endMs: null);
  final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
  var posMs = position.inMilliseconds < 0 ? 0 : position.inMilliseconds;
  // Position past the end (end of playback, a seek, buffering) would
  // put the bar's end in the past; clamp it to the duration so the
  // bar finishes now instead of before it started being drawn.
  if (duration > Duration.zero && posMs > duration.inMilliseconds) {
    posMs = duration.inMilliseconds;
  }
  final startMs = nowMs - posMs;
  // An absurd position from broken metadata makes startMs negative
  // and Discord refuses the whole presence update over it; omit the
  // timer instead so the presence itself still sends.
  if (startMs <= 0) return (startMs: null, endMs: null);
  if (duration <= Duration.zero) return (startMs: startMs, endMs: null);
  final endMs = startMs + duration.inMilliseconds;
  if (endMs <= startMs) return (startMs: null, endMs: null);
  return (startMs: startMs, endMs: endMs);
}

/// Resolve one presence line from the user's chosen source: the app name, the
/// title being watched, or the episode label. [appText] is what the App source
/// renders for this line ('Hutatsu' for name, 'on Hutatsu' for state). The
/// episode source falls back to the title when there is no episode label, so
/// a name line is never empty.
String discordSourceLine(
  String src, {
  required String title,
  String? episode,
  required String appText,
}) {
  // A blank title or episode line must not render as an empty
  // presence line (the settings preview showed a bare Watching,
  // and the shared definition promises a name line is never
  // empty): fall back title -> app text, episode -> title ->
  // app text, the same present() rule DiscordActivity.toJson
  // applies at the gateway.
  bool present(String? v) => v != null && v.trim().isNotEmpty;
  if (src == 'title') return present(title) ? title : appText;
  if (src == 'episode') {
    if (present(episode)) return episode!;
    return present(title) ? title : appText;
  }
  return appText;
}

/// Gateway `op: 3` presence payload. A null [activity] is an explicit clear
/// (`activities: []`) — dropping the socket without this leaves the last
/// Rich Presence stuck on the profile.
Map<String, dynamic> discordPresenceUpdate(
  DiscordActivity? activity,
  AppId appId, {
  String status = 'online',
}) {
  // Discord only accepts these presence statuses; an unknown one
  // (a stale pref, a typo, a case slip) makes it refuse or ignore
  // the whole update, so fall back to online the same way the
  // presenceStatus getter does and the presence itself still sends.
  const known = {'online', 'idle', 'dnd', 'invisible'};
  return {
    'since': null,
    'activities': activity == null
        ? <dynamic>[]
        : [activity.toJson(appId)],
    'status': known.contains(status) ? status : 'online',
    'afk': false,
  };
}

/// A Discord activity (Rich Presence). [type]: 0 Playing · 2 Listening ·
/// 3 Watching. For Watching, [name] is what renders after "Watching ".
class DiscordActivity {
  const DiscordActivity({
    required this.name,
    this.type = 0,
    this.details,
    this.state,
    this.largeImage,
    this.largeText,
    this.smallImage,
    this.smallText,
    this.startMs,
    this.endMs,
    this.buttons = const [],
  }) : assert(type == 0 || type == 2 || type == 3,
            'type is 0 Playing, 2 Listening, or 3 Watching'),
        assert(startMs == null || endMs == null || endMs >= startMs,
            'presence end cannot precede its start');

  final String name;
  final int type;
  final String? details;
  final String? state;

  /// Asset key uploaded to the app, OR an `mp:external/...` key from the
  /// external-assets API (real poster URL).
  final ImageUrl? largeImage;
  final String? largeText;
  final ImageUrl? smallImage;
  final String? smallText;
  final int? startMs;
  final int? endMs;
  final List<({String label, WebUrl url})> buttons;

  Map<String, dynamic> toJson(AppId appId) {
    // Discord refuses the whole presence update over a blank text
    // field or an asset key past 256 characters; an empty poster
    // url on the native SDK path and a blank metadata title both
    // reach here, and an mp:external key embeds the poster url so
    // a long signed url pushes it past the cap. Blank fields are
    // omitted, an overlong key is dropped (truncating it would
    // point at a broken asset), and the presence itself sends.
    bool present(String? v) => v != null && v.trim().isNotEmpty;
    bool sendableAsset(String? v) => present(v) && v!.length <= 256;
    final assets = <String, dynamic>{
      if (sendableAsset(largeImage)) 'large_image': largeImage,
      if (present(largeText)) 'large_text': _cap128(largeText!),
      if (sendableAsset(smallImage)) 'small_image': smallImage,
      if (present(smallText)) 'small_text': _cap128(smallText!),
    };
    // A non-positive start makes Discord refuse the whole presence
    // update (the same rule discordPlaybackTimestamps applies), and
    // a non-positive or backwards end is no bar at all; an invalid
    // start omits the timer entirely, an invalid end is dropped
    // alone so a valid elapsed start still sends.
    final start = (startMs != null && startMs! > 0) ? startMs : null;
    final end = (start != null && endMs != null && endMs! >= start)
        ? endMs
        : null;
    final ts = <String, dynamic>{'start': ?start, 'end': ?end};
    // Discord caps a presence button url at 512 characters and refuses
    // the whole update past it; the share link behind the button embeds
    // the title url, title and cover, so it can legitimately exceed
    // that. A url cannot be truncated into a working link, so an
    // overlong button is dropped and the presence itself still sends.
    // The same refusal covers a blank url (the url floor is 1) and a
    // third button (Discord takes at most two), so blank-url buttons
    // are dropped before the two-button cap and never eat a slot.
    final sendableButtons = [
      for (final b in buttons)
        if (present(b.url) && b.url.length <= 512 && present(b.label)) b,
    ].take(2).toList();
    return {
      'name': present(name) ? _cap128(name) : 'Hutatsu',
      'type': type,
      'application_id': appId,
      if (present(details)) 'details': _cap128(details!),
      if (present(state)) 'state': _cap128(state!),
      if (assets.isNotEmpty) 'assets': assets,
      if (ts.isNotEmpty) 'timestamps': ts,
      if (sendableButtons.isNotEmpty) ...{
        'buttons': [for (final b in sendableButtons) _cap32(b.label)],
        'metadata': {
          'button_urls': [for (final b in sendableButtons) b.url],
        },
      },
    };
  }
}
