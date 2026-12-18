import '../network/public_https_url.dart';

/// Echo index parsing (ronde 59).
///
/// One index URL is a JSON array of extension entries. The
/// fields the Echo host itself reads are `id`, `name`,
/// `subtitle?`, `iconUrl?` and `updateUrl`; community indexes
/// also carry `type` and `url`, which the host ignores — the
/// authoritative type is the `uses-feature` declaration inside
/// the extension APK, verified again at install time. Hutatsu
/// still uses the index `type` to decide what to *offer*:
/// only `music` and `lyrics` register (lyrics since ronde
/// 77). `tracker` and `misc` (the downloader) are filtered
/// out and counted, and
/// known non-music music-typed entries (anime/IPTV/torrent/
/// meta-combine) are filtered by id and counted too — stated
/// in the UI, never silently dropped. An entry without a
/// `type` (the slim index shape) is offered as music and the
/// APK manifest remains the gate.
///
/// The format carries no version, hash, signature, NSFW flag
/// or login marker: trust is TOFU through the ronde-52 DEX
/// gate, adult gating comes from name signals only, and no
/// login is ever performed (extensions that need an account
/// to play simply fail honestly).
class EchoExtensionInfo {
  const EchoExtensionInfo({
    required this.id,
    required this.name,
    required this.updateUrl,
    this.subtitle = '',
    this.iconUrl,
    this.isNsfw = false,
    this.type = 'music',
  });

  final String id;
  final String name;
  final String subtitle;

  /// GitHub-releases update URL from the index. Only the
  /// `https://api.github.com/repos/<owner>/<repo>/...` shape
  /// can install; anything else is refused at install time.
  final String updateUrl;
  final String? iconUrl;

  /// Explicit adult signal in id/name/subtitle. Absence of a
  /// signal is not a cleanliness claim — the index has no
  /// NSFW marking at all.
  final bool isNsfw;

  /// Declared index type: `music` or `lyrics`. The APK
  /// manifest feature is verified against this at load.
  final String type;
  bool get isLyrics => type == 'lyrics';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'subtitle': subtitle,
    'updateUrl': updateUrl,
    'iconUrl': iconUrl,
    'isNsfw': isNsfw,
    'type': type,
  };

  factory EchoExtensionInfo.fromJson(Map<dynamic, dynamic> json) =>
      EchoExtensionInfo(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        subtitle: '${json['subtitle'] ?? ''}',
        updateUrl: '${json['updateUrl'] ?? ''}',
        iconUrl: json['iconUrl'] as String?,
        isNsfw: json['isNsfw'] == true,
        type: json['type'] == 'lyrics' ? 'lyrics' : 'music',
      );
}

class EchoFormatException implements Exception {
  const EchoFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

const int echoMaxIndexEntries = 500;

final RegExp _idPattern = RegExp(r'^[A-Za-z0-9._-]{1,128}$');

/// Music-typed index ids that are not music sources Hutatsu
/// offers in v1: anime/video catalogues, IPTV, a torrent
/// source (ronde 58 territory) and the meta-combine extension
/// (needs cross-extension providers Hutatsu does not supply).
/// Filtered and counted as `nonMusic`, like every other
/// unsupported type. A user who pastes their own index still
/// sees the count; nothing here is installable in v1.
const Set<String> echoNonMusicIds = {
  'anidb',
  'anikoto',
  'kisskh',
  'iptv-org',
  'iptv',
  'torrentio',
  'echo_combine',
  'combine',
};

/// Known non-music ids also match spelling variants
/// (`torrentio2`, `echo-combine`, `anidb-2`): separators and
/// trailing digits are stripped before the lookup, so a
/// renamed copy of a known non-music entry is still filtered
/// and counted instead of offered (R59 review LOW-1). The
/// manifest type remains the final gate either way.
bool _isKnownNonMusic(String id) {
  String core(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), '')
      .replaceAll(RegExp(r'[0-9]+$'), '');
  final known = {for (final k in echoNonMusicIds) core(k)};
  return known.contains(core(id));
}

/// Explicit adult signal in free text (extension id/name/
/// subtitle, catalog shelf title): absence of a signal is
/// not a cleanliness claim, presence is enough to gate.
bool echoAdultSignal(String text) {
  final t = text.toLowerCase();
  return t.contains('hentai') ||
      t.contains('nsfw') ||
      t.contains('adult') ||
      t.contains('asmr') ||
      t.contains('erotic') ||
      t.contains('porn') ||
      t.contains('18+') ||
      t.contains('explicit');
}

bool _nsfwSignal(String text) => echoAdultSignal(text);

String _cap(Object? raw, int max) {
  final s = raw is String ? raw.trim() : '';
  return s.length > max ? s.substring(0, max) : s;
}

/// Parses a decoded Echo index. Throws [EchoFormatException]
/// when the shape is not a JSON array at all; malformed
/// entries inside a valid array are skipped and counted, so
/// one broken entry never sinks the index.
({List<EchoExtensionInfo> extensions, Map<String, int> filteredCounts})
parseEchoIndex(Object? decoded) {
  if (decoded is! List) {
    throw const EchoFormatException(
      'That URL did not return an Echo extension index.',
    );
  }
  final extensions = <EchoExtensionInfo>[];
  final filtered = <String, int>{};
  void count(String reason) =>
      filtered[reason] = (filtered[reason] ?? 0) + 1;
  final seen = <String>{};
  for (final entry in decoded.take(echoMaxIndexEntries)) {
    if (entry is! Map) {
      count('invalid');
      continue;
    }
    final id = _cap(entry['id'], 128);
    final name = _cap(entry['name'], 200);
    final updateUrl = _cap(entry['updateUrl'], 2048);
    if (!_idPattern.hasMatch(id) || name.isEmpty || updateUrl.isEmpty) {
      count('invalid');
      continue;
    }
    final type = _cap(entry['type'], 32).toLowerCase();
    if (type.isNotEmpty && type != 'music' && type != 'lyrics') {
      count(type);
      continue;
    }
    if (_isKnownNonMusic(id)) {
      count('nonMusic');
      continue;
    }
    final updateUri = Uri.tryParse(updateUrl);
    if (updateUri == null || !isPublicHttpsUrl(updateUri)) {
      count('invalid');
      continue;
    }
    // Case-variant ids are the same extension offered twice
    // (R59 review LOW-1): first spelling wins.
    if (!seen.add(id.toLowerCase())) {
      count('duplicate');
      continue;
    }
    final subtitle = _cap(entry['subtitle'], 300);
    final iconRaw = _cap(entry['iconUrl'], 2048);
    final iconUri = Uri.tryParse(iconRaw);
    extensions.add(
      EchoExtensionInfo(
        id: id,
        name: name,
        subtitle: subtitle,
        updateUrl: updateUrl,
        iconUrl: iconUri != null && isPublicHttpsUrl(iconUri)
            ? iconRaw
            : null,
        isNsfw: _nsfwSignal('$id $name $subtitle'),
        type: type == 'lyrics' ? 'lyrics' : 'music',
      ),
    );
  }
  if (decoded.length > echoMaxIndexEntries) {
    filtered['overflow'] =
        (filtered['overflow'] ?? 0) +
        (decoded.length - echoMaxIndexEntries);
  }
  return (extensions: extensions, filteredCounts: filtered);
}
