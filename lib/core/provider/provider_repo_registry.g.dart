// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'provider_repo_registry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

RepoSource _$RepoSourceFromJson(Map<String, dynamic> json) => RepoSource(
  id: _trimmedIdFromJson(json['id'] as String),
  name: _trimmedFromJson(json['name'] as String),
  version: json['version'] as String? ?? '1.0.0',
  type: json['type'] as String? ?? 'anime',
  lang: json['lang'] as String? ?? 'en',
  file: _trimmedFromJson(json['file'] as String),
  logo: json['logo'] as ImageUrl?,
  nsfw: json['nsfw'] as bool? ?? false,
  apiVersion: _apiVersionFromJson(json['apiVersion']),
);

Map<String, dynamic> _$RepoSourceToJson(RepoSource instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'version': instance.version,
      'type': instance.type,
      'lang': instance.lang,
      'file': instance.file,
      'logo': ?instance.logo,
      'nsfw': ?_nsfwToJson(instance.nsfw),
      'apiVersion': ?instance.apiVersion,
    };

ProviderRepo _$ProviderRepoFromJson(Map<String, dynamic> json) => ProviderRepo(
  url: json['url'] as WebUrl,
  name: json['name'] as String? ?? 'Unnamed repo',
  description: json['description'] as String? ?? '',
  sources: _repoSourcesFromJson(json['sources']),
  lastSyncedAt: _lastSyncedAtFromJson(json['lastSyncedAt']),
  customName: _customNameFromJson(json['customName'] as String?),
);

Map<String, dynamic> _$ProviderRepoToJson(ProviderRepo instance) =>
    <String, dynamic>{
      'url': instance.url,
      'name': instance.name,
      'description': instance.description,
      'sources': _repoSourcesToJson(instance.sources),
      'lastSyncedAt': instance.lastSyncedAt.toIso8601String(),
      'customName': ?instance.customName,
    };
