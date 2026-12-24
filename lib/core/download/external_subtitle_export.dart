import 'package:hutatsu/core/types/id_url_types.dart';

final _pathSeparator = RegExp(r'[/\\]');
final _unsafeLanguageChars = RegExp(r'[^A-Za-z0-9_-]');
final _leadingBom = RegExp(r'^\uFEFF');
final _cueBlockBreak = RegExp(r'\n\s*\n+');
final _vttTimingLine = RegExp(
  r'^((?:\d+:)?\d{1,2}:\d{2})[.,](\d{1,3})\s*-->\s*'
  r'((?:\d+:)?\d{1,2}:\d{2})[.,](\d{1,3})(?:\s+.*)?$',
);

/// Where the public subtitle sidecar should be written for a finished video.
enum ExternalSubtitleDestination {
  privateStorage,
  sharedDownloads,
  besideVideo,
  safTree,
}

/// Routes the public subtitle copy to the same user-visible destination as the
/// video. Private videos are never exported, even if a public folder is picked.
ExternalSubtitleDestination externalSubtitleDestination({
  required String videoPath,
  required String privateStorageRoot,
  required ResourceUri? locationUri,
}) {
  if (!shouldExportSubtitleSidecars(
    videoPath: videoPath,
    privateStorageRoot: privateStorageRoot,
  )) {
    return ExternalSubtitleDestination.privateStorage;
  }

  final location = locationUri?.trim();
  if (videoPath.startsWith('content://')) {
    return externalSubtitleTreeUri(videoPath) != null ||
            (location != null && location.startsWith('content://'))
        ? ExternalSubtitleDestination.safTree
        : ExternalSubtitleDestination.sharedDownloads;
  }
  if (location != null &&
      location.isNotEmpty &&
      !location.startsWith('content://')) {
    final root = _normalizeLexical(location);
    if (root.isNotEmpty &&
        _normalizeLexical(videoPath).startsWith('$root/')) {
      return ExternalSubtitleDestination.besideVideo;
    }
  }
  return ExternalSubtitleDestination.sharedDownloads;
}

/// Recovers the granted SAF tree from a document URI returned for a video.
TreeUri? externalSubtitleTreeUri(String videoPath) {
  if (!videoPath.startsWith('content://')) return null;
  final documentIndex = videoPath.indexOf('/document/');
  final treeIndex = videoPath.indexOf('/tree/');
  if (documentIndex < 0 || treeIndex < 0 || treeIndex > documentIndex) {
    return null;
  }
  return TreeUri(videoPath.substring(0, documentIndex));
}

/// Private videos must never get a public subtitle sidecar.
bool shouldExportSubtitleSidecars({
  required String videoPath,
  required String privateStorageRoot,
}) {
  // Lexical normalization first: a traversal spelling of a private
  // path (`/public/../data/.../files/x`) is still private and must
  // never gain a public sidecar. An empty/root-only private root
  // fails closed instead of exporting everything.
  final root = _normalizeLexical(privateStorageRoot);
  if (root.isEmpty || root == '/') return false;
  final video = _normalizeLexical(videoPath);
  return video != root && !video.startsWith('$root/');
}

/// Resolves `.`/`..` segments lexically (no filesystem access, so a
/// not-yet-existing download path is still judged by where it points).
String _normalizeLexical(String path) {
  final unified = path.replaceAll('\\', '/');
  final absolute = unified.startsWith('/');
  final segments = <String>[];
  for (final segment in unified.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (segments.isNotEmpty && segments.last != '..') {
        segments.removeLast();
      } else if (!absolute) {
        segments.add(segment);
      }
      continue;
    }
    segments.add(segment);
  }
  final joined = segments.join('/');
  return absolute ? '/$joined' : joined;
}

/// A sidecar extension is a short alphanumeric tag, never a path:
/// anything else (traversal, separators, empty) falls back to SRT.
String _safeExtension(String extension) {
  var value = extension.trim().toLowerCase();
  if (value.startsWith('.')) value = value.substring(1);
  final cut = value.indexOf(RegExp(r'[^a-z0-9]'));
  if (cut >= 0) value = value.substring(0, cut);
  if (value.isEmpty || value.length > 10) return '.srt';
  return '.$value';
}

/// Names an exported sidecar so local players can associate it with [videoPath].
String externalSubtitleFileName({
  required String videoPath,
  required String language,
  required String extension,
}) {
  var videoPathPart = Uri.tryParse(videoPath)?.path ?? videoPath;
  try {
    videoPathPart = Uri.decodeComponent(videoPathPart);
  } on FormatException {
    // Keep the original path when a content URI contains a malformed escape.
  }
  final videoName = videoPathPart.split(_pathSeparator).last;
  final dot = videoName.lastIndexOf('.');
  var stem = (dot > 0 ? videoName.substring(0, dot) : videoName).trim();
  if (stem.isEmpty || RegExp(r'^\.+$').hasMatch(stem)) stem = 'subtitle';
  final safeLanguage =
      language.trim().replaceAll(_unsafeLanguageChars, '_');
  return '$stem.${safeLanguage.isEmpty ? 'sub' : safeLanguage}'
      '${_safeExtension(extension)}';
}

/// MX Player and many file-browser players reliably scan SRT sidecars.
/// Preserve the original subtitle in app-private storage; only the public
/// copy is converted when its source format is WebVTT.
String publicSubtitleExtension(String sourcePath) {
  // Only the basename may carry an extension: a dot in a directory
  // segment (`/a.b/c`) is not an extension and must not smuggle a
  // slash into the exported filename.
  final base = sourcePath.split(_pathSeparator).last;
  final dot = base.lastIndexOf('.');
  if (dot <= 0) return '.srt';
  final extension = _safeExtension(base.substring(dot));
  return extension == '.vtt' ? '.srt' : extension;
}

/// Converts simple WebVTT cues to SRT for players that do not scan VTT files.
/// Cue text (including inline tags) is preserved; WebVTT cue settings are
/// dropped because SRT has no equivalent.
String webVttToSrt(String webVtt) {
  final normalized = webVtt
      .replaceFirst(_leadingBom, '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final blocks = normalized.split(_cueBlockBreak);
  final cues = <String>[];
  final timing = _vttTimingLine;

  for (final rawBlock in blocks) {
    final lines = rawBlock.split('\n');
    while (lines.isNotEmpty &&
        (lines.first.trim().startsWith('WEBVTT') ||
            lines.first.trim().startsWith('X-TIMESTAMP-MAP'))) {
      lines.removeAt(0);
    }
    if (lines.isEmpty ||
        lines.first.trim().startsWith('NOTE') ||
        lines.first.trim() == 'STYLE' ||
        lines.first.trim() == 'REGION') {
      continue;
    }

    final timingIndex = lines.indexWhere(
      (line) => timing.hasMatch(line.trim()),
    );
    if (timingIndex < 0 || timingIndex + 1 >= lines.length) continue;
    final match = timing.firstMatch(lines[timingIndex].trim())!;
    final startMs = _cueMilliseconds(match.group(1)!, match.group(2)!);
    final endMs = _cueMilliseconds(match.group(3)!, match.group(4)!);
    // Untrusted cue clocks: invalid minute/second fields, absurd
    // hours and end<=start are dropped, never fabricated into SRT.
    if (startMs == null || endMs == null || endMs <= startMs) continue;
    final body = lines.skip(timingIndex + 1).join('\n').trimRight();
    if (body.trim().isEmpty) continue;
    cues.add(
      '${cues.length + 1}\n'
      '${_srtTimestamp(startMs)} --> ${_srtTimestamp(endMs)}\n'
      '$body',
    );
  }

  return cues.isEmpty ? '' : '${cues.join('\n\n')}\n';
}

int? _cueMilliseconds(String clock, String milliseconds) {
  final parts = clock.split(':').map(int.tryParse).toList();
  if (parts.any((part) => part == null)) return null;
  final values = parts.cast<int>();
  final seconds = values.last;
  if (seconds >= 60) return null;
  int totalSeconds;
  if (values.length == 3) {
    if (values[1] >= 60) return null;
    totalSeconds = values[0] * 3600 + values[1] * 60 + seconds;
  } else {
    totalSeconds = values[0] * 60 + seconds;
  }
  // Cap below 1000 hours so a hostile clock cannot overflow or
  // fabricate an unplayable SRT timestamp.
  if (totalSeconds < 0 || totalSeconds >= 1000 * 3600) return null;
  final ms = int.parse(milliseconds.padRight(3, '0').substring(0, 3));
  return totalSeconds * 1000 + ms;
}

String _srtTimestamp(int totalMs) {
  final hours = totalMs ~/ 3600000;
  final minutes = (totalMs ~/ 60000) % 60;
  final seconds = (totalMs ~/ 1000) % 60;
  final ms = totalMs % 1000;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(hours)}:${two(minutes)}:${two(seconds)},'
      '${ms.toString().padLeft(3, '0')}';
}
