import 'dart:convert';

import 'package:json_annotation/json_annotation.dart';

part 'tracker_blob.g.dart';

/// The manual reader defaulted a missing/null `trackers` to an empty map
/// and copied each session map with [Map.from], so a Hive-decoded
/// `Map<dynamic, dynamic>` reads exactly like a JSON-decoded one. The
/// generated cast would throw on both; keep the old tolerance verbatim.
/// S112 jarum112: version fail-closed — num finite saja
/// (truncasi double lama utuh); cast generated mentah
/// throw pada v 1e999/string/bool dan meruntuhkan decode
/// blob utuh termasuk trackers sah. Sisanya 0 seperti
/// missing/null lama.
int _versionFromJson(Object? value) =>
    value is num && value.isFinite ? value.toInt() : 0;

Map<String, Map<String, dynamic>> _trackersFromJson(Object? value) =>
    ((value as Map?) ?? const {}).map(
      (k, v) => MapEntry(k as String, Map<String, dynamic>.from(v as Map)),
    );

/// A relayed bundle of tracker sessions. `trackers` is keyed by the stable ids
/// 'anilist' | 'mal' | 'simkl'; each value is that service's persisted session
/// map verbatim. Only connected trackers appear.
@JsonSerializable()
class TrackerBlob {
  const TrackerBlob({required this.version, required this.trackers});

  static const int currentVersion = 1;

  @JsonKey(name: 'v', fromJson: _versionFromJson)
  final int version;
  @JsonKey(fromJson: _trackersFromJson)
  final Map<String, Map<String, dynamic>> trackers;

  Map<String, dynamic> toJson() => _$TrackerBlobToJson(this);

  String encode() => jsonEncode(toJson());

  factory TrackerBlob.fromJson(Map<String, dynamic> j) =>
      _$TrackerBlobFromJson(j);

  factory TrackerBlob.decode(String s) =>
      TrackerBlob.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
