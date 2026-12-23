import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY3 siklus40: the AniList access token moves from the plain
/// Hive box to platform secure storage. Migration must never
/// force a logout: a legacy Hive token keeps working, is copied
/// to secure storage first, and only then leaves Hive. If secure
/// storage is unavailable the Hive copy stays for the next launch.
class _FakeSecure implements AniListSecureStorage {
  final Map<String, String> values = {};
  bool failRead = false;
  bool failWrite = false;

  @override
  Future<String?> read({required String key}) async {
    if (failRead) throw StateError('keystore unavailable');
    return values[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
    if (failWrite) throw StateError('keystore unavailable');
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

/// Secure storage whose read captures the value at call time but
/// only delivers it when released: the slow-keystore shape behind
/// the init/save race (review silang 40 probe 1).
class _GatedSecure implements AniListSecureStorage {
  _GatedSecure(this.values);

  final Map<String, String> values;
  Completer<void>? _gate;

  void arm() => _gate = Completer<void>();

  void release() {
    _gate?.complete();
    _gate = null;
  }

  @override
  Future<String?> read({required String key}) async {
    final captured = values[key];
    final gate = _gate;
    if (gate != null) await gate.future;
    return captured;
  }

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}


/// Secure storage whose write applies only when released:
/// the slow-keystore shape behind the enqueue-order probe
/// (review silang 41 jarum 3).
class _WriteGatedSecure implements AniListSecureStorage {
  final Map<String, String> values = {};
  Completer<void>? _gate;
  Completer<void>? _entered;
  Future<void> get entered => _entered!.future;
  void arm() {
    _gate = Completer<void>();
    _entered = Completer<void>();
  }
  void release() {
    _gate?.complete();
    _gate = null;
  }
  @override
  Future<String?> read({required String key}) async => values[key];
  @override
  Future<void> write({required String key, required String value}) async {
    final gate = _gate;
    if (gate != null) {
      if (!(_entered?.isCompleted ?? true)) _entered!.complete();
      await gate.future;
    }
    values[key] = value;
  }
  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late _FakeSecure secure;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('anilist_migration');
    Hive.init(dir.path);
    secure = _FakeSecure();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Box box() => Hive.box(AniListStore.boxName);

  test('legacy Hive token migrates to secure storage, session intact',
      () async {
    await AniListStore.init(secureStorage: secure);
    await box().put('accessToken', 'legacy-token');
    await box().put('expiresAt', 0);

    await AniListStore.init(secureStorage: secure);

    final store = AniListStore(secureStorage: secure);
    expect(store.token, 'legacy-token');
    expect(store.hasValidToken, isTrue);
    expect(secure.values.values, contains('legacy-token'));
    expect(box().get('accessToken'), isNull,
        reason: 'plain Hive copy must be gone after migration');
  });

  test('secure token wins and stale Hive copy is removed', () async {
    await AniListStore.init(secureStorage: secure);
    final store = AniListStore(secureStorage: secure);
    await store.saveSession(token: 'secure-token', expiresAt: 0);
    await box().put('accessToken', 'stale-token');

    await AniListStore.init(secureStorage: secure);

    expect(AniListStore(secureStorage: secure).token, 'secure-token');
    expect(box().get('accessToken'), isNull);
  });

  test('saveSession writes secure storage only, never Hive', () async {
    await AniListStore.init(secureStorage: secure);
    final store = AniListStore(secureStorage: secure);
    await store.saveSession(token: 'fresh-token', expiresAt: 123);

    expect(store.token, 'fresh-token');
    expect(secure.values.values, contains('fresh-token'));
    expect(box().get('accessToken'), isNull);
    expect(box().get('expiresAt'), 123);
  });

  test('secure storage failure keeps legacy session, retries later',
      () async {
    await AniListStore.init(secureStorage: secure);
    await box().put('accessToken', 'legacy-token');
    secure.failRead = true;
    secure.failWrite = true;

    await AniListStore.init(secureStorage: secure);

    expect(AniListStore(secureStorage: secure).token, 'legacy-token',
        reason: 'no forced logout when the keystore is down');
    expect(box().get('accessToken'), 'legacy-token',
        reason: 'Hive copy kept until migration can succeed');
  });

  test('clearSession removes token from secure storage and Hive', () async {
    await AniListStore.init(secureStorage: secure);
    final store = AniListStore(secureStorage: secure);
    await store.saveSession(token: 'gone-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(7), name: 'owner');

    await store.clearSession();

    expect(store.token, isNull);
    expect(secure.values.values, isNot(contains('gone-token')));
    expect(box().get('accessToken'), isNull);

    await AniListStore.init(secureStorage: secure);
    expect(AniListStore(secureStorage: secure).token, isNull,
        reason: 'cleared token must not resurrect on next launch');
  });

  test('export/import relay round-trips through secure storage', () async {
    await AniListStore.init(secureStorage: secure);
    final store = AniListStore(secureStorage: secure);
    await store.saveSession(token: 'relay-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(9), name: 'owner');

    final exported = store.exportSession();
    expect(exported?['accessToken'], 'relay-token');

    await store.clearSession();
    await store.importSession(exported!);

    expect(store.token, 'relay-token');
    expect(secure.values.values, contains('relay-token'));
    expect(box().get('accessToken'), isNull);
  });

  test('slow init read does not overwrite a newer saveSession', () async {
    await AniListStore.init(secureStorage: secure);
    final store = AniListStore(secureStorage: secure);
    await store.saveSession(token: 'old-token', expiresAt: 0);

    final gated = _GatedSecure(secure.values)..arm();
    final initFuture = AniListStore.init(secureStorage: gated);
    await store.saveSession(token: 'new-token', expiresAt: 0);
    gated.release();
    await initFuture;

    expect(store.token, 'new-token',
        reason: 'stale init read must not revert the session cache');
    expect(secure.values.values, contains('new-token'));
    await AniListStore.init(secureStorage: secure);
    expect(store.token, 'new-token');
  });

  test('slow init migration does not overwrite a newer saveSession',
      () async {
    await AniListStore.init(secureStorage: secure);
    await box().put('accessToken', 'legacy-token');
    final store = AniListStore(secureStorage: secure);

    final gated = _GatedSecure(secure.values)..arm();
    final initFuture = AniListStore.init(secureStorage: gated);
    await store.saveSession(token: 'new-token', expiresAt: 0);
    gated.release();
    await initFuture;

    expect(store.token, 'new-token');
    expect(secure.values.values, contains('new-token'));
    expect(secure.values.values, isNot(contains('legacy-token')),
        reason: 'migration must not write the stale legacy token back');
    expect(box().get('accessToken'), isNull);
  });

  test('clearSession during slow init is not resurrected', () async {
    await AniListStore.init(secureStorage: secure);
    final store = AniListStore(secureStorage: secure);
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(7), name: 'owner');

    final gated = _GatedSecure(secure.values)..arm();
    final initFuture = AniListStore.init(secureStorage: gated);
    await store.clearSession();
    gated.release();
    await initFuture;

    expect(store.token, isNull);
    expect(secure.values.values, isNot(contains('old-token')));
  });

  test('secure read failure hides stale viewer, recovers next launch',
      () async {
    await AniListStore.init(secureStorage: secure);
    final store = AniListStore(secureStorage: secure);
    await store.saveSession(token: 'kept-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(7), name: 'owner');
    expect(box().get('accessToken'), isNull,
        reason: 'precondition: token already migrated out of Hive');

    secure.failRead = true;
    await AniListStore.init(secureStorage: secure);

    expect(store.token, isNull);
    expect(store.hasValidToken, isFalse);
    expect(store.viewerId, isNull,
        reason: 'no token, no signed-in viewer shown');
    expect(store.viewerName, isNull);

    secure.failRead = false;
    await AniListStore.init(secureStorage: secure);
    expect(store.token, 'kept-token',
        reason: 'transient keystore failure must not destroy the session');
    expect(store.viewerName, 'owner');
  });
  test('siklus42 save/clear enqueue synchronously, last call wins',
      () async {
    // Review silang 41 jarum 3: a save that awaited before
    // enqueueing could write its stale token after a clear
    // finished, resurrecting the session next launch. The
    // enqueue must happen synchronously at call time, so
    // unawaited save-then-clear ends cleared and
    // clear-then-save ends saved, even with a gated write.
    final gated = _WriteGatedSecure();
    await AniListStore.init(secureStorage: gated);
    final store = AniListStore(secureStorage: gated);

    gated.arm();
    final save = store.saveSession(token: 'stale-token', expiresAt: 0);
    final clear = store.clearSession();
    gated.release();
    await Future.wait([save, clear]);
    expect(gated.values, isEmpty,
        reason: 'clear enqueued after save must win on disk');
    expect(store.token, isNull);

    gated.arm();
    final clear2 = store.clearSession();
    final save2 = store.saveSession(token: 'fresh-token', expiresAt: 0);
    gated.release();
    await Future.wait([clear2, save2]);
    expect(gated.values.values, contains('fresh-token'));
    expect(store.token, 'fresh-token');
  });

  test('siklus43 save-clear-save enqueue order, last wins', () async {
    // Review silang 42 jarum 4: three-step unawaited order.
    final gated = _WriteGatedSecure();
    await AniListStore.init(secureStorage: gated);
    final store = AniListStore(secureStorage: gated);
    gated.arm();
    final a = store.saveSession(token: 'token-a', expiresAt: 0);
    final b = store.clearSession();
    final c = store.saveSession(token: 'token-c', expiresAt: 0);
    gated.release();
    await Future.wait([a, b, c]);
    expect(gated.values.values, contains('token-c'));
    expect(store.token, 'token-c');
  });

  test('siklus43 migration write in flight vs newer save', () async {
    // Review silang 42 jarum 4: the migration write itself
    // (not just the init read) is gated; a save landing
    // while it is in flight must own cache and disk after.
    await AniListStore.init(secureStorage: secure);
    await box().put('accessToken', 'legacy-token');
    final gated = _WriteGatedSecure();
    final store = AniListStore(secureStorage: gated);
    gated.arm();
    final initFuture = AniListStore.init(secureStorage: gated);
    await gated.entered;
    final save = store.saveSession(token: 'new-token', expiresAt: 0);
    gated.release();
    await Future.wait([initFuture, save]);
    expect(store.token, 'new-token',
        reason: 'stale migration must not revert the cache');
    expect(gated.values.values, contains('new-token'));
    expect(box().get('accessToken'), isNull);
  });

  test('siklus44 migration write in flight vs clear', () async {
    // Review silang 43 jarum 3: symmetric with the save
    // case - a clear landing while the migration write
    // is in flight must not resurrect the legacy token
    // in cache or on disk after.
    await AniListStore.init(secureStorage: secure);
    await box().put('accessToken', 'legacy-token');
    final gated = _WriteGatedSecure();
    final store = AniListStore(secureStorage: gated);
    gated.arm();
    final initFuture = AniListStore.init(secureStorage: gated);
    await gated.entered;
    final clear = store.clearSession();
    gated.release();
    await Future.wait([initFuture, clear]);
    expect(store.token, isNull,
        reason: 'stale migration must not resurrect after clear');
    expect(gated.values.values, isNot(contains('legacy-token')));
    expect(box().get('accessToken'), isNull);
  });

  test('siklus45 migration vs clear then save, double clear', () async {
    // Review silang 44 jarum 4: a clear landing while
    // the migration write is in flight, then a fresh
    // save after the clear - the generation guard must
    // not kill the legitimate save, and the legacy
    // token must stay gone.
    await AniListStore.init(secureStorage: secure);
    await box().put('accessToken', 'legacy-token');
    final gated = _WriteGatedSecure();
    final store = AniListStore(secureStorage: gated);
    gated.arm();
    final initFuture = AniListStore.init(secureStorage: gated);
    await gated.entered;
    final clear = store.clearSession();
    final save = store.saveSession(token: 'fresh-token', expiresAt: 0);
    gated.release();
    await Future.wait([initFuture, clear, save]);
    expect(store.token, 'fresh-token',
        reason: 'save after clear must survive the migration');
    expect(gated.values.values, contains('fresh-token'));
    expect(gated.values.values, isNot(contains('legacy-token')));
    expect(box().get('accessToken'), isNull);

    // Double clear: idempotent, nothing resurrects.
    await store.clearSession();
    await store.clearSession();
    expect(store.token, isNull);
    expect(gated.values, isEmpty);
    await AniListStore.init(secureStorage: gated);
    expect(store.token, isNull);
  });
}
