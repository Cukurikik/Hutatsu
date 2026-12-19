/// Overlay danmaku impor lokal di permukaan player Flutter.
///
/// Menyambungkan sesi impor berkas user ([DanmakuImportSession]) ke
/// player: komentar yang diimpor user benar-benar melayang mengikuti
/// posisi pemutaran, tanpa provider jaringan apa pun. Registry
/// provider produksi tetap kosong jujur — impor lokal bukan provider
/// jaringan, tidak ada unggahan, tidak ada panggilan provider.
///
/// Gate fail-closed utuh dicek segar setiap build dari snapshot
/// pemanggil (identitas termuat + bukan Anak + incognito mati +
/// konten terbukti aman atau toggle 18+) digabung persetujuan sesi
/// (opt-in + pengakuan hak yang dicatat saat impor). Gate tertutup,
/// episode berganti, atau pemilik berganti berarti nol komentar
/// tampil dan impor dibuang (tidak dihidupkan lagi). Widget ini
/// hanya membaca sesi; renderer native box1 (AVPlayer/nativeExo)
/// tidak diduplikasi di sini — seam sesi yang sama bisa memberi
/// makan payload channel mereka saat merge.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'danmaku_cast_sync.dart';
import 'danmaku_import_picker.dart';
import 'danmaku_local_import.dart';

/// Cap item payload overlay (sama dengan cap impor + batas channel).
const int danmakuOverlayMaxItems = 5000;

/// Cap teks tampil per item (rune), sama dengan batas channel native.
const int danmakuOverlayMaxTextRunes = 100;

/// Cap komentar aktif bersamaan di layar.
const int danmakuOverlayMaxActive = 60;

/// Durasi melayang komentar scroll kanan ke kiri.
const Duration danmakuOverlayScrollDuration = Duration(seconds: 8);

/// Durasi komentar statis atas/bawah.
const Duration danmakuOverlayStaticDuration = Duration(seconds: 4);

/// Jalur (lane) per mode; scroll di separuh atas frame.
const int danmakuOverlayScrollLanes = 8;
const int danmakuOverlayStaticLanes = 4;

/// Normalisasi batas overlay: cap payload, sanitasi ulang teks
/// (kontrol/bidi/zero-width dibuang), cap teks tampil, buang offset
/// negatif/kosong, urut offset. Murni; teks tidak pernah di-log.
List<DanmakuLocalItem> normalizeDanmakuOverlayItems(
  List<DanmakuLocalItem> items,
) {
  final normalized = <DanmakuLocalItem>[];
  for (final item in items) {
    if (normalized.length >= danmakuOverlayMaxItems) break;
    if (item.offset.isNegative) continue;
    var text = sanitizeDanmakuLocalText(item.text);
    final runes = text.runes;
    if (runes.length > danmakuOverlayMaxTextRunes) {
      text = String.fromCharCodes(
        runes.take(danmakuOverlayMaxTextRunes),
      ).trim();
    }
    if (text.isEmpty) continue;
    normalized.add(
      DanmakuLocalItem(
        offset: item.offset,
        text: text,
        mode: item.mode,
        colorArgb: item.colorArgb,
      ),
    );
  }
  normalized.sort((a, b) => a.offset.compareTo(b.offset));
  return normalized;
}

/// Satu komentar yang sedang tampil pada posisi tertentu.
class DanmakuOverlayPlacement {
  const DanmakuOverlayPlacement({
    required this.item,
    required this.index,
    required this.lane,
    required this.progress,
  });

  final DanmakuLocalItem item;

  /// Indeks di daftar ternormalisasi; unik walau offset sama.
  final int index;

  /// Jalur stabil per item (indeks daftar ternormalisasi mod lane).
  final int lane;

  /// 0 saat muncul, mendekati 1 saat hilang.
  final double progress;
}

/// Komentar aktif pada [position]: scroll tampil selama
/// [danmakuOverlayScrollDuration], statis selama
/// [danmakuOverlayStaticDuration], total dibatasi
/// [danmakuOverlayMaxActive] (yang paling awal menang, deterministik).
/// Seek/pause mengikuti posisi apa adanya: tidak ada replay span
/// yang terlewat di luar jendela tampil item itu sendiri.
List<DanmakuOverlayPlacement> danmakuOverlayPlacements(
  List<DanmakuLocalItem> normalizedItems,
  Duration position,
) {
  final placements = <DanmakuOverlayPlacement>[];
  // Mulai dari item pertama yang jendela tampilnya belum lewat:
  // daftar terurut, jadi binary search, bukan scan semua item lama
  // pada setiap tick posisi.
  var lo = 0;
  var hi = normalizedItems.length;
  final earliest = position - danmakuOverlayScrollDuration;
  while (lo < hi) {
    final mid = (lo + hi) ~/ 2;
    if (normalizedItems[mid].offset <= earliest) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  for (var i = lo; i < normalizedItems.length; i++) {
    if (placements.length >= danmakuOverlayMaxActive) break;
    final item = normalizedItems[i];
    final elapsed = position - item.offset;
    if (elapsed.isNegative) {
      // Daftar terurut: item berikutnya belum mulai juga.
      break;
    }
    final window = item.mode == DanmakuLocalMode.scroll
        ? danmakuOverlayScrollDuration
        : danmakuOverlayStaticDuration;
    if (elapsed >= window) continue;
    final lanes = item.mode == DanmakuLocalMode.scroll
        ? danmakuOverlayScrollLanes
        : danmakuOverlayStaticLanes;
    placements.add(
      DanmakuOverlayPlacement(
        item: item,
        index: i,
        lane: i % lanes,
        progress: elapsed.inMicroseconds / window.inMicroseconds,
      ),
    );
  }
  return placements;
}

/// Overlay komentar impor lokal untuk satu permukaan player.
///
/// [gateProvider] memberi snapshot segar identitas/Anak/incognito/
/// 18+ (opt-in + pengakuan hak berasal dari persetujuan sesi);
/// [episodeKeyProvider]/[ownerKeyProvider] dibaca segar tiap build
/// supaya ganti episode/profil langsung membuang impor. Perubahan
/// gate/sesi membangun ulang lewat [gateListenable] + sesi sendiri.
class DanmakuImportOverlay extends StatefulWidget {
  const DanmakuImportOverlay({
    super.key,
    required this.episodeKeyProvider,
    required this.ownerKeyProvider,
    required this.gateProvider,
    required this.positionStream,
    required this.initialPosition,
    this.session,
    this.gateListenable,
    this.castSnapshotProvider,
    this.castListenable,
  });

  final String Function() episodeKeyProvider;
  final String Function() ownerKeyProvider;
  final DanmakuImportGateProvider gateProvider;
  final Stream<Duration> positionStream;
  final Duration initialPosition;
  final DanmakuImportSession? session;
  final Listenable? gateListenable;

  /// Snapshot Cast segar (null = tidak ada Cast di permukaan ini).
  /// Saat cast aktif, jam overlay mengikuti receiver lewat
  /// [DanmakuCastClock], bukan posisi lokal yang di-pause.
  final DanmakuCastSnapshot? Function()? castSnapshotProvider;
  final Listenable? castListenable;

  @override
  State<DanmakuImportOverlay> createState() => _DanmakuImportOverlayState();
}

class _DanmakuImportOverlayState extends State<DanmakuImportOverlay> {
  DanmakuImportSession get _session =>
      widget.session ?? DanmakuImportSession.shared;

  /// Jam sinkron Cast + jam monotonik interpolasi antar-event.
  final DanmakuCastClock _castClock = DanmakuCastClock();
  final Stopwatch _monotonic = Stopwatch()..start();
  Timer? _castTicker;

  void _syncCastTicker() {
    final want = _castClock.phase == DanmakuCastPhase.casting;
    if (want && _castTicker == null) {
      // Interpolasi halus di antara event Cast ~1 dtk; hanya hidup
      // selama receiver benar-benar memutar.
      _castTicker = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (mounted) setState(() {});
      });
    } else if (!want && _castTicker != null) {
      _castTicker!.cancel();
      _castTicker = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _session.addListener(_onChanged);
    widget.gateListenable?.addListener(_onChanged);
    widget.castListenable?.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(DanmakuImportOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      (oldWidget.session ?? DanmakuImportSession.shared)
          .removeListener(_onChanged);
      _session.addListener(_onChanged);
    }
    if (oldWidget.gateListenable != widget.gateListenable) {
      oldWidget.gateListenable?.removeListener(_onChanged);
      widget.gateListenable?.addListener(_onChanged);
    }
    if (oldWidget.castListenable != widget.castListenable) {
      oldWidget.castListenable?.removeListener(_onChanged);
      widget.castListenable?.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    // Lepas listener saja: impor dibuang oleh dispose player /
    // ganti episode / gate menutup, bukan oleh unmount overlay
    // sesaat (PiP, loading, error) di permukaan yang sama.
    _session.removeListener(_onChanged);
    widget.gateListenable?.removeListener(_onChanged);
    widget.castListenable?.removeListener(_onChanged);
    _castTicker?.cancel();
    _castClock.purge();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Gate + identitas episode/pemilik dibaca segar; tertutup atau
    // berganti berarti nol item dan impor dibuang di dalam sesi.
    final items = _session.itemsForOverlay(
      ownerKey: widget.ownerKeyProvider(),
      episodeKey: widget.episodeKeyProvider(),
      gate: widget.gateProvider(),
    );
    if (items.isEmpty) {
      // Gate tertutup / episode / pemilik berganti: jam Cast ikut
      // dibuang fail-closed, tidak menghidupkan posisi lama.
      _castClock.purge();
      _syncCastTicker();
      return const SizedBox.shrink();
    }
    final normalized = normalizeDanmakuOverlayItems(items);
    if (normalized.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: StreamBuilder<Duration>(
          stream: widget.positionStream,
          initialData: widget.initialPosition,
          builder: (context, snapshot) {
            final localPosition =
                snapshot.data ?? widget.initialPosition;
            final castSnapshot = widget.castSnapshotProvider?.call();
            if (castSnapshot != null) {
              _castClock.ingest(
                castSnapshot,
                monotonicNow: _monotonic.elapsed,
                localPosition: localPosition,
              );
            }
            if (!_castClock.drivesOverlay) {
              _castClock.noteLocalPosition(localPosition);
            }
            _syncCastTicker();
            if (_castClock.blocked || _castClock.ended) {
              return const SizedBox.shrink();
            }
            final position = _castClock.drivesOverlay
                ? _castClock.positionAt(_monotonic.elapsed)
                : localPosition;
            final placements = danmakuOverlayPlacements(
              normalized,
              position,
            ).where((p) => _castClock.allowsOffset(p.item.offset)).toList();
            if (placements.isEmpty) return const SizedBox.shrink();
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final height = constraints.maxHeight;
                if (!width.isFinite || !height.isFinite) {
                  return const SizedBox.shrink();
                }
                final maxTextWidth = width * 0.8 > 480 ? 480.0 : width * 0.8;
                return Stack(
                  key: const Key('danmaku-import-overlay'),
                  fit: StackFit.expand,
                  clipBehavior: Clip.hardEdge,
                  children: <Widget>[
                    for (final placement in placements)
                      _placementWidget(
                        placement,
                        width: width,
                        height: height,
                        maxTextWidth: maxTextWidth,
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _placementWidget(
    DanmakuOverlayPlacement placement, {
    required double width,
    required double height,
    required double maxTextWidth,
  }) {
    final item = placement.item;
    final argb = item.colorArgb;
    // Warna berkas dipaksa opak; tanpa warna = putih overlay.
    final color = argb == null
        ? Colors.white
        : Color(argb | 0xFF000000);
    final text = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxTextWidth),
      child: Text(
        item.text,
        key: Key('danmaku-overlay-${placement.index}'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        style: TextStyle(
          color: color,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          height: 1.2,
          shadows: const <Shadow>[
            Shadow(color: Colors.black, blurRadius: 4),
            Shadow(color: Colors.black, offset: Offset(0, 1)),
          ],
        ),
      ),
    );
    const laneHeight = 26.0;
    return switch (item.mode) {
      DanmakuLocalMode.scroll => Positioned(
        top: 12 + placement.lane * laneHeight,
        left: width - placement.progress * (width + maxTextWidth),
        child: text,
      ),
      DanmakuLocalMode.top => Positioned(
        top: 12 + placement.lane * laneHeight,
        left: 0,
        right: 0,
        child: Center(child: text),
      ),
      // Di atas area subtitle bawah.
      DanmakuLocalMode.bottom => Positioned(
        bottom: 72 + placement.lane * laneHeight,
        left: 0,
        right: 0,
        child: Center(child: text),
      ),
    };
  }
}
