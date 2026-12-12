// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'provider_registry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ProviderRegistryEntry _$ProviderRegistryEntryFromJson(
  Map<String, dynamic> json,
) => ProviderRegistryEntry(
  name: json['name'] as String,
  url: json['url'] as WebUrl,
  version: json['version'] as String? ?? '1.0.0',
  enabled: json['enabled'] as bool? ?? true,
  originRepoUrl: json['originRepoUrl'] as RepoUrl? ?? const RepoUrl(''),
  displayName: json['displayName'] as String? ?? '',
  logoUrl: json['logoUrl'] as ImageUrl? ?? const ImageUrl(''),
);

Map<String, dynamic> _$ProviderRegistryEntryToJson(
  ProviderRegistryEntry instance,
) => <String, dynamic>{
  'name': instance.name,
  'url': instance.url,
  'version': instance.version,
  'enabled': instance.enabled,
  'originRepoUrl': ?_originRepoUrlToJson(instance.originRepoUrl),
  'displayName': ?_displayNameToJson(instance.displayName),
  'logoUrl': ?_logoUrlToJson(instance.logoUrl),
};
