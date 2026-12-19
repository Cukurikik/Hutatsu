/// Whether an audio track is an audio-description (AD) track: narration
/// describing the picture for blind and low-vision viewers, mixed over the
/// programme audio. It is a different track from the main one even when both
/// share a language and a name, so selection must never treat them as
/// interchangeable (D4).
///
/// Two signals, in order of authority:
/// 1. HLS `CHARACTERISTICS="public.accessibility.describes-video"` — the
///    playlist's own declaration (RFC 8216), present even when NAME is just
///    the language.
/// 2. The track title, for embedded tracks (mkv/mp4) that carry no
///    characteristics: the wording releases actually use. Matching is
///    token-anchored so "Adam", "additional" or a title that merely contains
///    the letters a-d never counts, and a commentary track is not AD.
bool isDescribedAudio({String? title, String? characteristics}) {
  final chars = (characteristics ?? '').toLowerCase();
  if (chars.contains('public.accessibility.describes-video')) return true;
  final t = (title ?? '').trim().toLowerCase();
  if (t.isEmpty) return false;
  if (t.contains('audio description') ||
      t.contains('descriptive audio') ||
      t.contains('described video') ||
      t.contains('video description')) {
    return true;
  }
  // Standalone markers releases put in brackets or after a separator:
  // "English [AD]", "English (DVS)", "English - AD 5.1".
  return RegExp(r'(^|[\s\(\[\-_/])(ad|dvs)([\s\)\]\-_/]|$)').hasMatch(t);
}
