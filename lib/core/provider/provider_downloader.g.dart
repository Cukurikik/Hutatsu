// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'provider_downloader.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CachedProvider _$CachedProviderFromJson(Map<String, dynamic> json) =>
    CachedProvider(
      name: json['name'] as String,
      jsCode: json['jsCode'] as String,
      url: json['url'] as WebUrl,
      fetchedAt: DateTime.parse(json['fetchedAt'] as String),
    );

Map<String, dynamic> _$CachedProviderToJson(CachedProvider instance) =>
    <String, dynamic>{
      'name': instance.name,
      'jsCode': instance.jsCode,
      'url': instance.url,
      'fetchedAt': instance.fetchedAt.toIso8601String(),
    };
