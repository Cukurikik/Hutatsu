import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A stand-in for a type an OLD build persisted via a registered adapter
/// (typeId 116). The current build no longer registers it — so reopening a box
/// that still holds one reproduces the tester's crash:
/// `HiveError: Cannot read, unknown typeId`.
class _Legacy {}

class _Id116Adapter extends TypeAdapter<_Legacy> {
  @override
  final EntityNumericId typeId = EntityNumericId(116);
  @override
  _Legacy read(BinaryReader reader) => _Legacy();
  @override
  void write(BinaryWriter writer, _Legacy obj) {}
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safe_box_test');
    Hive.init(dir.path);
    hiveBoxDir = dir.path; // the app sets this in initHiveForApp
    quarantinedBoxes.clear();
  });

  tearDown(() async {
    resetHiveInitForTest();
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  /// Seeds a box on disk with a value only the typeId-116 adapter can read,
  /// then forgets the adapter — leaving the exact corruption the tester hit.
  Future<void> writeUnreadableBox(String name) async {
    if (!Hive.isAdapterRegistered(116)) Hive.registerAdapter(_Id116Adapter());
    final box = await Hive.openBox(name);
    await box.put('k', _Legacy());
    await box.close();
    Hive.resetAdapters(); // current build no longer knows typeId 116
  }

  /// A failed Hive.openBox leaves an orphan errored completer, surfacing as an
  /// unhandled async error — harmless in the app (the top-level zone logs it;
  /// it's a separate future, so it can't fail init or hang the splash), but it
  /// would fail the test. Run the helper in a guarded zone that swallows that
  /// stray error, and resolve the result through our own completer so the test
  /// sees the recovered box, not the orphan.
  Future<Box<dynamic>> openIgnoringOrphanError(String name) {
    final opened = Completer<Box<dynamic>>();
    runZonedGuarded(() async {
      try {
        opened.complete(await openBoxSafely(name));
      } catch (e, s) {
        opened.completeError(e, s); // real failure → surface it, don't time out
      }
    }, (_, _) {}); // swallow ONLY Hive's orphan unhandled error
    return opened.future.timeout(const Duration(seconds: 10));
  }

  test('heals a corrupt box: opens it empty instead of throwing', () async {
    await writeUnreadableBox('legacy');
    final box = await openIgnoringOrphanError('legacy');

    expect(box.isOpen, isTrue);
    expect(box.isEmpty, isTrue); // corrupt data dropped, app still boots
  });

  test('keeps the unreadable bytes instead of deleting them', () async {
    await writeUnreadableBox('legacy');
    final before = File('${dir.path}/legacy.hive').lengthSync();
    expect(before, greaterThan(0));

    await openIgnoringOrphanError('legacy');

    // The whole point: a user's My List is recoverable, not gone.
    final kept = File('${dir.path}/legacy.hive.corrupt');
    expect(kept.existsSync(), isTrue);
    expect(kept.lengthSync(), before);
    expect(quarantinedBoxes, contains('legacy'));
  });

  test('keeps only one .corrupt copy per box', () async {
    await writeUnreadableBox('legacy');
    await openIgnoringOrphanError('legacy');
    await Hive.box('legacy').close();

    await writeUnreadableBox('legacy'); // breaks again
    await openIgnoringOrphanError('legacy');

    final kept = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.corrupt'))
        .toList();
    expect(kept, hasLength(1)); // repeated failures can't fill the disk
  });

  test('falls back to deleting when the file cannot be moved', () async {
    await writeUnreadableBox('legacy');
    hiveBoxDir = null; // e.g. a platform where initHiveForApp never ran

    final box = await openIgnoringOrphanError('legacy');

    expect(box.isOpen, isTrue); // booting still beats keeping the bytes
    expect(box.isEmpty, isTrue);
    expect(File('${dir.path}/legacy.hive.corrupt').existsSync(), isFalse);
  });

  test('leaves a healthy box (and its data) untouched', () async {
    final box = await openBoxSafely<int>('good');
    await box.put('n', 42);
    await box.close();
    final reopened = await openBoxSafely<int>('good');
    expect(reopened.get('n'), 42);
    expect(quarantinedBoxes, isEmpty);
    expect(File('${dir.path}/good.hive.corrupt').existsSync(), isFalse);
  });

  // Emuly 21 Dec (vc23872): boot stopped at 67% "Couldn't start Local
  // storage" after a phone restart and Continue returned to login with
  // guest/onboarding state gone. These pin the storage half of the fix.
  group('initHiveForApp single flight', () {
    test('concurrent and repeat callers share one directory lookup',
        () async {
      var lookups = 0;
      hiveDirResolverForTest = () async {
        lookups++;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return dir.path;
      };
      hiveBoxDir = null;
      await Future.wait([
        initHiveForApp(),
        initHiveForApp(),
        initHiveForApp(),
      ]);
      await initHiveForApp(); // memoized: initDependencies re-entry
      expect(lookups, 1);
      expect(hiveBoxDir, dir.path);
      final box = await openBoxSafely<int>('after_init');
      await box.put('n', 7);
      expect(box.get('n'), 7);
    });

    test('a failed init clears the flight so Retry re-attempts', () async {
      var lookups = 0;
      hiveDirResolverForTest = () async {
        lookups++;
        if (lookups == 1) throw StateError('plugin not ready');
        return dir.path;
      };
      await expectLater(initHiveForApp(), throwsStateError);
      await initHiveForApp();
      expect(lookups, 2);
      expect(hiveBoxDir, dir.path);
    });
  });

  test('concurrent opens of a corrupt box quarantine exactly once',
      () async {
    await writeUnreadableBox('race');
    final before = File('${dir.path}/race.hive').lengthSync();
    final results = await Future.wait([
      openIgnoringOrphanError('race'),
      openIgnoringOrphanError('race'),
    ]);
    expect(results[0].isOpen, isTrue);
    expect(identical(results[0], results[1]), isTrue);
    final kept = File('${dir.path}/race.hive.corrupt');
    expect(kept.existsSync(), isTrue);
    expect(kept.lengthSync(), before);
    // The reopened box is usable and its new writes are not moved aside
    // by a second quarantine from the racing caller.
    await results[0].put('onboarded', true);
    await results[0].close();
    final reopened = await openBoxSafely('race');
    expect(reopened.get('onboarded'), isTrue);
  });

  test('putDurably survives close and reopen', () async {
    final box = await openBoxSafely('durable');
    await putDurably(box, 'onboarded', true);
    await box.close();
    final reopened = await openBoxSafely('durable');
    expect(reopened.get('onboarded'), isTrue);
  });
}
