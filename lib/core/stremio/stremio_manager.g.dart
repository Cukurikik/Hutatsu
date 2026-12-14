// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stremio_manager.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

StremioInstallation _$StremioInstallationFromJson(Map<String, dynamic> json) =>
    StremioInstallation(
      id: json['id'] as EntityId,
      name: json['name'] as String,
      version: json['version'] as String,
      manifestId: json['manifestId'] as ManifestId,
      types: _castStringListFromJson(json['types']),
      idPrefixes: _castStringListFromJson(json['idPrefixes']),
      resources: _stremioResourcesFromJson(json['resources']),
      catalogs: _stremioCatalogsFromJson(json['catalogs']),
      enabled: _enabledFromJson(json['enabled']),
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      urlDigest: json['urlDigest'] as String? ?? '',
      description: json['description'] as String?,
      logo: json['logo'] as ImageUrl?,
      position: (json['position'] as num?)?.toInt(),
      hiddenCatalogs: json['hiddenCatalogs'] == null
          ? const []
          : _hiddenCatalogsFromJson(json['hiddenCatalogs']),
      configurationUrl: json['configurationUrl'] as ApiUrl?,
      configurable: json['configurable'] == null
          ? false
          : _trueOnlyFromJson(json['configurable']),
      adult: json['adult'] == null
          ? false
          : _trueOnlyFromJson(json['adult']),
      configurationRequired: json['configurationRequired'] == null
          ? false
          : _trueOnlyFromJson(json['configurationRequired']),
    );

Map<String, dynamic> _$StremioInstallationToJson(
  StremioInstallation instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'version': instance.version,
  'manifestId': instance.manifestId,
  'types': instance.types,
  'idPrefixes': instance.idPrefixes,
  'resources': _stremioResourcesToJson(instance.resources),
  'catalogs': _stremioCatalogsToJson(instance.catalogs),
  'enabled': instance.enabled,
  'revision': instance.revision,
  'createdAt': instance.createdAt,
  'urlDigest': instance.urlDigest,
  'description': instance.description,
  'logo': instance.logo,
  'position': instance.position,
  'hiddenCatalogs': instance.hiddenCatalogs,
  'configurationUrl': instance.configurationUrl,
  'configurable': instance.configurable,
  'adult': instance.adult,
  'configurationRequired': instance.configurationRequired,
};
