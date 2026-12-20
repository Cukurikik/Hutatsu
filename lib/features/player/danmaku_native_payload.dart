/// Payload channel native untuk danmaku impor lokal (AVPlayer/nativeExo).
///
/// Menyambungkan sesi impor berkas user ([DanmakuImportSession.
/// itemsForOverlay]) ke permukaan player native TV lewat channel
/// `hutatsu/tv_player` yang sama dengan kedua player native:
/// Dart mendorong payload lewat `setDanmakuOverlay` dan native bisa
/// menarik payload awal lewat `danmakuOverlayItems`. Renderer native
/// (Swift/Kotlin) hanya menggambar; Dart tetap otoritas gate.
///
/// Yang dikunci modul ini:
/// - Gate fail-closed utuh dicek segar pada setiap refresh/pull:
///   identitas termuat, bukan profil Anak, incognito mati, opt-in +
///   pengakuan hak tercatat di sesi impor, dan toggle 18+ menyala
///   (berkas user tidak pernah terbukti aman, jadi
///   `contentProvenSafe` dipaksa false di sini apa pun kata pemanggil).
/// - Gate tertutup, ganti episode, atau ganti pemilik berarti payload
///   clear (nol komentar ke native) DAN impor dibuang oleh
///   [DanmakuImportSession.itemsForOverlay] — tidak dihidupkan lagi
///   saat gate membuka kembali.
/// - Payload dibatasi di batas channel persis overlay Flutter: maks
///   5.000 item, teks maks 100 rune sesudah sanitasi ulang
///   (kontrol/bidi/zero-width dibuang), offset negatif/kosong
///   dibuang, urut offset, warna dipaksa opak. Teks tidak pernah
///   di-log, tidak ada jaringan/unggahan, dan registry provider
///   produksi tetap kosong jujur — yang dikirim hanya berkas impor
///   user sendiri ke renderer di perangkat yang sama.
/// - Push diserialisasi: payload item basi (generasi lama) tidak
///   pernah menimpa payload yang lebih baru, tetapi payload clear
///   selalu diterapkan (arah fail-closed).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'danmaku_import_overlay.dart';
import 'danmaku_import_picker.dart';
import 'danmaku_local_import.dart';

/// Metode channel Dart → native untuk mendorong payload danmaku.
const String danmakuNativePushMethod = 'setDanmakuOverlay';

/// Metode channel native → Dart untuk menarik payload awal.
const String danmakuNativePullMethod = 'danmakuOverlayItems';

/// Pengirim payload ke native; di-inject di test supaya channel
/// platform tidak pernah disentuh.
typedef DanmakuNativePush =
    Future<void> Function(Map<String, dynamic> payload);

/// Encode item impor menjadi payload channel native untuk
/// [episodeIndex]. Normalisasi batas channel memakai fungsi yang
/// sama dengan overlay Flutter ([normalizeDanmakuOverlayItems]).
Map<String, dynamic> encodeDanmakuNativePayload({
  required int episodeIndex,
  required List<DanmakuLocalItem> items,
}) {
  final normalized = normalizeDanmakuOverlayItems(items);
  return <String, dynamic>{
    'episodeIndex': episodeIndex,
    'clear': normalized.isEmpty,
    'items': <Map<String, dynamic>>[
      for (final item in normalized)
        <String, dynamic>{
          'offsetMs': item.offset.inMilliseconds,
          'text': item.text,
          'mode': item.mode.name,
          if (item.colorArgb != null)
            'colorArgb': item.colorArgb! | 0xFF000000,
        },
    ],
  };
}

/// Payload clear: nol komentar, selalu boleh diterapkan native.
Map<String, dynamic> danmakuNativeClearPayload(int episodeIndex) =>
    <String, dynamic>{
      'episodeIndex': episodeIndex,
      'clear': true,
      'items': const <Map<String, dynamic>>[],
    };

/// Snapshot gate segar produksi: identitas/Anak dari
/// [ViewerProfileStore], incognito, toggle 18+ dari [PlaybackPrefs].
/// Opt-in + pengakuan hak tidak diisi di sini — keduanya hanya sah
/// dari persetujuan tercatat di sesi impor.
DanmakuImportGateContext danmakuNativeGateSnapshot() {
  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  return DanmakuImportGateContext(
    identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
    isKidsProfile: profiles?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
    contentProvenSafe: false,
    adultToggleEnabled:
        sl.isRegistered<PlaybackPrefs>() && sl<PlaybackPrefs>().nsfwSources,
  );
}

/// Kunci pemilik sesi produksi (akun + profil); kosong = fail-closed.
String danmakuNativeOwnerKey() {
  if (!sl.isRegistered<ViewerProfileStore>()) return '';
  return sl<ViewerProfileStore>().torrentIdentity;
}

/// Sesi payload native untuk satu sesi player TV native.
///
/// Satu sesi per launch player; [start] mendorong payload awal,
/// [updateEpisode] dipanggil saat native berganti episode, flip
/// gate/pemilik didengar live lewat listenable, dan [stop]
/// mendorong clear. Semua jalur membaca item hanya lewat
/// [DanmakuImportSession.itemsForOverlay].
class DanmakuNativePayloadSession {
  DanmakuNativePayloadSession({
    required this.sourceId,
    required this.showUrl,
    required int episodeIndex,
    required String episodeId,
    required DanmakuNativePush push,
    DanmakuImportSession? importSession,
    DanmakuImportGateContext Function()? gateProvider,
    String Function()? ownerKeyProvider,
    Listenable? gateListenable,
  }) : _episodeIndex = episodeIndex,
       _episodeId = episodeId,
       _push = push,
       _importSession = importSession ?? DanmakuImportSession.shared,
       _gateProvider = gateProvider ?? danmakuNativeGateSnapshot,
       _ownerKeyProvider = ownerKeyProvider ?? danmakuNativeOwnerKey,
       _gateListenable = gateListenable;

  final String sourceId;
  final String? showUrl;
  final DanmakuNativePush _push;
  final DanmakuImportSession _importSession;
  final DanmakuImportGateContext Function() _gateProvider;
  final String Function() _ownerKeyProvider;
  final Listenable? _gateListenable;

  int _episodeIndex;
  String _episodeId;
  bool _started = false;
  bool _stopped = false;
  int _generation = 0;
  int? _lastSignature;
  Map<String, dynamic>? _lastPayload;
  Future<void> _pushChain = Future<void>.value();

  int get episodeIndex => _episodeIndex;

  String get _episodeKey => danmakuEpisodeKey(
    sourceId: sourceId,
    showUrl: showUrl,
    episodeId: _episodeId,
  );

  /// Mulai mendengar flip gate/sesi dan dorong payload awal.
  void start() {
    if (_started || _stopped) return;
    _started = true;
    _importSession.addListener(_onGateFlip);
    _gateListenable?.addListener(_onGateFlip);
    refresh();
  }

  void _onGateFlip() {
    if (!_stopped) refresh();
  }

  /// Native berganti episode: episode lain membuang impor (lewat
  /// itemsForOverlay) dan native menerima clear untuk indeks baru.
  void updateEpisode({required int episodeIndex, required String episodeId}) {
    if (_stopped) return;
    _episodeIndex = episodeIndex;
    _episodeId = episodeId;
    refresh();
  }

  /// Payload untuk tarikan native (`danmakuOverlayItems`): gate
  /// dicek ulang segar; gate tertutup mengembalikan clear dan
  /// membuang impor, persis jalur push.
  Map<String, dynamic> payloadForNativePull() {
    if (_stopped) return danmakuNativeClearPayload(_episodeIndex);
    return _computePayload(queuePush: true);
  }

  /// Hitung ulang payload dari gate segar dan dorong ke native bila
  /// berubah (clear selalu didorong sesudah payload item).
  void refresh() {
    if (_stopped) return;
    _computePayload(queuePush: true);
  }

  Map<String, dynamic> _computePayload({required bool queuePush}) {
    final DanmakuImportGateContext gate;
    final String ownerKey;
    try {
      gate = _gateProvider();
      ownerKey = _ownerKeyProvider();
    } catch (_) {
      // Snapshot gate/pemilik gagal dibaca = gate tertutup:
      // impor dibuang, native menerima clear, player tidak jatuh.
      _importSession.clear();
      final clear = danmakuNativeClearPayload(_episodeIndex);
      _lastPayload = clear;
      if (queuePush) _queuePush(clear);
      return clear;
    }
    // Berkas user tidak pernah terbukti aman: toggle 18+ wajib,
    // apa pun contentProvenSafe yang diklaim pemanggil.
    final effectiveGate = DanmakuImportGateContext(
      identityLoaded: gate.identityLoaded,
      isKidsProfile: gate.isKidsProfile,
      incognito: gate.incognito,
      contentProvenSafe: false,
      adultToggleEnabled: gate.adultToggleEnabled,
    );
    final items = _importSession.itemsForOverlay(
      ownerKey: ownerKey,
      episodeKey: _episodeKey,
      gate: effectiveGate,
    );
    final payload = items.isEmpty
        ? danmakuNativeClearPayload(_episodeIndex)
        : encodeDanmakuNativePayload(
            episodeIndex: _episodeIndex,
            items: items,
          );
    _lastPayload = payload;
    if (queuePush) _queuePush(payload);
    return payload;
  }

  int _signatureOf(Map<String, dynamic> payload) {
    final items = payload['items'] as List<Map<String, dynamic>>;
    return Object.hash(
      payload['episodeIndex'],
      payload['clear'],
      Object.hashAll(<Object?>[
        for (final item in items)
          Object.hash(
            item['offsetMs'],
            item['text'],
            item['mode'],
            item['colorArgb'],
          ),
      ]),
    );
  }

  void _queuePush(Map<String, dynamic> payload) {
    // A clear from the import session must not wipe provider
    // items sharing the native overlay channel.
    if (payload['clear'] == true && danmakuNativeProviderHasItems) {
      return;
    }
    final signature = _signatureOf(payload);
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    final generation = ++_generation;
    final isClear = payload['clear'] == true;
    _pushChain = _pushChain.then((_) async {
      // Payload item basi tidak menimpa yang lebih baru; clear
      // selalu diterapkan (fail-closed).
      if (!isClear && generation != _generation) return;
      try {
        await _push(payload);
      } catch (_) {
        // Native belum/tidak mendukung overlay (renderer belum
        // terpasang di build ini): payload awal tetap tersedia
        // lewat pull; kegagalan channel tidak boleh menjatuhkan
        // player dan teks tidak pernah di-log.
      }
    });
  }

  /// Berhenti mendengar dan dorong clear terakhir ke native.
  /// [pushClear] false untuk sesi yang sudah digantikan sesi player
  /// baru di channel yang sama: clear-nya tidak boleh menghapus
  /// payload sesi pengganti.
  Future<void> stop({bool pushClear = true}) async {
    if (_stopped) return;
    _stopped = true;
    _importSession.removeListener(_onGateFlip);
    _gateListenable?.removeListener(_onGateFlip);
    _generation++;
    _lastSignature = null;
    final clear = danmakuNativeClearPayload(_episodeIndex);
    _lastPayload = clear;
    if (pushClear) {
      _pushChain = _pushChain.then((_) async {
        try {
          await _push(clear);
        } catch (_) {
          // Best-effort clear push: native re-pulls on load and the
          // gate re-checks before anything renders.
        }
      });
    }
    await _pushChain;
  }

  /// Payload terakhir yang dihitung (untuk test/diagnostik tanpa teks
  /// di log — jangan pernah mencetak isi payload).
  @visibleForTesting
  Map<String, dynamic>? get debugLastPayload => _lastPayload;

  /// Tunggu semua push antre selesai (test).
  @visibleForTesting
  Future<void> get debugPushSettled => _pushChain;
}

/// Sesi payload native yang sedang aktif (satu player TV native
/// pada satu waktu); handler pull native membaca dari sini.
DanmakuNativePayloadSession? activeDanmakuNativeSession;

/// Mulai sesi payload untuk launch player native di [channel].
DanmakuNativePayloadSession startDanmakuNativePayload({
  required MethodChannel channel,
  required String sourceId,
  required String? showUrl,
  required int episodeIndex,
  required String episodeId,
}) {
  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final session = DanmakuNativePayloadSession(
    sourceId: sourceId,
    showUrl: showUrl,
    episodeIndex: episodeIndex,
    episodeId: episodeId,
    push: (payload) =>
        channel.invokeMethod<void>(danmakuNativePushMethod, payload),
    gateListenable: Listenable.merge(<Listenable?>[
      IncognitoMode.notifier,
      PlaybackPrefs.nsfwSourcesChanges,
      profiles?.revision,
    ]),
  );
  activeDanmakuNativeSession = session;
  session.start();
  return session;
}

/// Hentikan [session] bila ia masih sesi aktif; sesi player yang
/// sudah digantikan tidak membersihkan payload sesi penggantinya.
Future<void> stopDanmakuNativePayload(
  DanmakuNativePayloadSession? session,
) async {
  if (session == null) return;
  final isActive = identical(activeDanmakuNativeSession, session);
  if (isActive) activeDanmakuNativeSession = null;
  await session.stop(pushClear: isActive);
}

/// Jawaban handler pull native; tanpa sesi aktif = clear jujur.
Map<String, dynamic> danmakuNativePullReply() {
  final session = activeDanmakuNativeSession;
  if (session == null) return danmakuNativeClearPayload(-1);
  return session.payloadForNativePull();
}

/// Whether the provider overlay session last pushed items. The
/// import session shares the native `setDanmakuOverlay` channel:
/// its clear must not wipe provider items (and vice versa at the
/// provider send sites), because each payload is a full overlay
/// state. Production provider registry is empty, so in practice
/// this stays false until a real source is chosen.
bool danmakuNativeProviderHasItems = false;

/// Whether the active import session currently has items to show.
bool get danmakuNativeImportHasItems {
  final items = activeDanmakuNativeSession?._lastPayload?['items'];
  return items is List && items.isNotEmpty;
}

/// Merge provider + local-import pull payloads into one full
/// overlay state: items concatenated, display allowed when either
/// gate allows, clear only when both are empty.
Map<String, dynamic> danmakuNativeCombinePayloads(
  Map<String, Object?> provider,
  Map<String, dynamic> imported,
) {
  final providerItems = provider['items'] is List
      ? (provider['items'] as List).cast<Object?>()
      : const <Object?>[];
  final importItems = imported['items'] is List
      ? (imported['items'] as List).cast<Object?>()
      : const <Object?>[];
  final items = [...providerItems, ...importItems];
  final providerIndex = (provider['episodeIndex'] as num?)?.toInt() ?? -1;
  final importIndex = (imported['episodeIndex'] as num?)?.toInt() ?? -1;
  return <String, dynamic>{
    'displayAllowed':
        provider['displayAllowed'] == true || importItems.isNotEmpty,
    'episodeIndex': providerIndex >= 0 ? providerIndex : importIndex,
    'clear': items.isEmpty,
    'items': items,
  };
}
