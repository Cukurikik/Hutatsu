/// Profil target cast deklaratif plugin Hutatsu.
///
/// Profil adalah DATA di dalam entry terverifikasi hash:
/// daftar kelas target yang plugin deklarasikan (protokol,
/// batas resolusi/fps/bitrate, kontainer, format subtitle,
/// HDR). Ini BUKAN discovery perangkat dan BUKAN sesi cast:
/// plugin tidak pernah menyerahkan alamat IP/host/URL
/// target, kredensial, atau kode; host yang menemukan
/// perangkat nyata lewat discovery bawaannya (mis.
/// CastController/MediaRouter yang sudah ada) dan planner
/// sesi mencocokkan hasil discovery itu dengan profil ini.
/// Target yang belum terbukti ditemukan dinyatakan
/// `unknown` oleh planner, tidak pernah diklaim tersedia.
///
/// Fail-closed: hanya kind=cast dengan hook castProvide
/// (sensitif, persetujuan eksplisit per kemampuan), field
/// tertutup, tanpa field kredensial/alamat, batas jumlah
/// target dan nilai numerik ditegakkan parser.
library;

import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

enum HutatsuPluginCastProtocol { googleCast, airPlay, dlna }

extension HutatsuPluginCastProtocolInfo on HutatsuPluginCastProtocol {
  String get wireName => name;
}

HutatsuPluginCastProtocol? hutatsuPluginCastProtocolFromWire(
  String raw,
) {
  for (final protocol in HutatsuPluginCastProtocol.values) {
    if (protocol.wireName == raw) return protocol;
  }
  return null;
}

enum HutatsuPluginCastContainer { hls, mp4 }

extension HutatsuPluginCastContainerInfo on HutatsuPluginCastContainer {
  String get wireName => name;

  /// MIME yang diharapkan receiver, selaras pemetaan
  /// CastController bawaan (castMimeFor).
  String get mimeType => switch (this) {
        HutatsuPluginCastContainer.hls => 'application/x-mpegURL',
        HutatsuPluginCastContainer.mp4 => 'video/mp4',
      };
}

HutatsuPluginCastContainer? hutatsuPluginCastContainerFromWire(
  String raw,
) {
  for (final container in HutatsuPluginCastContainer.values) {
    if (container.wireName == raw) return container;
  }
  return null;
}

/// Format subtitle yang boleh dideklarasikan target.
/// ASS/SSA sengaja tidak ada: receiver cast bawaan
/// menolaknya; SRT dikonversi proxy host menjadi WebVTT.
const Set<String> hutatsuPluginCastSubtitleFormats = {'vtt', 'srt'};

const int hutatsuPluginCastMaxTargets = 8;
const int hutatsuPluginCastMaxLabelLength = 64;
const int hutatsuPluginCastMinWidth = 320;
const int hutatsuPluginCastMaxWidth = 7680;
const int hutatsuPluginCastMinHeight = 240;
const int hutatsuPluginCastMaxHeight = 4320;
const int hutatsuPluginCastMaxFps = 120;
const int hutatsuPluginCastMaxBitrateKbps = 200000;

/// Satu kelas target cast terdeklarasi; tak bisa diubah.
/// [id] adalah identifier profil, bukan alamat perangkat.
class HutatsuPluginCastTarget {
  HutatsuPluginCastTarget({
    required this.id,
    required this.label,
    required this.protocol,
    required this.maxWidth,
    required this.maxHeight,
    required this.maxFps,
    this.maxBitrateKbps,
    required Set<HutatsuPluginCastContainer> containers,
    required Set<String> subtitleFormats,
    this.hdr = false,
  })  : containers = Set.unmodifiable(containers),
        subtitleFormats = Set.unmodifiable(subtitleFormats);

  final String id;
  final String label;
  final HutatsuPluginCastProtocol protocol;
  final int maxWidth;
  final int maxHeight;
  final int maxFps;
  final int? maxBitrateKbps;
  final Set<HutatsuPluginCastContainer> containers;
  final Set<String> subtitleFormats;
  final bool hdr;
}

/// Profil cast terverifikasi dari entry; tak bisa diubah.
class HutatsuPluginCastProfile {
  HutatsuPluginCastProfile({
    required List<HutatsuPluginCastTarget> targets,
    required this.defaultTargetId,
  }) : targets = List.unmodifiable(targets);

  final List<HutatsuPluginCastTarget> targets;
  final String defaultTargetId;

  HutatsuPluginCastTarget? targetById(String id) {
    for (final target in targets) {
      if (target.id == id) return target;
    }
    return null;
  }

  HutatsuPluginCastTarget get defaultTarget =>
      targetById(defaultTargetId) ?? targets.first;
}

const Set<String> _castFields = {'targets', 'defaultTargetId'};
const Set<String> _targetFields = {
  'id',
  'label',
  'protocol',
  'maxWidth',
  'maxHeight',
  'maxFps',
  'maxBitrateKbps',
  'containers',
  'subtitleFormats',
  'hdr',
};

final RegExp _targetIdPattern = RegExp(r'^[a-z][a-z0-9-]{0,47}$');
final RegExp _dirtyTextPattern = RegExp(
  '[\u0000-\u001f\u007f\u200b-\u200f\u202a-\u202e\u2060-\u2064\ufeff\ufffd]',
);

/// Teks label/judul bersih: tanpa kontrol, bidi, invisible,
/// atau replacement char, dan bukan kosong sesudah trim.
bool hutatsuPluginCastIsCleanText(String raw, int maxLength) {
  final trimmed = raw.trim();
  return trimmed.isNotEmpty &&
      trimmed.length <= maxLength &&
      !_dirtyTextPattern.hasMatch(raw) &&
      !hutatsuPluginIsCredentialName(trimmed);
}

/// Parse blok `cast` entry. Mengembalikan null bila bentuk
/// apa pun tidak sah (pemanggil memetakan ke reject entry).
/// [hooks] adalah hook entry yang sudah terparse: profil
/// tanpa hook castProvide ditolak di sini supaya entry
/// tidak pernah menjanjikan cast yang tidak disetujui.
HutatsuPluginCastProfile? hutatsuPluginParseCastProfile(
  Object? raw,
  List<HutatsuPluginCapability> hooks,
) {
  if (!hooks.contains(HutatsuPluginCapability.castProvide)) {
    return null;
  }
  if (raw is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_castFields.contains(key)) return null;
  }
  final targetsRaw = raw['targets'];
  if (targetsRaw is! List ||
      targetsRaw.isEmpty ||
      targetsRaw.length > hutatsuPluginCastMaxTargets) {
    return null;
  }
  final targets = <HutatsuPluginCastTarget>[];
  final seenIds = <String>{};
  for (final targetRaw in targetsRaw) {
    final target = _parseTarget(targetRaw);
    if (target == null || !seenIds.add(target.id)) return null;
    targets.add(target);
  }
  final defaultTargetId = raw['defaultTargetId'];
  if (defaultTargetId is! String ||
      !seenIds.contains(defaultTargetId)) {
    return null;
  }
  return HutatsuPluginCastProfile(
    targets: targets,
    defaultTargetId: defaultTargetId,
  );
}

HutatsuPluginCastTarget? _parseTarget(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  for (final key in raw.keys) {
    if (!_targetFields.contains(key)) return null;
  }
  final id = raw['id'];
  if (id is! String || !_targetIdPattern.hasMatch(id)) return null;
  final label = raw['label'];
  if (label is! String ||
      !hutatsuPluginCastIsCleanText(
        label,
        hutatsuPluginCastMaxLabelLength,
      )) {
    return null;
  }
  final protocolRaw = raw['protocol'];
  final protocol = protocolRaw is String
      ? hutatsuPluginCastProtocolFromWire(protocolRaw)
      : null;
  if (protocol == null) return null;
  final maxWidth = raw['maxWidth'];
  if (maxWidth is! int ||
      maxWidth < hutatsuPluginCastMinWidth ||
      maxWidth > hutatsuPluginCastMaxWidth) {
    return null;
  }
  final maxHeight = raw['maxHeight'];
  if (maxHeight is! int ||
      maxHeight < hutatsuPluginCastMinHeight ||
      maxHeight > hutatsuPluginCastMaxHeight) {
    return null;
  }
  final maxFps = raw['maxFps'];
  if (maxFps is! int || maxFps < 1 || maxFps > hutatsuPluginCastMaxFps) {
    return null;
  }
  int? maxBitrateKbps;
  if (raw.containsKey('maxBitrateKbps')) {
    final value = raw['maxBitrateKbps'];
    if (value is! int ||
        value < 100 ||
        value > hutatsuPluginCastMaxBitrateKbps) {
      return null;
    }
    maxBitrateKbps = value;
  }
  final containersRaw = raw['containers'];
  if (containersRaw is! List ||
      containersRaw.isEmpty ||
      containersRaw.length > HutatsuPluginCastContainer.values.length) {
    return null;
  }
  final containers = <HutatsuPluginCastContainer>{};
  for (final containerRaw in containersRaw) {
    final container = containerRaw is String
        ? hutatsuPluginCastContainerFromWire(containerRaw)
        : null;
    if (container == null || !containers.add(container)) return null;
  }
  final subtitlesRaw = raw['subtitleFormats'];
  if (subtitlesRaw is! List ||
      subtitlesRaw.length > hutatsuPluginCastSubtitleFormats.length) {
    return null;
  }
  final subtitleFormats = <String>{};
  for (final subtitleRaw in subtitlesRaw) {
    if (subtitleRaw is! String ||
        !hutatsuPluginCastSubtitleFormats.contains(subtitleRaw) ||
        !subtitleFormats.add(subtitleRaw)) {
      return null;
    }
  }
  var hdr = false;
  if (raw.containsKey('hdr')) {
    final value = raw['hdr'];
    if (value is! bool) return null;
    hdr = value;
  }
  return HutatsuPluginCastTarget(
    id: id,
    label: label.trim(),
    protocol: protocol,
    maxWidth: maxWidth,
    maxHeight: maxHeight,
    maxFps: maxFps,
    maxBitrateKbps: maxBitrateKbps,
    containers: containers,
    subtitleFormats: subtitleFormats,
    hdr: hdr,
  );
}
