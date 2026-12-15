import 'package:hutatsu/core/types/id_url_types.dart';

import '../models/video_source.dart';
import '../network/public_https_url.dart';
import '../torrent/torrent_util.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Maps Hayase `TorrentResult[]` onto the torrent path Hutatsu
/// already has: [SourceContainer.torrent] sources the player
/// streams through libtorrent and the download manager saves
/// offline. Nothing here contacts a peer — a result is just a
/// magnet/.torrent reference until the user picks it and the
/// P2P privacy gate has been accepted for the profile.
///
/// Per-entry tolerance: a malformed result (missing/foreign
/// link, hash that disagrees with its magnet, negative or
/// non-numeric counts) drops alone; valid siblings survive.
/// Magnets are rebuilt from validated parts (info hash +
/// scheme-checked trackers + optional file index), so no
/// extension-supplied parameter rides along unchecked. The
/// magnet/info hash is never logged anywhere in this path.
const int hayaseMaxResults = 50;
const int _maxRawResults = 200;

String? _text(Object? raw, int max) {
  if (raw is! String) return null;
  final cleaned = raw
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
      .trim();
  if (cleaned.isEmpty) return null;
  return cleaned.length > max ? cleaned.substring(0, max) : cleaned;
}

int _count(Object? raw) {
  if (raw is! num || !raw.isFinite || raw < 0) return -1;
  return raw.toInt();
}

/// Normalises an info hash to lower-case hex so the base16 and
/// base32 spellings of the same torrent dedupe to one result.
/// Null when the hash is neither form.
String? hayaseNormaliseInfoHash(String hash) {
  final h = hash.trim();
  if (RegExp(r'^[a-fA-F0-9]{40}$').hasMatch(h)) return h.toLowerCase();
  if (!RegExp(r'^[A-Za-z2-7]{32}$').hasMatch(h)) return null;
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final bytes = <int>[];
  var buffer = 0;
  var bits = 0;
  for (final unit in h.toUpperCase().codeUnits) {
    final value = alphabet.indexOf(String.fromCharCode(unit));
    if (value < 0) return null;
    buffer = (buffer << 5) | value;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      bytes.add((buffer >> bits) & 0xff);
    }
  }
  if (bytes.length != 20) return null;
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

class _Release {
  _Release(this.source, this.dedupeKey, this.accuracyRank, this.seeders);
  final VideoSource source;
  final String dedupeKey;
  final int accuracyRank;
  final int seeders;
}

String _sizeLabel(int bytes) {
  if (bytes <= 0) return '';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$text ${units[unit]}';
}

String? _qualityOf(String title) {
  final match = RegExp(
    r'\b(2160|1440|1080|720|540|480|360)p\b',
    caseSensitive: false,
  ).firstMatch(title);
  return match == null ? null : '${match.group(1)}p';
}

/// [episode] is the episode being resolved; it rides on the
/// source as `torrentEpisode` so a batch torrent selects that
/// episode's file natively instead of the largest video.
/// [media] is the extension's declared sub/dub/both.
List<VideoSource> hayaseVideoSources(
  Object? raw, {
  required int episode,
  required String extensionName,
  String media = 'both',
}) {
  if (raw is! List) return const [];
  var releases = <_Release>[];
  for (final entry in raw.take(_maxRawResults)) {
    if (entry is! Map) continue;
    final title = _text(entry['title'], 300);
    final link = _text(entry['link'], 4096);
    if (title == null || link == null) continue;
    final seeders = _count(entry['seeders']);
    final size = _count(entry['size']);
    if (seeders < 0 || size < 0) continue;
    final declaredHash = _text(entry['hash'], 64);
    final declaredHex = declaredHash == null
        ? null
        : hayaseNormaliseInfoHash(declaredHash);
    if (declaredHash != null && declaredHex == null) continue;

    String? url;
    String? dedupeKey;
    int? fileIndex;
    final lower = link.toLowerCase();
    if (lower.startsWith('magnet:')) {
      final uri = Uri.tryParse(link);
      if (uri == null) continue;
      final xt = uri.queryParametersAll['xt'] ?? const [];
      String? hashHex;
      for (final value in xt) {
        if (value.toLowerCase().startsWith('urn:btih:')) {
          hashHex = hayaseNormaliseInfoHash(value.substring(9));
          break;
        }
      }
      if (hashHex == null) continue;
      // A result whose declared hash disagrees with its magnet
      // is not trusted either way.
      if (declaredHex != null && declaredHex != hashHex) continue;
      final so = int.tryParse(uri.queryParameters['so'] ?? '');
      if (so != null && so >= 0 && so < 100000) fileIndex = so;
      final trackers = [
        for (final tr in (uri.queryParametersAll['tr'] ?? const []).take(20))
          if (tr.length <= 512) tr,
      ];
      url = buildTorrentMagnet(
        infoHash: hashHex,
        trackers: trackers,
        fileIndex: fileIndex,
      );
      dedupeKey = 'hash:$hashHex';
    } else if (isValidTorrentHash(link)) {
      final hashHex = hayaseNormaliseInfoHash(link);
      if (hashHex == null) continue;
      if (declaredHex != null && declaredHex != hashHex) continue;
      url = buildTorrentMagnet(infoHash: hashHex);
      dedupeKey = 'hash:$hashHex';
    } else {
      final uri = Uri.tryParse(link);
      if (uri == null ||
          !isPublicHttpsUrl(uri) ||
          !uri.path.toLowerCase().endsWith('.torrent')) {
        continue;
      }
      url = link;
      dedupeKey = declaredHex != null ? 'hash:$declaredHex' : 'url:$link';
    }
    if (url == null) continue;

    final accuracy = _text(entry['accuracy'], 16) ?? 'low';
    final rank = switch (accuracy) { 'high' => 0, 'medium' => 1, _ => 2 };
    final type = _text(entry['type'], 16);
    final labelParts = <String>[
      title,
      if (type == 'batch') 'batch',
      if (seeders > 0) '$seeders seeders',
      if (size > 0) _sizeLabel(size),
    ];
    releases.add(
      _Release(
        VideoSource(
          url: WebUrl(url),
          quality: _qualityOf(title),
          label: labelParts.join(' · '),
          container: SourceContainer.torrent,
          kind: switch (media) {
            'sub' => AudioKind.sub,
            'dub' => AudioKind.dub,
            _ => AudioKind.unknown,
          },
          torrentFileIndex: fileIndex,
          torrentEpisode: episode > 0 ? episode : null,
        ),
        dedupeKey,
        rank,
        seeders,
      ),
    );
  }
  // Deterministic order: accuracy, then seeders, then label.
  // Dedupe after sorting so the best-ranked spelling survives.
  releases = stableSorted(releases, (a, b) {
    final byAccuracy = a.accuracyRank.compareTo(b.accuracyRank);
    if (byAccuracy != 0) return byAccuracy;
    final bySeeders = b.seeders.compareTo(a.seeders);
    if (bySeeders != 0) return bySeeders;
    final byLabel =
        (a.source.label ?? '').compareTo(b.source.label ?? '');
    if (byLabel != 0) return byLabel;
    // Total order: the dedupe below keeps the first spelling, so a
    // full tie must not be decided by payload order.
    final byKey = a.dedupeKey.compareTo(b.dedupeKey);
    return byKey != 0 ? byKey : a.source.url.compareTo(b.source.url);
  });
  final seen = <String>{};
  final out = <VideoSource>[];
  for (final release in releases) {
    if (!seen.add(release.dedupeKey)) continue;
    out.add(release.source);
    if (out.length >= hayaseMaxResults) break;
  }
  return out;
}
