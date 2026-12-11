import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Per-profile sources. The files are installed once; these pin who sees and
/// owns each one, and that the file is only removed when nobody has it.
void main() {
  late Directory dir;
  var active = kDefaultProfileId;
  late ProfileSources sources;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('profile-sources');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(ProfileSources.boxName);
    await Hive.openBox<Map>(ProviderRegistry.boxName);
    active = kDefaultProfileId;
    sources = ProfileSources(activeProfileId: () => active);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  const js = ProfileSources.nsJs;

  test('a source nobody claimed belongs to the default profile', () {
    expect(sources.isVisible(js, 'r::a'), isTrue);
    active = ProfileId('p2');
    // p2 uses primary by default, so it reads the default's list.
    expect(sources.usesPrimary(ProfileId('p2')), isTrue);
    expect(sources.isVisible(js, 'r::a'), isTrue);
    expect(sources.isLocked, isTrue);
  });

  test('a profile with its own list sees only what it owns', () async {
    await sources.setUsesPrimary(ProfileId('p2'), false);
    active = ProfileId('p2');
    expect(sources.isLocked, isFalse);
    expect(sources.isVisible(js, 'r::a'), isFalse, reason: 'not copied yet');
    await sources.addOwner(js, 'r::new', alreadyOnDevice: false);
    expect(sources.isVisible(js, 'r::new'), isTrue);
    active = kDefaultProfileId;
    expect(
      sources.isVisible(js, 'r::new'),
      isFalse,
      reason: 'the main profile must not see what p2 installed',
    );
  });

  test('removing only takes it off the profile; the file goes with the last '
      'owner', () async {
    await sources.setUsesPrimary(ProfileId('p2'), false);
    active = ProfileId('p2');
    await sources.addOwner(
      js,
      'r::shared',
      alreadyOnDevice: true,
    ); // default + p2
    expect(sources.owners(js, 'r::shared'), unorderedEquals(['default', 'p2']));

    expect(await sources.removeOwner(js, 'r::shared'), isFalse);
    active = kDefaultProfileId;
    expect(sources.isVisible(js, 'r::shared'), isTrue, reason: 'kept');

    expect(await sources.removeOwner(js, 'r::shared'), isTrue);
  });

  test('a source stays loaded while any owner has it switched on', () async {
    await sources.setUsesPrimary(ProfileId('p2'), false);
    await sources.addOwner(js, 'r::a', alreadyOnDevice: true);
    active = ProfileId('p2');
    await sources.addOwner(js, 'r::a', alreadyOnDevice: true);
    await sources.setOff(js, 'r::a', true); // p2 turns it off
    expect(sources.isOff(js, 'r::a'), isTrue);
    expect(sources.anyOn(js, 'r::a'), isTrue, reason: 'default still has it');
    active = kDefaultProfileId;
    expect(sources.isOff(js, 'r::a'), isFalse);
    await sources.setOff(js, 'r::a', true);
    expect(sources.anyOn(js, 'r::a'), isFalse);
  });

  test('leaving the primary list starts empty, and is not a copy', () async {
    await sources.setUsesPrimary(ProfileId('p2'), false);
    active = ProfileId('p2');
    expect(sources.isVisible(js, 'r::a'), isFalse);
    expect(sources.isLocked, isFalse);
    // Nothing the profile does reaches the main profile.
    await sources.addOwner(js, 'r::mine', alreadyOnDevice: false);
    active = kDefaultProfileId;
    expect(sources.isVisible(js, 'r::a'), isTrue);
    expect(sources.isVisible(js, 'r::mine'), isFalse);
  });

  test('a deleted profile stops owning anything', () async {
    await sources.setUsesPrimary(ProfileId('p2'), false);
    active = ProfileId('p2');
    await sources.addOwner(js, 'r::only-p2', alreadyOnDevice: false);
    await sources.forgetProfile(ProfileId('p2'));
    expect(sources.owners(js, 'r::only-p2'), ['default']);
    expect(sources.usesPrimary(ProfileId('p2')), isTrue);
  });

  test(
    'the notice can be closed, and comes back when the switch is flipped',
    () async {
      active = ProfileId('p2'); // on primary
      expect(sources.bannerDismissed, isFalse);
      await sources.dismissBanner();
      expect(sources.bannerDismissed, isTrue);
      // It is per profile.
      active = ProfileId('p3');
      expect(sources.bannerDismissed, isFalse);
      active = ProfileId('p2');
      // Off, then on again: the notice returns.
      await sources.setUsesPrimary(ProfileId('p2'), false);
      await sources.setUsesPrimary(ProfileId('p2'), true);
      expect(sources.bannerDismissed, isFalse);
    },
  );

  group('registry', () {
    ProviderRegistry registry() => ProviderRegistry(
      downloader: _NoopFetcher(),
      manager: _NoopLoader(),
      profiles: sources,
    );

    test('another profile installing leaves the main list alone', () async {
      await sources.setUsesPrimary(ProfileId('p2'), false);
      final r = registry();
      active = ProfileId('p2');
      await r.install(sourceId: SourceId('a'), fileUrl: DownloadUrl('u'), repoUrl: RepoUrl('repo'));
      expect(r.getAll().map((e) => e.name), ['a']);
      active = kDefaultProfileId;
      expect(r.getAll(), isEmpty);
      expect(r.getAllInstalled().map((e) => e.name), ['a']);
    });

    test('uninstall by one profile keeps the file for the other', () async {
      await sources.setUsesPrimary(ProfileId('p2'), false);
      final r = registry();
      await r.install(sourceId: SourceId('a'), fileUrl: DownloadUrl('u'), repoUrl: RepoUrl('repo')); // default
      active = ProfileId('p2');
      await r.install(sourceId: SourceId('a'), fileUrl: DownloadUrl('u'), repoUrl: RepoUrl('repo')); // p2 too
      await r.uninstall('repo::a'); // p2 leaves
      expect(r.getAllInstalled(), hasLength(1));
      active = kDefaultProfileId;
      expect(r.getAll(), hasLength(1));
      await r.uninstall('repo::a'); // last owner
      expect(r.getAllInstalled(), isEmpty);
    });

    test(
      'switching a source off in one profile leaves it on in the other',
      () async {
        await sources.setUsesPrimary(ProfileId('p2'), false);
        final r = registry();
        await r.install(sourceId: SourceId('a'), fileUrl: DownloadUrl('u'), repoUrl: RepoUrl('repo'));
        active = ProfileId('p2');
        await r.install(sourceId: SourceId('a'), fileUrl: DownloadUrl('u'), repoUrl: RepoUrl('repo'));
        await r.setEnabled('repo::a', false);
        expect(r.getAll().single.enabled, isFalse);
        active = kDefaultProfileId;
        expect(r.getAll().single.enabled, isTrue);
        expect(
          r.getAllInstalled().single.enabled,
          isTrue,
          reason: 'still loaded for the main profile',
        );
      },
    );
  });
}

class _NoopFetcher implements ProviderJsFetcher {
  @override
  Future<CachedProvider> fetch({
    required String name,
    required WebUrl url,
    bool force = false,
  }) async => CachedProvider(
    name: name,
    jsCode: '',
    url: WebUrl(url),
    fetchedAt: DateTime.now(),
  );
  @override
  Future<void> remove(String name) async {}
}

class _NoopLoader implements ProviderRuntimeLoader {
  @override
  JsProvider? get(EntityId id) => null;
  @override
  Future<void> load({
    required SourceId sourceId,
    required String jsSource,
    RepoUrl originRepoUrl = const RepoUrl(''),
    String displayName = '',
  }) async {}
  @override
  void setSettings(SourceId sourceId, Map<String, dynamic> settings) {}
  @override
  void remove(EntityId id) {}
}
