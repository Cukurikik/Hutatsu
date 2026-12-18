/// Planner sesi cast plugin: rencana deklaratif
/// terverifikasi + media host + hasil discovery host
/// menjadi permintaan sesi cast tervalidasi, atau
/// penolakan fail-closed dengan alasan jujur.
///
/// Host yang menjalankan sesi nyata (CastController/
/// MediaRouter bawaan untuk googleCast); berkas ini tidak
/// membuka soket, tidak menemukan perangkat, dan tidak
/// menjalankan kode plugin apa pun. Discovery yang belum
/// terbukti dinyatakan `discoveryUnknown`, bukan tersedia.
///
/// Privasi: judul/poster media dewasa (NSFW) tidak pernah
/// masuk permintaan sesi maupun ringkasan log, bahkan
/// dengan toggle 18+ menyala; ringkasan log tidak pernah
/// memuat judul, URL, atau label perangkat. Plugin tidak
/// menerima kredensial dan tidak menentukan URL media —
/// URL berasal dari host dan divalidasi di sini.
library;

import '../hutatsu_plugin_execution.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';
import 'hutatsu_plugin_cast.dart';

/// Keadaan discovery menurut host. `unknown` berarti host
/// belum membuktikan ada/tidaknya target (discovery belum
/// jalan/selesai); planner tidak mengarang ketersediaan.
enum HutatsuPluginCastDiscoveryState {
  unknown,
  unavailable,
  available,
  connected,
}

/// Hasil discovery host untuk satu target terpilih.
class HutatsuPluginCastDiscovery {
  const HutatsuPluginCastDiscovery({
    this.state = HutatsuPluginCastDiscoveryState.unknown,
    this.protocol,
    this.deviceLabel,
  });

  final HutatsuPluginCastDiscoveryState state;

  /// Protokol perangkat yang ditemukan host; wajib cocok
  /// profil target bila discovery menyatakan tersedia.
  final HutatsuPluginCastProtocol? protocol;

  /// Label perangkat dari host (data host, bukan plugin);
  /// hanya diteruskan bila bersih, tidak pernah ke log.
  final String? deviceLabel;
}

class HutatsuPluginCastSubtitle {
  const HutatsuPluginCastSubtitle({
    required this.url,
    required this.format,
    required this.languageTag,
  });

  final String url;

  /// Format asal (vtt/srt/ass/...); yang tidak didukung
  /// profil target dibuang dan dihitung jujur.
  final String format;
  final String languageTag;
}

/// Deskripsi media dari host. Dimensi/fps/bitrate boleh
/// null bila host tidak tahu; planner menandai sesi
/// `capabilityProven=false` alih-alih mengklaim cocok.
class HutatsuPluginCastMedia {
  const HutatsuPluginCastMedia({
    required this.url,
    required this.container,
    this.title,
    this.posterUrl,
    this.nsfw = false,
    this.subtitles = const [],
    this.startMs = 0,
    this.durationMs = 0,
    this.width,
    this.height,
    this.fps,
    this.bitrateKbps,
    this.hdr = false,
  });

  final String url;
  final HutatsuPluginCastContainer container;
  final String? title;
  final String? posterUrl;
  final bool nsfw;
  final List<HutatsuPluginCastSubtitle> subtitles;
  final int startMs;
  final int durationMs;
  final int? width;
  final int? height;
  final int? fps;
  final int? bitrateKbps;
  final bool hdr;
}

enum HutatsuPluginCastDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  notCastPlugin,
  capabilityNotApproved,
  pluginNsfwBlocked,
  mediaNsfwBlocked,
  noCastProfile,
  targetNotInProfile,
  discoveryUnknown,
  targetUnavailable,
  protocolMismatch,
  invalidMedia,
  unsafeMediaUrl,
  containerNotSupported,
  exceedsTargetCapability,
  hdrNotSupported,
}

class HutatsuPluginCastSessionSubtitle {
  const HutatsuPluginCastSessionSubtitle({
    required this.url,
    required this.languageTag,
  });

  final String url;
  final String languageTag;

  /// Receiver hanya menerima WebVTT; SRT dikonversi
  /// proxy host (selaras castSubtitleMaps bawaan).
  String get format => 'vtt';
}

/// Permintaan sesi tervalidasi untuk host jalankan lewat
/// jalur cast bawaannya. Tak bisa diubah.
class HutatsuPluginCastSessionRequest {
  HutatsuPluginCastSessionRequest({
    required this.pluginId,
    required this.targetId,
    required this.protocol,
    required this.url,
    required this.container,
    required this.title,
    required this.posterUrl,
    required this.deviceLabel,
    required List<HutatsuPluginCastSessionSubtitle> subtitles,
    required this.startMs,
    required this.durationMs,
    required this.nsfw,
    required this.capabilityProven,
  }) : subtitles = List.unmodifiable(subtitles);

  final String pluginId;
  final String targetId;
  final HutatsuPluginCastProtocol protocol;
  final String url;
  final HutatsuPluginCastContainer container;

  /// Null untuk media dewasa (tidak bocor ke target)
  /// atau judul kotor/kosong.
  final String? title;
  final String? posterUrl;
  final String? deviceLabel;
  final List<HutatsuPluginCastSessionSubtitle> subtitles;
  final int startMs;
  final int durationMs;
  final bool nsfw;

  /// False bila dimensi/fps/bitrate media tidak diketahui
  /// host sehingga kecocokan batas target belum terbukti.
  final bool capabilityProven;

  String get mimeType => container.mimeType;

  /// Ringkasan aman log: tanpa judul, URL, poster, atau
  /// label perangkat.
  String get logSummary =>
      'cast plugin=$pluginId target=$targetId '
      'protocol=${protocol.wireName} '
      'container=${container.wireName} nsfw=$nsfw '
      'subtitles=${subtitles.length} '
      'capabilityProven=$capabilityProven';
}

class HutatsuPluginCastResult {
  const HutatsuPluginCastResult(
    this.decision, {
    this.session,
    this.droppedSubtitleCount = 0,
  });

  final HutatsuPluginCastDecision decision;
  final HutatsuPluginCastSessionRequest? session;

  /// Subtitle dibuang (format tak didukung profil, URL
  /// tidak aman, atau bahasa tidak sah); dinyatakan jujur.
  final int droppedSubtitleCount;

  bool get isAllowed =>
      decision == HutatsuPluginCastDecision.allowed && session != null;

  String get message => switch (decision) {
        HutatsuPluginCastDecision.allowed =>
          'Sesi cast tervalidasi dan boleh dijalankan host.',
        HutatsuPluginCastDecision.identityNotLoaded =>
          'Identitas profil belum termuat, cast ditahan.',
        HutatsuPluginCastDecision.kidsProfile =>
          'Profil Kids tidak boleh memakai plugin cast.',
        HutatsuPluginCastDecision.incognito =>
          'Mode incognito tidak boleh memakai plugin cast.',
        HutatsuPluginCastDecision.notCastPlugin =>
          'Plugin ini bukan plugin cast, ditahan.',
        HutatsuPluginCastDecision.capabilityNotApproved =>
          'Kemampuan cast belum disetujui eksplisit, ditahan.',
        HutatsuPluginCastDecision.pluginNsfwBlocked =>
          'Plugin dewasa butuh toggle 18+, cast ditahan.',
        HutatsuPluginCastDecision.mediaNsfwBlocked =>
          'Media dewasa butuh toggle 18+, cast ditahan.',
        HutatsuPluginCastDecision.noCastProfile =>
          'Plugin tidak menyatakan profil cast, ditahan.',
        HutatsuPluginCastDecision.targetNotInProfile =>
          'Target tidak ada di profil plugin, ditahan.',
        HutatsuPluginCastDecision.discoveryUnknown =>
          'Target cast belum terbukti ditemukan, ditahan.',
        HutatsuPluginCastDecision.targetUnavailable =>
          'Target cast tidak tersedia, ditahan.',
        HutatsuPluginCastDecision.protocolMismatch =>
          'Protokol perangkat tidak cocok profil, ditahan.',
        HutatsuPluginCastDecision.invalidMedia =>
          'Deskripsi media tidak sah, ditahan.',
        HutatsuPluginCastDecision.unsafeMediaUrl =>
          'URL media tidak aman untuk cast, ditahan.',
        HutatsuPluginCastDecision.containerNotSupported =>
          'Kontainer media tidak didukung target, ditahan.',
        HutatsuPluginCastDecision.exceedsTargetCapability =>
          'Media melampaui batas kemampuan target, ditahan.',
        HutatsuPluginCastDecision.hdrNotSupported =>
          'Target tidak mendukung HDR, ditahan.',
      };
}

const int hutatsuPluginCastMaxSubtitles = 16;
const int hutatsuPluginCastMaxTitleLength = 200;
const int hutatsuPluginCastMaxDurationMs = 24 * 60 * 60 * 1000;

final RegExp _languageTagPattern =
    RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8}){0,2}$');

/// Rencanakan sesi cast. Urutan fail-closed: konteks
/// profil (identitas/Kids/incognito) sebelum media
/// disentuh, lalu jenis+kemampuan+persetujuan, NSFW
/// plugin/media, profil+target, discovery jujur, baru
/// validasi media dan kecocokan kemampuan target.
HutatsuPluginCastResult hutatsuPluginPlanCastSession({
  required HutatsuPluginGateContext context,
  required HutatsuPluginDeclarativePlan plan,
  required HutatsuPluginCastMedia media,
  HutatsuPluginCastDiscovery discovery =
      const HutatsuPluginCastDiscovery(),
  String? targetId,
}) {
  HutatsuPluginCastResult blocked(HutatsuPluginCastDecision decision) =>
      HutatsuPluginCastResult(decision);

  if (!context.identityLoaded) {
    return blocked(HutatsuPluginCastDecision.identityNotLoaded);
  }
  if (context.isKids) {
    return blocked(HutatsuPluginCastDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuPluginCastDecision.incognito);
  }
  if (plan.kind != HutatsuPluginKind.cast) {
    return blocked(HutatsuPluginCastDecision.notCastPlugin);
  }
  if (!plan.allowsHook(HutatsuPluginCapability.castProvide) ||
      !context.approvedCapabilities
          .contains(HutatsuPluginCapability.castProvide)) {
    return blocked(HutatsuPluginCastDecision.capabilityNotApproved);
  }
  if (plan.nsfw && !context.adultToggle18) {
    return blocked(HutatsuPluginCastDecision.pluginNsfwBlocked);
  }
  if (media.nsfw && !context.adultToggle18) {
    return blocked(HutatsuPluginCastDecision.mediaNsfwBlocked);
  }
  final profile = plan.castProfile;
  if (profile == null) {
    return blocked(HutatsuPluginCastDecision.noCastProfile);
  }
  final target = targetId == null
      ? profile.defaultTarget
      : profile.targetById(targetId);
  if (target == null) {
    return blocked(HutatsuPluginCastDecision.targetNotInProfile);
  }
  switch (discovery.state) {
    case HutatsuPluginCastDiscoveryState.unknown:
      return blocked(HutatsuPluginCastDecision.discoveryUnknown);
    case HutatsuPluginCastDiscoveryState.unavailable:
      return blocked(HutatsuPluginCastDecision.targetUnavailable);
    case HutatsuPluginCastDiscoveryState.available:
    case HutatsuPluginCastDiscoveryState.connected:
      break;
  }
  if (discovery.protocol != target.protocol) {
    return blocked(HutatsuPluginCastDecision.protocolMismatch);
  }
  if (media.startMs < 0 ||
      media.durationMs < 0 ||
      media.durationMs > hutatsuPluginCastMaxDurationMs ||
      (media.durationMs > 0 && media.startMs > media.durationMs) ||
      media.subtitles.length > hutatsuPluginCastMaxSubtitles ||
      (media.width != null && media.width! <= 0) ||
      (media.height != null && media.height! <= 0) ||
      (media.fps != null && media.fps! <= 0) ||
      (media.bitrateKbps != null && media.bitrateKbps! <= 0)) {
    return blocked(HutatsuPluginCastDecision.invalidMedia);
  }
  if (!_isSafeCastUrl(media.url)) {
    return blocked(HutatsuPluginCastDecision.unsafeMediaUrl);
  }
  if (!target.containers.contains(media.container)) {
    return blocked(HutatsuPluginCastDecision.containerNotSupported);
  }
  if (media.hdr && !target.hdr) {
    return blocked(HutatsuPluginCastDecision.hdrNotSupported);
  }
  final exceeds = (media.width != null && media.width! > target.maxWidth) ||
      (media.height != null && media.height! > target.maxHeight) ||
      (media.fps != null && media.fps! > target.maxFps) ||
      (media.bitrateKbps != null &&
          target.maxBitrateKbps != null &&
          media.bitrateKbps! > target.maxBitrateKbps!);
  if (exceeds) {
    return blocked(HutatsuPluginCastDecision.exceedsTargetCapability);
  }
  final capabilityProven = media.width != null &&
      media.height != null &&
      media.fps != null &&
      (target.maxBitrateKbps == null || media.bitrateKbps != null);

  final subtitles = <HutatsuPluginCastSessionSubtitle>[];
  var dropped = 0;
  for (final subtitle in media.subtitles) {
    final format = subtitle.format.toLowerCase();
    if (!target.subtitleFormats.contains(format) ||
        !_languageTagPattern.hasMatch(subtitle.languageTag) ||
        !_isSafeCastUrl(subtitle.url)) {
      dropped++;
      continue;
    }
    subtitles.add(
      HutatsuPluginCastSessionSubtitle(
        url: subtitle.url,
        languageTag: subtitle.languageTag,
      ),
    );
  }

  // Media dewasa: judul/poster tidak pernah menyeberang
  // ke target, bahkan dengan toggle 18+ menyala.
  String? title;
  String? posterUrl;
  if (!media.nsfw) {
    final rawTitle = media.title;
    if (rawTitle != null &&
        hutatsuPluginCastIsCleanText(
          rawTitle,
          hutatsuPluginCastMaxTitleLength,
        )) {
      title = rawTitle.trim();
    }
    final rawPoster = media.posterUrl;
    if (rawPoster != null &&
        hutatsuPluginClassifyUrl(
              rawPoster,
              role: HutatsuPluginUrlRole.homepage,
            ) ==
            HutatsuPluginUrlClass.ok) {
      posterUrl = rawPoster;
    }
  }
  final rawLabel = discovery.deviceLabel;
  final deviceLabel = rawLabel != null &&
          hutatsuPluginCastIsCleanText(
            rawLabel,
            hutatsuPluginCastMaxLabelLength,
          )
      ? rawLabel.trim()
      : null;

  return HutatsuPluginCastResult(
    HutatsuPluginCastDecision.allowed,
    droppedSubtitleCount: dropped,
    session: HutatsuPluginCastSessionRequest(
      pluginId: plan.pluginId,
      targetId: target.id,
      protocol: target.protocol,
      url: media.url,
      container: media.container,
      title: title,
      posterUrl: posterUrl,
      deviceLabel: deviceLabel,
      subtitles: subtitles,
      startMs: media.startMs,
      durationMs: media.durationMs,
      nsfw: media.nsfw,
      capabilityProven: capabilityProven,
    ),
  );
}

/// URL media cast yang aman: HTTPS publik bersih menurut
/// classifier plugin yang sama (tanpa user-info/fragmen/
/// query kredensial/blacklist), atau HTTP(S) ke alamat
/// LAN privat RFC1918 untuk proxy lokal host yang receiver
/// memang harus jangkau. Loopback/link-local/publik HTTP
/// ditolak; query kredensial ditolak di semua jalur.
bool _isSafeCastUrl(String raw) {
  if (raw.isEmpty || raw.trim() != raw || raw.contains('\\')) {
    return false;
  }
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      uri.host.isEmpty) {
    return false;
  }
  for (final key in uri.queryParameters.keys) {
    if (hutatsuPluginIsCredentialName(key)) return false;
  }
  if (uri.scheme == 'https' &&
      hutatsuPluginClassifyUrl(
            raw,
            role: HutatsuPluginUrlRole.homepage,
          ) ==
          HutatsuPluginUrlClass.ok) {
    return true;
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  return _isPrivateLanIpv4(uri.host);
}

bool _isPrivateLanIpv4(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return false;
  final octets = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 3) return false;
    // Tolak nol di depan (bentuk oktal/ambigu).
    if (part.length > 1 && part.startsWith('0')) return false;
    final value = int.tryParse(part);
    if (value == null || value < 0 || value > 255) return false;
    octets.add(value);
  }
  final a = octets[0];
  final b = octets[1];
  return a == 10 ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 && b == 168);
}
