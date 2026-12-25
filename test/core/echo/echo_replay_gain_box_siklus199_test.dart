import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/echo/echo_library.dart';
import 'package:hutatsu/core/echo/echo_replay_gain.dart';

void main() {
  late Directory dir;
  var incognito = false;
  String? identity = 'user1:default';

  EchoReplayGainStore store() => EchoReplayGainStore(
    currentIdentity: () => identity,
    incognito: () => incognito,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('replay199');
    Hive.init(dir.path);
    incognito = false;
    identity = 'user1:default';
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed echo_library fails closed zero-write', () async {
    final box = await Hive.openBox<int>(EchoLibraryStore.boxName);
    await box.put('other', 7);
    final s = store();
    expect(s.read(), isFalse);
    expect(await s.write(true, identity: 'user1:default'), isFalse);
    expect(await s.write(false, identity: 'user1:default'), isFalse);
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped entry defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(EchoLibraryStore.boxName);
    await box.put(EchoReplayGainStore.keyFor('user1:default'), 'yes');
    final s = store();
    expect(s.read(), isFalse);
    expect(await s.write(true, identity: 'user1:default'), isTrue);
    expect(s.read(), isTrue);
  });

  test('Object echo_library read write', () async {
    await Hive.openBox<Object>(EchoLibraryStore.boxName);
    final s = store();
    expect(await s.write(true, identity: 'user1:default'), isTrue);
    expect(s.read(), isTrue);
    expect(await s.write(false, identity: 'user1:default'), isTrue);
    expect(s.read(), isFalse);
  });

  test('Object? echo_library read write', () async {
    await Hive.openBox<Object?>(EchoLibraryStore.boxName);
    final s = store();
    expect(await s.write(true, identity: 'user1:default'), isTrue);
    expect(s.read(), isTrue);
  });

  test('closed box reopened and gate stays closed', () async {
    final s = store();
    expect(s.read(), isFalse);
    expect(await s.write(true, identity: 'user1:default'), isTrue);
    expect(s.read(), isTrue);
    incognito = true;
    expect(s.read(), isFalse);
    expect(await s.write(false, identity: 'user1:default'), isFalse);
    incognito = false;
    expect(s.read(), isTrue);
    identity = null;
    expect(s.read(), isFalse);
    expect(await s.write(false, identity: 'user1:default'), isFalse);
    identity = 'user1:default';
    expect(s.read(), isTrue);
  });
}
