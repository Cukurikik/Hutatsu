import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// M1 regression: CloudStream plugins flagged NSFW — by repo
// catalog TvTypes or by the loaded source's own types — must be
// enumerable so the detail transparency section can filter
// them while the 18+ toggle is off.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cs-nsfw-ids');
    Hive.init(dir.path);
    await CloudStreamManager.init();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Map<String, dynamic> api(
    String name,
    String plugin, {
    List<String> types = const ['Movie'],
  }) => {
    'name': name,
    'lang': 'en',
    'hasMainPage': true,
    'types': types,
    'sourcePlugin': plugin,
    'mainUrl': 'https://$name.example',
  };

  test('catalog-flagged and type-flagged NSFW sources are listed', () async {
    final box = Hive.box(CloudStreamManager.boxName);
    await box.put('repos', [
      {
        'url': 'https://repo.example/plugins.json',
        'name': 'Repo',
        'files': ['AdultPlug@1', 'CleanPlug@1'],
        'catalog': [
          {
            'internalName': 'AdultPlug',
            'name': 'AdultPlug',
            'url': 'https://repo.example/AdultPlug.cs3',
            'version': 1,
            'tvTypes': ['NSFW'],
          },
          {
            'internalName': 'CleanPlug',
            'name': 'CleanPlug',
            'url': 'https://repo.example/CleanPlug.cs3',
            'version': 1,
            'tvTypes': ['Movie'],
          },
        ],
      },
    ]);
    final cs = CloudStreamManager();
    await cs.loadInstalled();
    cs.rebuildFromForTest([
      api('AdultSource', 'AdultPlug@1'),
      api('CleanSource', 'CleanPlug@1'),
      api('TypedAdult', 'Typed@1', types: const ['NSFW']),
    ]);
    final ids = cs.nsfwSourceIds();
    expect(ids, contains(SourceId('cs:AdultSource')));
    expect(ids, contains(SourceId('cs:TypedAdult')));
    expect(ids, isNot(contains(SourceId('cs:CleanSource'))));
  });
  // Fixer-2 M-2: the catalog flag must be seen even when the
  // repo belongs to another profile than the plugin's owner,
  // and when a second repo flags a same-internalName plugin.
  test('repo of profile A flags plugin owned by profile B, '
      'types empty', () async {
    await ProfileSources.init();
    final profiles = ProfileSources(activeProfileId: () => 'profileB');
    await profiles.setUsesPrimary(const ProfileId('profileA'), false);
    await profiles.setUsesPrimary(const ProfileId('profileB'), false);
    const repoUrl = 'https://repo.example/plugins.json';
    await profiles.addOwner(
      ProfileSources.nsCsRepo,
      repoUrl,
      alreadyOnDevice: false,
      forProfile: const ProfileId('profileA'),
    );
    await profiles.addOwner(
      ProfileSources.nsCs,
      'AdultPlug',
      alreadyOnDevice: false,
      forProfile: const ProfileId('profileB'),
    );
    final box = Hive.box(CloudStreamManager.boxName);
    await box.put('repos', [
      {
        'url': repoUrl,
        'name': 'Repo',
        'files': ['AdultPlug@1'],
        'catalog': [
          {
            'internalName': 'AdultPlug',
            'name': 'AdultPlug',
            'url': 'https://repo.example/AdultPlug.cs3',
            'version': 1,
            'tvTypes': ['NSFW'],
          },
        ],
      },
    ]);
    final cs = CloudStreamManager(profiles: profiles);
    await cs.loadInstalled();
    cs.rebuildFromForTest([
      api('AdultSource', 'AdultPlug@1', types: const []),
    ]);
    expect(cs.nsfwSourceIds(), contains(SourceId('cs:AdultSource')));
  });

  test('second repo flagging same internalName is seen; '
      'tagged clean copy from first repo is not flagged', () async {
    String tag(String url) {
      final s = url.toLowerCase();
      var h = 0;
      for (var i = 0; i < s.length; i++) {
        h = (31 * h + s.codeUnitAt(i)) & 0xFFFFFFFF;
      }
      return h.toRadixString(16);
    }

    const repo1 = 'https://one.example/plugins.json';
    const repo2 = 'https://two.example/plugins.json';
    Map<String, dynamic> repo(String url, List<String> tvTypes) => {
      'url': url,
      'name': url,
      'files': ['Plug@1'],
      'catalog': [
        {
          'internalName': 'Plug',
          'name': 'Plug',
          'url': 'https://x.example/Plug.cs3',
          'version': 1,
          'tvTypes': tvTypes,
        },
      ],
    };
    final box = Hive.box(CloudStreamManager.boxName);
    await box.put('repos', [
      repo(repo1, const ['Movie']),
      repo(repo2, const ['NSFW']),
    ]);
    final cs = CloudStreamManager();
    await cs.loadInstalled();
    cs.rebuildFromForTest([
      api('CleanCopy', 'Plug@1@${tag(repo1)}', types: const []),
      api('AdultCopy', 'Plug@1@${tag(repo2)}', types: const []),
      api('LegacyCopy', 'Plug@1', types: const []),
    ]);
    final ids = cs.nsfwSourceIds();
    expect(ids, contains(SourceId('cs:AdultCopy')));
    // Legacy un-tagged cannot be told apart by repo: fail-closed.
    expect(ids, contains(SourceId('cs:LegacyCopy')));
    expect(ids, isNot(contains(SourceId('cs:CleanCopy'))));
  });

  // Fixer-3 MED-1: a tagged file whose tag matches no repo on
  // the device (repo removed then re-added under a different
  // URL spelling, so the re-added repo's tag differs from the
  // file's; or the `@legacy` tag) must not skip every catalog:
  // like a legacy file, any repo flagging its internalName
  // flags it. A tagged copy of a present clean repo stays
  // unflagged even though another repo flags the same name.
  test('tagged-unmatched and @legacy copies are flagged by any '
      'repo; tagged clean copy is not', () async {
    String tag(String url) {
      final s = url.toLowerCase();
      var h = 0;
      for (var i = 0; i < s.length; i++) {
        h = (31 * h + s.codeUnitAt(i)) & 0xFFFFFFFF;
      }
      return h.toRadixString(16);
    }

    const cleanRepo = 'https://one.example/plugins.json';
    // Re-added under a different spelling than the one the
    // orphan file was installed from.
    const readdedRepo = 'https://two.example/plugins.json/';
    const removedRepo = 'https://two.example/plugins.json';
    Map<String, dynamic> repo(String url, List<String> tvTypes) => {
      'url': url,
      'name': url,
      'files': ['Plug@1'],
      'catalog': [
        {
          'internalName': 'Plug',
          'name': 'Plug',
          'url': 'https://x.example/Plug.cs3',
          'version': 1,
          'tvTypes': tvTypes,
        },
      ],
    };
    final box = Hive.box(CloudStreamManager.boxName);
    await box.put('repos', [
      repo(cleanRepo, const ['Movie']),
      repo(readdedRepo, const ['NSFW']),
    ]);
    final cs = CloudStreamManager();
    await cs.loadInstalled();
    cs.rebuildFromForTest([
      api('CleanCopy', 'Plug@1@${tag(cleanRepo)}', types: const []),
      api('AdultCopy', 'Plug@1@${tag(readdedRepo)}', types: const []),
      // Installed from the repo before it was removed/re-spelled:
      // its tag names no repo now on the device.
      api('OrphanCopy', 'Plug@1@${tag(removedRepo)}', types: const []),
      api('LegacyTagCopy', 'Plug@1@legacy', types: const []),
    ]);
    final ids = cs.nsfwSourceIds();
    expect(ids, contains(SourceId('cs:AdultCopy')));
    expect(ids, contains(SourceId('cs:OrphanCopy')));
    expect(ids, contains(SourceId('cs:LegacyTagCopy')));
    expect(ids, isNot(contains(SourceId('cs:CleanCopy'))));
  });
}
