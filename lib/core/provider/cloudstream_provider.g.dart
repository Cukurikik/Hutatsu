// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'cloudstream_provider.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Map<String, dynamic> _$CsPluginMetaToJson(CsPluginMeta instance) =>
    <String, dynamic>{
      'internalName': instance.internalName,
      'name': instance.name,
      'url': instance.url,
      'version': instance.version,
      'language': instance.language,
      'tvTypes': instance.tvTypes,
      'iconUrl': instance.iconUrl,
      // Ronde 52: persisted by hand (excluded from codegen) so a declared
      // integrity hash survives catalog persistence. Malformed persists
      // as '' (which parses back as malformed) instead of being laundered
      // into absent by a null value (R52 review MEDIUM-2).
      'integrityHash': instance.integrityHash.malformed
          ? ''
          : instance.integrityHash.value,
    };
