import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:photo_view_pro/photo_view_pro.dart';

import '../cache/app_image_cache.dart';

/// Full-screen zoom/pan gallery for title artwork (Detail poster/banner),
/// backed by `photo_view_pro` (pub.dev Top10 #9, exact pin 1.0.1, MIT).
///
/// The reader keeps its own page pipeline and the hero keeps its trailer
/// tap; this viewer only enlarges artwork the Detail page already shows.
/// Images load through [CachedNetworkImageProvider] so the gallery shares
/// the app image cache instead of fetching originals a second time.

/// Why the gallery must not show an image. Ordered most-closed first.
enum GalleryBlock { identityUnknown, kids, incognito, adultToggleOff }

/// Fail-closed gate for enlarging artwork.
///
/// A proven non-adult title ([isAdult] false with [adultKnown] true) may
/// be enlarged by anyone, Kids included — the poster is already on the
/// Detail page. Anything adult, and anything whose adult status is
/// *unknown* (catalogue never reported a flag and no genres prove it),
/// is treated as adult: it needs a loaded identity, a non-Kids profile,
/// incognito off, and an explicit 18+ toggle on. Unknown never opens.
class ImageGalleryGate {
  const ImageGalleryGate({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultToggleOn,
  });

  /// The active profile is loaded for the current account, so [isKids]
  /// is evidence rather than a default.
  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// An explicit 18+ toggle (adult catalogue or NSFW sources) is on.
  final bool adultToggleOn;

  GalleryBlock? blockFor({required bool isAdult, required bool adultKnown}) {
    if (!isAdult && adultKnown) return null;
    if (!identityLoaded) return GalleryBlock.identityUnknown;
    if (isKids) return GalleryBlock.kids;
    if (incognito) return GalleryBlock.incognito;
    if (!adultToggleOn) return GalleryBlock.adultToggleOff;
    return null;
  }
}

/// One gallery page: an artwork URL plus the headers its source needs.
class GalleryImage {
  const GalleryImage({required this.url, this.headers});

  final String url;
  final Map<String, String>? headers;
}

/// Header keys that route through a source's native image client
/// (Cloudflare session) instead of plain HTTP. They are markers, not
/// wire headers, and must never be sent to the network.
const Set<String> galleryMarkerHeaders = {
  'x-ani-src',
  'x-mihon-src',
  'x-kota-src',
};

/// [headers] minus native-client markers; null when nothing remains.
Map<String, String>? galleryWireHeaders(Map<String, String>? headers) {
  if (headers == null) return null;
  final wire = <String, String>{
    for (final e in headers.entries)
      if (!galleryMarkerHeaders.contains(e.key.toLowerCase())) e.key: e.value,
  };
  return wire.isEmpty ? null : wire;
}

/// Deduped, non-empty gallery pages from candidate artwork URLs,
/// capped so a pathological payload cannot build an endless gallery.
List<GalleryImage> dedupeGalleryImages(
  Iterable<String?> urls, {
  Map<String, String>? headers,
  int cap = 12,
}) {
  final seen = <String>{};
  final wire = galleryWireHeaders(headers);
  final out = <GalleryImage>[];
  for (final raw in urls) {
    final url = raw?.trim() ?? '';
    if (url.isEmpty || !seen.add(url)) continue;
    out.add(GalleryImage(url: url, headers: wire));
    if (out.length >= cap) break;
  }
  return out;
}

/// Opens the gallery when the gate allows it; returns whether it opened.
/// A blocked or empty gallery opens nothing and fetches nothing.
///
/// [gateListenable] + [gateBuilder] let the open gallery re-check the
/// gate live: flipping Kids/incognito/the 18+ toggle (or switching
/// profile) while it is open closes it instead of leaving an adult
/// image on screen.
bool openImageGallery(
  BuildContext context, {
  required List<GalleryImage> images,
  required String title,
  required bool isAdult,
  required bool adultKnown,
  required ImageGalleryGate gate,
  Listenable? gateListenable,
  ImageGalleryGate Function()? gateBuilder,
}) {
  if (images.isEmpty) return false;
  if (gate.blockFor(isAdult: isAdult, adultKnown: adultKnown) != null) {
    return false;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ImageGalleryScreen(
        images: images,
        title: title,
        isAdult: isAdult,
        adultKnown: adultKnown,
        gate: gate,
        gateListenable: gateListenable,
        gateBuilder: gateBuilder,
      ),
    ),
  );
  return true;
}

/// The gallery itself: pinch/double-tap zoom, pan, swipe between pages,
/// keyboard paging on TV/desktop. Renders no image at all while blocked.
class ImageGalleryScreen extends StatefulWidget {
  const ImageGalleryScreen({
    super.key,
    required this.images,
    required this.title,
    required this.isAdult,
    required this.adultKnown,
    required this.gate,
    this.gateListenable,
    this.gateBuilder,
  });

  final List<GalleryImage> images;
  final String title;
  final bool isAdult;
  final bool adultKnown;
  final ImageGalleryGate gate;
  final Listenable? gateListenable;
  final ImageGalleryGate Function()? gateBuilder;

  @override
  State<ImageGalleryScreen> createState() => _ImageGalleryScreenState();
}

class _ImageGalleryScreenState extends State<ImageGalleryScreen> {
  late ImageGalleryGate _gate = widget.gate;
  int _page = 0;
  bool _closing = false;

  GalleryBlock? get _block =>
      _gate.blockFor(isAdult: widget.isAdult, adultKnown: widget.adultKnown);

  @override
  void initState() {
    super.initState();
    widget.gateListenable?.addListener(_recheckGate);
  }

  @override
  void dispose() {
    widget.gateListenable?.removeListener(_recheckGate);
    super.dispose();
  }

  void _recheckGate() {
    final builder = widget.gateBuilder;
    if (builder == null || !mounted) return;
    setState(() => _gate = builder());
    if (_block != null && !_closing) {
      _closing = true;
      // The gate flipped closed under an open gallery: leave now. The
      // build below already renders no image while blocked, so nothing
      // adult stays visible during the pop transition.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _block != null;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (!blocked)
            PhotoViewGallery.builder(
              itemCount: widget.images.length,
              builder: (context, index) {
                final image = widget.images[index];
                return PhotoViewGalleryPageOptions(
                  imageProvider: CachedNetworkImageProvider(
                    image.url,
                    headers: image.headers,
                    cacheManager: AppImageCache.cacheManagerOrDefault,
                  ),
                  minScale: PhotoViewComputedScale.contained,
                  initialScale: PhotoViewComputedScale.contained,
                  maxScale: PhotoViewComputedScale.covered * 2,
                  semanticLabel: widget.title,
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 48,
                    ),
                  ),
                );
              },
              loadingBuilder: (context, event) => const Center(
                child: CircularProgressIndicator(color: Colors.white70),
              ),
              backgroundDecoration: const BoxDecoration(color: Colors.black),
              onPageChanged: (index) => setState(() => _page = index),
            )
          else
            const Center(
              child: Icon(
                Icons.visibility_off_outlined,
                color: Colors.white54,
                size: 48,
              ),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                autofocus: true,
                icon: const Icon(Icons.close, color: Colors.white),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          if (!blocked && widget.images.length > 1)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    '${_page + 1} / ${widget.images.length}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
