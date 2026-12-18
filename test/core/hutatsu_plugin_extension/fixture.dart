import 'dart:convert';

import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

// Fixture buatan sendiri, domain .example, nol situs/konten nyata.
/// SHA-256 persis dari [fixtureArtifactBytes] — gate/registry
/// memverifikasi byte sendiri, fixture harus byte-nyata.
const String fixtureSha =
    'dcd22167f3ab965bf7a07fd2dd6a6dda553357bc1810049d35cd223026cb20a5';

List<int> get fixtureArtifactBytes => utf8.encode('fixture-artifact');

Map<String, Object?> manifestJson({
  String id = 'contoh-film',
  String siteId = 'contoh-film',
  String host = 'film.example',
  bool nsfw = false,
  List<String> capabilities = const <String>[
    'catalog',
    'search',
    'detail',
    'episodes',
    'sources',
    'subtitles',
  ],
  List<String> embedHosts = const <String>['embed.example'],
}) {
  return <String, Object?>{
    'schemaVersion': 1,
    'kind': 'extension',
    'id': id,
    'name': 'Contoh Film',
    'author': 'Pembuat Contoh',
    'version': '1.2.3',
    'minAppVersion': '2.0.0',
    'site': <String, Object?>{
      'siteId': siteId,
      'baseUrls': <String>['https://$host/'],
      'embedHosts': embedHosts,
      'language': 'id',
      'category': 'film',
      'mechanism': 'embed',
      'subtitleMode': 'softsubUi',
    },
    'capabilities': capabilities,
    'entryUrl': 'https://plugins.example/$id/entry.json',
    'artifactUrl': 'https://plugins.example/$id/artifact.zip',
    'sha256': fixtureSha,
    'nsfw': nsfw,
  };
}

String manifestText({
  String id = 'contoh-film',
  String siteId = 'contoh-film',
  String host = 'film.example',
  bool nsfw = false,
  List<String> capabilities = const <String>[
    'catalog',
    'search',
    'detail',
    'episodes',
    'sources',
    'subtitles',
  ],
  List<String> embedHosts = const <String>['embed.example'],
}) =>
    jsonEncode(manifestJson(
      id: id,
      siteId: siteId,
      host: host,
      nsfw: nsfw,
      capabilities: capabilities,
      embedHosts: embedHosts,
    ));

HutatsuExtPluginManifest manifest({
  String id = 'contoh-film',
  String siteId = 'contoh-film',
  String host = 'film.example',
  bool nsfw = false,
  List<String> capabilities = const <String>[
    'catalog',
    'search',
    'detail',
    'episodes',
    'sources',
    'subtitles',
  ],
  List<String> embedHosts = const <String>['embed.example'],
}) =>
    parseHutatsuExtPluginManifest(manifestText(
      id: id,
      siteId: siteId,
      host: host,
      nsfw: nsfw,
      capabilities: capabilities,
      embedHosts: embedHosts,
    ));

HutatsuExtPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool adultToggleEnabled = false,
  String appVersion = '2.3.7',
}) =>
    HutatsuExtPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      incognito: incognito,
      adultToggleEnabled: adultToggleEnabled,
      appVersion: appVersion,
    );

HutatsuExtPluginConsent consent(
  HutatsuExtPluginManifest m, {
  bool sensitive = true,
  bool sideloadWarning = false,
  bool hashAck = false,
}) =>
    HutatsuExtPluginConsent.forManifest(
      m,
      sensitiveCapabilitiesApproved: sensitive,
      sideloadWarningAcknowledged: sideloadWarning,
      artifactHashAcknowledged: hashAck,
    );
