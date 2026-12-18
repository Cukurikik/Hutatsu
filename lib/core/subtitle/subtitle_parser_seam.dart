
import 'package:subtitle/subtitle.dart' as pkg;

/// Seam parser subtitle pub.dev `subtitle` 0.1.4 (MIT).
/// Hanya SRT/VTT/TTML/DFXP; ASS/SSA tetap jalur libass lama, tidak diganti.
/// Fail-closed: input kosong/terlalu besar/format tak dikenal -> kosong.
class HutatsuSubtitleCue {
  const HutatsuSubtitleCue({required this.start, required this.end, required this.text});
  final Duration start;
  final Duration end;
  final String text;
}

class HutatsuSubtitleParser {
  const HutatsuSubtitleParser();
  static const int maxInputChars = 2 * 1024 * 1024;
  static const int maxCues = 10000;

  List<HutatsuSubtitleCue> parse(String data, String format) {
    if (data.trim().isEmpty || data.length > maxInputChars) return const [];
    final type = switch (format.toLowerCase().replaceFirst('.', '')) {
      'srt' => pkg.SubtitleType.srt,
      'vtt' => pkg.SubtitleType.vtt,
      'ttml' => pkg.SubtitleType.ttml,
      'dfxp' => pkg.SubtitleType.dfxp,
      _ => null,
    };
    if (type == null) return const [];
    try {
      final cues = pkg.SubtitleParser(pkg.SubtitleObject(data: data, type: type)).parsing();
      final out = <HutatsuSubtitleCue>[
        for (final c in cues)
          if (c.end > c.start && c.data.trim().isNotEmpty)
            HutatsuSubtitleCue(start: c.start, end: c.end, text: c.data.trim()),
      ]..sort((a, b) => a.start.compareTo(b.start));
      return out.length > maxCues ? out.sublist(0, maxCues) : out;
    } catch (_) {
      return const [];
    }
  }
}
