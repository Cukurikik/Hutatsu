import 'package:hive/hive.dart';

import '../app_config.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class ProfilePickerArtwork {
  ProfilePickerArtwork({
    required Box box,
    required Future<Object?> Function() fetchManifest,
    String manifestUrl = kProfilePickerArtworkManifestUrl,
  }) : _box = box,
       _fetchManifest = fetchManifest,
       _manifestUrl = manifestUrl;

  static const lastUrlKey = 'profile_picker_artwork_last_url';
  static const _maxImages = 3;
  static final _fileName = RegExp(
    r'^[a-zA-Z0-9_-]{1,64}\.(?:webp|png|jpe?g)$',
    caseSensitive: false,
  );

  final Box _box;
  final Future<Object?> Function() _fetchManifest;
  final String _manifestUrl;
  List<String>? _manifestImages;
  int _nextIndex = 0;

  WebUrl? get cachedUrl {
    final raw = _box.get(lastUrlKey);
    if (raw is! String) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != Uri.parse(_manifestUrl).host ||
        uri.query.isNotEmpty ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.first != 'profile-picker' ||
        !_fileName.hasMatch(uri.pathSegments.last)) {
      return null;
    }
    return WebUrl(uri.toString());
  }

  bool get canRotate => (_manifestImages?.length ?? 0) > 1;

  Future<String?> next() async {
    // Empty manifest URL means no artwork bucket is published:
    // honestly no rotation, and no doomed fetch on every picker open.
    if (_manifestUrl.isEmpty) return cachedUrl;
    final images = _manifestImages ??= _images(await _readManifest());
    if (images.isEmpty) return cachedUrl;

    final next = images[_nextIndex];
    if (_nextIndex == 0) await _box.put(lastUrlKey, next);
    _nextIndex = (_nextIndex + 1) % images.length;
    return next;
  }

  Future<Object?> _readManifest() async {
    try {
      return await _fetchManifest();
    } catch (_) {
      return null;
    }
  }

  List<String> _images(Object? manifest) {
    if (manifest is! Map || manifest['images'] is! List) return const [];

    // No Hutatsu artwork bucket published yet: honestly no rotation.
    if (_manifestUrl.isEmpty) return const [];
    final base = Uri.parse(_manifestUrl);
    final images = <String>[];
    for (final item in manifest['images'] as List) {
      if (item is! String || !_fileName.hasMatch(item)) continue;
      images.add(base.resolve(item).toString());
      if (images.length == _maxImages) break;
    }
    return images;
  }
}
