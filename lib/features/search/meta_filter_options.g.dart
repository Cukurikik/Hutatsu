// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'meta_filter_options.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Map<String, dynamic> _$MetaFilterChoiceToJson(MetaFilterChoice instance) =>
    <String, dynamic>{
      'id': instance.id,
      'label': instance.label,
      'on': instance.on,
    };

Map<String, dynamic> _$MetaFilterGroupToJson(MetaFilterGroup instance) =>
    <String, dynamic>{
      'key': instance.key,
      'title': instance.title,
      'multi': instance.multi,
      'choices': instance.choices.map((e) => e.toJson()).toList(),
    };
