import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../cache/app_image_cache.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const MethodChannel _channel = MethodChannel('zangetsu/kotatsu');

/// Native-backed image provider for Kotatsu covers/pages: bytes
/// come through the plugin host OkHttp client (shared WebView
/// cookies + parser headers), keyed by the string source key
/// `<repoTag>/<runtimeKey>` from the `x-kota-src` marker.
class KotatsuImage extends ImageProvider<KotatsuImage> {
  const KotatsuImage(this.sourceKey, this.url);

  /// Raw bytes through the same native path (page file cache).
  static Future<Uint8List?> fetchBytes(String sourceKey, WebUrl url) async {
    try {
      return await _channel.invokeMethod<Uint8List>('getImage', {
        'sourceKey': sourceKey,
        'url': url,
      });
    } catch (_) {
      return null;
    }
  }

  final String sourceKey;
  final WebUrl url;

  @override
  Future<KotatsuImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<KotatsuImage>(this);

  @override
  ImageStreamCompleter loadImage(
    KotatsuImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(_loadAsync(key, decode));
  }

  Future<ImageInfo> _loadAsync(
    KotatsuImage key,
    ImageDecoderCallback decode,
  ) async {
    // Marker carries `<repoTag>/<runtimeKey>`; the bridge wants
    // `<repoTag>@<pkg>/<runtimeKey>`, resolved by the manager
    // registration the marker was minted from. The provider
    // stores the full channel key instead (see mapping).
    final Uint8List? bytes = await _channel.invokeMethod<Uint8List>(
      'getImage',
      {'sourceKey': key.sourceKey, 'url': key.url},
    );
    if (bytes == null || bytes.isEmpty) {
      throw Exception('KotatsuImage: native getImage returned empty bytes');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await decode(buffer);
    final frame = await codec.getNextFrame();
    return ImageInfo(image: frame.image);
  }

  @override
  bool operator ==(Object other) =>
      other is KotatsuImage &&
      sourceKey == other.sourceKey &&
      url == other.url;

  @override
  int get hashCode => Object.hash(sourceKey, url);
}

/// Native provider when the `x-kota-src` marker is present,
/// otherwise the normal cached network provider. The marker
/// value is the full channel key `<artifactKey>/<runtimeKey>`.
ImageProvider kotatsuCoverProvider(
  WebUrl url,
  Map<String, String>? headers,
) {
  final marker = headers?['x-kota-src'];
  if (marker != null && marker.contains('/')) {
    return KotatsuImage(marker, url);
  }
  return AppImageCache.imageProvider(url, headers: headers);
}
