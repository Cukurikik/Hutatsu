// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tracker_blob.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TrackerBlob _$TrackerBlobFromJson(Map<String, dynamic> json) => TrackerBlob(
  version: (json['v'] as num?)?.toInt() ?? 0,
  trackers: _trackersFromJson(json['trackers']),
);

Map<String, dynamic> _$TrackerBlobToJson(TrackerBlob instance) =>
    <String, dynamic>{'v': instance.version, 'trackers': instance.trackers};
