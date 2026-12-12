// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'viewer_profile.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ViewerProfile _$ViewerProfileFromJson(Map<String, dynamic> json) =>
    ViewerProfile(
      id: json['id'] as EntityId,
      name: json['name'] as String,
      bio: json['bio'] as String? ?? '',
      avatar: (json['avatar'] as num?)?.toInt() ?? 0,
      isKids: json['isKids'] == null ? false : _isKidsFromJson(json['isKids']),
      photoUrl: json['photoUrl'] as ImageUrl?,
      coverUrl: json['coverUrl'] as ImageUrl?,
      accentColor: (json['accentColor'] as num?)?.toInt(),
      materialYou: json['materialYou'] as bool?,
      amoled: json['amoled'] as bool?,
    );

Map<String, dynamic> _$ViewerProfileToJson(ViewerProfile instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'bio': instance.bio,
      'avatar': instance.avatar,
      'isKids': instance.isKids,
      'photoUrl': instance.photoUrl,
      'coverUrl': instance.coverUrl,
      'accentColor': instance.accentColor,
      'materialYou': instance.materialYou,
      'amoled': instance.amoled,
    };
