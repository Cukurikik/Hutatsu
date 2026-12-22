import 'dart:math' as math;

import 'manga_page_translation_models.dart';

/// AY20: OCR reading order. Native recognizers return regions in
/// their own order, which for vertical Japanese/Chinese manga is
/// not reading order at all. Sorting happens before translation so
/// overlay order, screen-reader order and any joined text follow
/// how the page is actually read.
enum OcrReadingDirection {
  /// Rows top-to-bottom, left-to-right inside a row.
  ltr,

  /// Rows top-to-bottom, right-to-left inside a row (Arabic/Hebrew).
  rtl,

  /// Columns right-to-left, top-to-bottom inside a column
  /// (vertical Japanese/Chinese manga text).
  verticalRtl,
}

/// Default direction for a source language. Unknown/auto stays LTR;
/// the reader's explicit direction can override at the call site.
OcrReadingDirection ocrDirectionForSourceLanguage(String language) {
  final primary = language.trim().toLowerCase().split('-').first;
  return switch (primary) {
    'ja' || 'zh' => OcrReadingDirection.verticalRtl,
    'ar' || 'he' || 'fa' || 'ur' => OcrReadingDirection.rtl,
    _ => OcrReadingDirection.ltr,
  };
}

/// [regions] in reading order for [direction]. Regions are clustered
/// into rows (or columns) by overlap so slightly staggered boxes on
/// the same line stay together; ties keep native order (stable).
List<MangaOcrRegion> sortOcrRegions(
  List<MangaOcrRegion> regions,
  OcrReadingDirection direction,
) {
  if (regions.length < 2) return List.of(regions);
  final indexed = [
    for (var i = 0; i < regions.length; i++) (index: i, region: regions[i]),
  ];
  final vertical = direction == OcrReadingDirection.verticalRtl;

  double bandStart(MangaOcrRegion r) =>
      vertical ? -r.normalizedBounds.right : r.normalizedBounds.top;
  double bandLo(MangaOcrRegion r) =>
      vertical ? r.normalizedBounds.left : r.normalizedBounds.top;
  double bandHi(MangaOcrRegion r) =>
      vertical ? r.normalizedBounds.right : r.normalizedBounds.bottom;

  indexed.sort((a, b) {
    final byBand = bandStart(a.region).compareTo(bandStart(b.region));
    return byBand != 0 ? byBand : a.index.compareTo(b.index);
  });

  // Cluster into bands whose spans overlap by at least half of the
  // smaller span; a region that overlaps no open band starts one.
  final bands = <List<({int index, MangaOcrRegion region})>>[];
  for (final item in indexed) {
    var placed = false;
    for (final band in bands) {
      final lo = band.map((e) => bandLo(e.region)).reduce(math.min);
      final hi = band.map((e) => bandHi(e.region)).reduce(math.max);
      final overlap =
          math.min(hi, bandHi(item.region)) - math.max(lo, bandLo(item.region));
      final smaller = math.min(
          hi - lo, bandHi(item.region) - bandLo(item.region));
      if (smaller > 0 && overlap >= smaller / 2) {
        band.add(item);
        placed = true;
        break;
      }
    }
    if (!placed) bands.add([item]);
  }

  int withinBand(
      ({int index, MangaOcrRegion region}) a,
      ({int index, MangaOcrRegion region}) b) {
    final byPos = switch (direction) {
      OcrReadingDirection.ltr =>
        a.region.normalizedBounds.left.compareTo(b.region.normalizedBounds.left),
      OcrReadingDirection.rtl => b.region.normalizedBounds.right
          .compareTo(a.region.normalizedBounds.right),
      OcrReadingDirection.verticalRtl =>
        a.region.normalizedBounds.top.compareTo(b.region.normalizedBounds.top),
    };
    return byPos != 0 ? byPos : a.index.compareTo(b.index);
  }

  return [
    for (final band in bands)
      for (final item in band..sort(withinBand)) item.region,
  ];
}
