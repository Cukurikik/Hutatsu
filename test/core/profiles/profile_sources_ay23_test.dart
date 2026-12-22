import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY23: resolver identitas sumber satu pintu verdict bernama,
/// record racun tidak crash, restore menghitung + mengkarantina
/// pemilik asing.
void main() {
  late Directory dir;
  var active = kDefaultProfileId;
  late ProfileSources sources;
  const js = ProfileSources.nsJs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('profile-sources-ay23');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(ProfileSources.boxName);
    active = kDefaultProfileId;
    sources = ProfileSources(activeProfileId: () => active);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('AY23 namespace tak dikenal fail-closed, bukan milik utama',
      () async {
    expect(sources.isVisible('typo-ns', 'r::a'), isFalse);
    final verdict = sources.resolveSource('typo-ns', 'r::a');
    expect(verdict.kind, SourceOwnershipKind.unknownNamespace);
    expect(verdict.visible, isFalse);
    expect(verdict.namespace, 'typo-ns');
    expect(verdict.owners, isEmpty);
  });

  test('AY23 verdict bernama: milik sendiri / profil lain / tak tercatat',
      () async {
    await sources.setUsesPrimary(ProfileId('p2'), false);
    active = ProfileId('p2');
    await sources.addOwner(js, 'r::mine', alreadyOnDevice: false);

    var verdict = sources.resolveSource(js, 'r::mine');
    expect(verdict.kind, SourceOwnershipKind.ownedByEffectiveProfile);
    expect(verdict.visible, isTrue);
    expect(verdict.owners, ['p2']);
    expect(verdict.effectiveProfileId, 'p2');

    active = kDefaultProfileId;
    verdict = sources.resolveSource(js, 'r::mine');
    expect(verdict.kind, SourceOwnershipKind.ownedByOtherProfile);
    expect(verdict.visible, isFalse);
    expect(sources.isVisible(js, 'r::mine'), isFalse);

    verdict = sources.resolveSource(js, 'r::legacy');
    expect(verdict.kind, SourceOwnershipKind.unrecordedDefault);
    expect(verdict.visible, isTrue);
    expect(verdict.owners, [kDefaultProfileId.value]);
  });

  test('AY23 record racun per-entri tidak crash, dibaca tak tercatat',
      () async {
    final box = Hive.box<dynamic>(ProfileSources.boxName);
    await box.put('owners:js', {
      'r::bad': 'garbage',
      'r::mixed': [42, 'p2', null, ''],
      'r::num': 7,
    });
    await box.put('off:js', {
      'r::bad': 'garbage',
      'r::mixed': ['default'],
    });
    // Entri racun = tak tercatat = milik utama, bukan crash.
    expect(sources.isVisible(js, 'r::bad'), isTrue);
    expect(sources.isVisible(js, 'r::num'), isTrue);
    expect(sources.isOff(js, 'r::bad'), isFalse);
    // Id string sah di entri campuran tetap dihormati.
    expect(sources.recordedOwners(js, 'r::mixed'), ['p2']);
    expect(sources.isVisible(js, 'r::mixed'), isFalse);
    expect(sources.isOff(js, 'r::mixed'), isTrue);
  });

  test('AY23 restore hitung + karantina pemilik asing', () async {
    final report = await sources.importLists(
      {
        'version': 1,
        'uses': {'foreign3': false, 'p2': false},
        'owners': {
          'js': {
            'r::a': ['p2', 'foreign1'],
            'r::b': ['foreign1'],
          },
        },
        'off': {
          'js': {
            'r::a': ['foreign2'],
          },
        },
      },
      knownProfileIds: {'default', 'p2'},
    );
    expect(report.foreignProfileIds, {'foreign1', 'foreign2', 'foreign3'});
    expect(report.foreignRecords, 4);
    // Yang dikenal diterapkan, yang asing tidak menghidupkan apa pun.
    expect(sources.recordedOwners(js, 'r::a'), ['p2']);
    expect(sources.recordedOwners(js, 'r::b'), isEmpty);
    expect(sources.isOff(js, 'r::a'), isFalse);
    expect(sources.usesPrimary(ProfileId('p2')), isFalse);
    expect(
      Hive.box<dynamic>(ProfileSources.boxName).containsKey('uses:foreign3'),
      isFalse,
    );
  });

  test('AY23 restore tanpa daftar dikenal tetap union lama', () async {
    final report = await sources.importLists({
      'version': 1,
      'owners': {
        'js': {
          'r::a': ['p9'],
        },
      },
    });
    expect(report.foreignProfileIds, isEmpty);
    expect(sources.recordedOwners(js, 'r::a'), ['p9']);
  });
}
