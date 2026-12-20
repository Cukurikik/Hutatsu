// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/features/companion/companion_wire.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_session.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

Map<String, dynamic> _payloadMap({
  Map<String, dynamic> profile = const {'id': 'prof-b', 'name': 'Bee'},
  Map<String, dynamic> library = const {},
}) => {
  'kind': transferPayloadKind,
  'version': transferPayloadVersion,
  'transferId': 'a' * 64,
  'createdAtMs': 1,
  'profile': profile,
  'library': library,
  'settings': const {},
};

ValidatedTransferPayload _validate(Map<String, dynamic> map) =>
    validateTransferPayload(utf8.encode(jsonEncode(map)));

TransferSnapshot _current({
  String bucketId = '',
  List<Map<String, dynamic>> profiles = const [
    {'id': 'default', 'name': 'Home'},
  ],
  List<Map<String, dynamic>> myList = const [],
}) => TransferSnapshot(
  profile: const {'id': 'default', 'name': 'Home'},
  bucketId: bucketId,
  profiles: profiles,
  profilesKey: 'profiles:local',
  myList: myList,
);

List<int> _payload(String transferId) => utf8.encode(
  jsonEncode(
    buildTransferPayload(
      snapshot: const TransferSnapshot(
        profile: {'id': 'prof-b', 'name': 'Bee'},
        myList: [
          {'sourceId': 's', 'id': '1', 'title': 'Moved Show'},
        ],
      ),
      transferId: transferId,
      createdAtMs: 1,
    ),
  ),
);

TransferSnapshot _emptyCurrent(String target) => _current();

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    await Hive.openBox<Map>('my_list');
    await Hive.openBox<Map>('watch_history');
    await Hive.openBox<Map>('read_history');
    await Hive.openBox<Map>('read_positions');
    await Hive.openBox('list_status');
    await Hive.openBox('viewer_profiles');
    await Hive.openBox('theme_prefs');
    await Hive.openBox('auth_cache');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('HIGH p: identity injection', () {
    test(
      'sourceId/id starting p: rejected in all three collections, '
      'target default cannot inject into kid/guest bucket',
      () {
        final validated = _validate(
          _payloadMap(
            library: {
              'myList': [
                {'sourceId': 'p:kid', 'id': 'x', 'title': 'Inject kid'},
                {
                  'sourceId': 'p:__device_guest__',
                  'id': 'x',
                  'title': 'Inject guest',
                },
                {'sourceId': 's', 'id': 'p:kid::x', 'title': 'Inject via id'},
                {'sourceId': 's', 'id': 'ok', 'title': 'Fine'},
              ],
              'history': [
                {'sourceId': 'p:kid', 'showId': 'x', 'updatedAt': 1},
                {'sourceId': 's', 'showId': 'p:kid::x', 'updatedAt': 1},
              ],
              'readHistory': [
                {'sourceId': 'p:__device_guest__', 'showId': 'x'},
                {'sourceId': 's', 'showId': 'p:kid::x'},
              ],
            },
          ),
        );
        expect(validated.snapshot.myList.length, 1);
        expect(validated.snapshot.history, isEmpty);
        expect(validated.snapshot.readHistory, isEmpty);
        expect(validated.rejected, greaterThanOrEqualTo(7));
        final plan = computeTransferPlan(
          payload: validated,
          current: _current(),
          targetProfileId: 'default',
          applySettings: false,
        );
        expect(plan.writes.map((w) => w.key), ['s::ok']);
        expect(
          plan.writes.any((w) => w.key.startsWith('p:')),
          isFalse,
        );
      },
    );

    test('plan third pass rejects p:/:: identity without validation', () {
      final payload = ValidatedTransferPayload(
        transferId: 'a' * 64,
        profile: const {'id': 'prof-b', 'name': 'Bee'},
        rejected: 0,
        snapshot: const TransferSnapshot(
          profile: {'id': 'prof-b', 'name': 'Bee'},
          myList: [
            {'sourceId': 'p:kid', 'id': 'x', 'title': 'Inject'},
            {'sourceId': 's', 'id': 'a::b', 'title': 'Ambiguous'},
            {'sourceId': 'a::b', 'id': 'x', 'title': 'Ambiguous source'},
          ],
          history: [
            {'sourceId': 'p:__device_guest__', 'showId': 'x'},
          ],
          readHistory: [
            {'sourceId': 's', 'showId': 'p:kid::x'},
          ],
          readPositions: [
            {'key': 'p:kid::s::1', 'pos': 1},
          ],
          listStatus: [
            {'key': 'p:kid::s::1', 'status': 'watching'},
          ],
        ),
      );
      final plan = computeTransferPlan(
        payload: payload,
        current: _current(),
        targetProfileId: 'default',
        applySettings: false,
      );
      expect(plan.writes, isEmpty);
      expect(plan.preview.newRows, 0);
      expect(plan.preview.rejected, 7);
    });

    test(':: in sourceId/id rejected at validation', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 'a::b', 'id': 'x'},
              {'sourceId': 's', 'id': 'a::b'},
              {'sourceId': 's', 'id': 'ok'},
            ],
          },
        ),
      );
      expect(validated.snapshot.myList.length, 1);
      expect(validated.rejected, 2);
    });
  });

  group('MEDIUM kids adult + guest profile', () {
    test('adult rows refused into existing Kids target by default', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'Adult', 'isAdult': true},
              {'sourceId': 's', 'id': '2', 'title': 'Kids ok', 'isAdult': false},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(
          profiles: const [
            {'id': 'default', 'name': 'Home'},
            {'id': 'kid', 'name': 'Kid', 'isKids': true},
          ],
        ),
        targetProfileId: 'kid',
        applySettings: false,
      );
      expect(plan.preview.adultRejected, 1);
      expect(plan.preview.newRows, 1);
      expect(plan.writes.map((w) => w.key), ['p:kid::s::2']);
    });

    test('adult rows refused when creating a Kids sender profile', () {
      final validated = _validate(
        _payloadMap(
          profile: const {'id': 'kid2', 'name': 'Kid Two', 'isKids': true},
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'isAdult': true},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(),
        targetProfileId: 'kid2',
        applySettings: false,
      );
      expect(plan.preview.profileCreated, isTrue);
      expect(plan.preview.adultRejected, 1);
      expect(
        plan.writes.where((w) => w.box == 'my_list'),
        isEmpty,
      );
    });

    test('adult rows still allowed into a non-Kids target', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'isAdult': true},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(),
        targetProfileId: 'default',
        applySettings: false,
      );
      expect(plan.preview.adultRejected, 0);
      expect(plan.preview.newRows, 1);
    });

    test('guest bucket never creates an account profile definition', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'Guest row'},
            ],
          },
        ),
      );
      final plan = computeTransferPlan(
        payload: validated,
        current: _current(bucketId: '__device_guest__'),
        targetProfileId: 'prof-b',
        applySettings: false,
      );
      expect(plan.preview.guestBucket, isTrue);
      expect(plan.preview.profileCreated, isFalse);
      expect(
        plan.writes.where((w) => w.box == 'viewer_profiles'),
        isEmpty,
      );
      expect(plan.writes.map((w) => w.key), [
        'p:__device_guest__::s::1',
      ]);
    });
  });

  group('MEDIUM journal allowlist + shape', () {
    test(
      'rollback refuses non-allowlisted box, no partial rollback',
      () async {
        await Hive.box('auth_cache').put('token', 'keep-me');
        await Hive.box<Map>('my_list').put('s::1', {
          'sourceId': 's',
          'id': '1',
          'title': 'Half-written',
        });
        final journal = await Hive.openBox('transfer_journal');
        await journal.put('pending:${'d' * 64}', [
          {
            'box': 'my_list',
            'key': 's::1',
            'existed': true,
            'value': {'sourceId': 's', 'id': '1', 'title': 'Before'},
          },
          {
            'box': 'auth_cache',
            'key': 'token',
            'existed': false,
            'value': null,
          },
        ]);
        final recovered = await TransferHiveStore().recoverPending();
        expect(recovered, isNull);
        expect(Hive.box('auth_cache').get('token'), 'keep-me');
        // Shape-invalid as a whole: the valid entry is not applied
        // either, and the corrupt entry does not block forever.
        expect(
          Hive.box<Map>('my_list').get('s::1')?['title'],
          'Half-written',
        );
        expect(journal.containsKey('pending:${'d' * 64}'), isFalse);
      },
    );

    test('rollback refuses bad shapes and duplicate entries', () async {
      final journal = await Hive.openBox('transfer_journal');
      final badShapes = <Object?>[
        [
          {'box': 'my_list', 'key': 's::1', 'existed': 'yes'},
        ],
        [
          {'box': 'my_list', 'key': '', 'existed': false},
        ],
        [
          {'box': 'my_list', 'key': 'k' * 2000, 'existed': false},
        ],
        [
          {'box': 'my_list', 'key': 's::1', 'existed': false},
          {'box': 'my_list', 'key': 's::1', 'existed': false},
        ],
        [
          {
            'box': 'privacy_prefs',
            'key': 'incognito',
            'existed': true,
            'value': false,
          },
        ],
      ];
      for (var i = 0; i < badShapes.length; i++) {
        final id = '$i' * 64;
        await journal.put('pending:$id', badShapes[i]);
        expect(
          await TransferHiveStore().recoverPending(),
          isNull,
          reason: 'shape $i',
        );
        expect(journal.containsKey('pending:$id'), isFalse);
      }
    });

    test('crafted plan write to non-allowlisted box refused', () async {
      final plan = TransferMergePlan(
        transferId: 'e' * 64,
        preview: const TransferPreview(
          newRows: 1,
          updatedRows: 0,
          existingRows: 0,
          conflicts: 0,
          rejected: 0,
          settingsChanged: 0,
          profileCreated: false,
          profileConflict: false,
        ),
        writes: const [TransferWrite('auth_cache', 'token', 'pwned')],
        planHash: 'x',
      );
      await expectLater(
        TransferHiveStore().commitPlan(plan),
        throwsA(isA<TransferException>()),
      );
      expect(Hive.box('auth_cache').get('token'), isNull);
    });
  });

  group('LOW journal applied honesty', () {
    TransferMergePlan oneRowPlan() {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'title': 'A'},
            ],
          },
        ),
      );
      return computeTransferPlan(
        payload: validated,
        current: _current(),
        targetProfileId: 'default',
        applySettings: false,
      );
    }

    test(
      'applied-mark failure rolls back, honest error, retry succeeds',
      () async {
        final plan = oneRowPlan();
        final store = TransferHiveStore(
          faultInjector: (step) {
            if (step == plan.writes.length) {
              throw StateError('applied mark failed');
            }
          },
        );
        await expectLater(
          store.commitPlan(plan),
          throwsA(
            isA<TransferException>().having(
              (e) => e.code,
              'code',
              'commit_failed',
            ),
          ),
        );
        expect(Hive.box<Map>('my_list').isEmpty, isTrue);
        expect(await store.alreadyApplied(plan.transferId), isFalse);
        expect(await TransferHiveStore().commitPlan(plan), isTrue);
        expect(Hive.box<Map>('my_list').get('s::1')?['title'], 'A');
      },
    );

    test(
      'cleanup failure after applied mark still reports applied',
      () async {
        final plan = oneRowPlan();
        final store = TransferHiveStore(
          faultInjector: (step) {
            if (step == plan.writes.length + 1) {
              throw StateError('cleanup failed');
            }
          },
        );
        expect(await store.commitPlan(plan), isTrue);
        expect(await store.alreadyApplied(plan.transferId), isTrue);
        // Idempotent: a retry is a no-op, recovery clears pending.
        expect(await TransferHiveStore().commitPlan(plan), isFalse);
        await TransferHiveStore().recoverPending();
        final journal = await Hive.openBox('transfer_journal');
        expect(
          journal.containsKey('pending:${plan.transferId}'),
          isFalse,
        );
      },
    );
  });

  group('LOW ownedKeyed prefix guard', () {
    test('invalid profile id owns nothing (prefix collision)', () async {
      await Hive.box<Map>('read_positions').put('p:a::b::s::1', {
        'pos': 3,
        'total': 9,
      });
      await Hive.box('list_status').put('p:a::b::s::1', 'watching');
      await Hive.box<Map>('my_list').put('p:a::b::s::1', {
        'sourceId': 's',
        'id': '1',
      });
      final snapshot = TransferHiveStore().snapshot(
        profile: const {'id': 'a::b', 'name': 'Bad'},
        dataProfileId: 'a::b',
      );
      expect(snapshot.readPositions, isEmpty);
      expect(snapshot.listStatus, isEmpty);
      expect(snapshot.myList, isEmpty);
    });
  });

  group('LOW safeUrl internal host', () {
    test('internal/localhost cover URLs dropped, public kept', () {
      final validated = _validate(
        _payloadMap(
          library: {
            'myList': [
              {'sourceId': 's', 'id': '1', 'cover': 'http://127.0.0.1/x.jpg'},
              {'sourceId': 's', 'id': '2', 'cover': 'http://localhost/x.jpg'},
              {'sourceId': 's', 'id': '3', 'cover': 'http://192.168.1.9/x'},
              {'sourceId': 's', 'id': '4', 'cover': 'http://10.0.0.5/x'},
              {'sourceId': 's', 'id': '5', 'cover': 'http://172.16.0.5/x'},
              {'sourceId': 's', 'id': '6', 'cover': 'http://[::1]/x'},
              {'sourceId': 's', 'id': '7', 'cover': 'http://tv.local/x'},
              {'sourceId': 's', 'id': '8', 'cover': 'http://169.254.169.254/'},
              {
                'sourceId': 's',
                'id': '9',
                'cover': 'https://cdn.example.com/x.jpg',
              },
            ],
          },
        ),
      );
      final covers = {
        for (final row in validated.snapshot.myList)
          row['id']: row['cover'],
      };
      for (var i = 1; i <= 8; i++) {
        expect(covers['$i'], isNull, reason: 'row $i');
      }
      expect(covers['9'], 'https://cdn.example.com/x.jpg');
    });
  });

  group('LOW sanitize + adopt NaN', () {
    test('sanitizeDeviceName strips surrogates and bidi, rune cap', () {
      expect(sanitizeDeviceName('\uD800abc\uDC00'), 'abc');
      expect(
        sanitizeDeviceName('TV\u061c\u200e\u200f\ufeffevil'),
        'TVevil',
      );
      final capped = sanitizeDeviceName('😀' * 50);
      expect(capped.runes.length, 40);
      expect(
        capped.runes.any((r) => r >= 0xd800 && r <= 0xdfff),
        isFalse,
      );
    });

    test('adopt NaN avatar/accent returns false, never throws', () async {
      final store = ViewerProfileStore();
      expect(
        store.canAdoptTransferredProfile({
          'id': 'prof-nan',
          'name': 'Nan',
          'avatar': double.nan,
        }),
        isFalse,
      );
      expect(
        await store.adoptTransferredProfile({
          'id': 'prof-nan',
          'name': 'Nan',
          'avatar': double.nan,
        }),
        isFalse,
      );
      expect(
        await store.adoptTransferredProfile({
          'id': 'prof-nan',
          'name': 'Nan',
          'accentColor': double.infinity,
        }),
        isFalse,
      );
    });
  });

  group('MEDIUM session disconnect / revalidate / caps', () {
    test(
      'sender disconnect during preview aborts before commit',
      () async {
        final host = await TransferHost.start(addressOverride: '127.0.0.1');
        final previewStarted = Completer<void>();
        final decision = Completer<TransferMergePlan?>();
        var committed = false;
        final hostFuture = host.run(
          direction: TransferDirection.pushToHost,
          deviceName: 'TV',
          confirmSas: (sas, peer, direction) async => true,
          providePayload: _payload,
          decidePreview: (payload, planFor) {
            if (!previewStarted.isCompleted) previewStarted.complete();
            return decision.future;
          },
          commit: (plan) async {
            committed = true;
            return true;
          },
          currentSnapshot: _emptyCurrent,
        );
        final guest = TransferGuestSession();
        final guestFuture = guest.run(
          qr: host.qr,
          direction: TransferDirection.pushToHost,
          deviceName: 'Phone',
          confirmSas: (sas, peer, direction) async => true,
          providePayload: _payload,
          decidePreview: (payload, planFor) async => null,
          commit: (plan) async => true,
          currentSnapshot: _emptyCurrent,
        );
        final guestExpectation = expectLater(
          guestFuture,
          throwsA(isA<TransferException>()),
        );
        await previewStarted.future.timeout(const Duration(seconds: 10));
        guest.cancel();
        await expectLater(
          hostFuture.timeout(const Duration(seconds: 10)),
          throwsA(
            isA<TransferException>().having(
              (e) => e.code,
              'code',
              'disconnected',
            ),
          ),
        );
        expect(committed, isFalse);
        if (!decision.isCompleted) decision.complete(null);
        await guestExpectation;
      },
    );

    test('plan changed under preview forces a fresh preview', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      var current = _current();
      var decideCalls = 0;
      TransferMergePlan? committedPlan;
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: _payload,
        decidePreview: (payload, planFor) async {
          decideCalls++;
          final plan = planFor('default', false);
          if (decideCalls == 1) {
            // State changes after the displayed plan was computed.
            current = _current(
              myList: const [
                {'sourceId': 's', 'id': '1', 'title': 'Local Row'},
              ],
            );
          }
          return plan;
        },
        commit: (plan) async {
          committedPlan = plan;
          return true;
        },
        currentSnapshot: (target) => current,
      );
      final guestResult = await TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: _payload,
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: _emptyCurrent,
      );
      final hostResult = await hostFuture;
      expect(decideCalls, 2);
      expect(committedPlan!.preview.newRows, 0);
      expect(committedPlan!.preview.existingRows, 1);
      expect(hostResult.preview.existingRows, 1);
      expect(guestResult.preview.existingRows, 1);
    });
  });

  group('MEDIUM hostile raw peer caps', () {
    Future<({Socket socket, SealedChannel channel, String transferId})>
    rawGuest(TransferHost host) async {
      final socket = await Socket.connect(host.qr.address, host.qr.port);
      // Host aborting mid-flood resets the connection; that is
      // the expected outcome, not a test failure.
      unawaited(socket.done.catchError((_) => socket));
      final lines = StreamController<Map<String, dynamic>>();
      var buffer = '';
      socket.listen(
        (data) {
          buffer += utf8.decode(data);
          while (buffer.contains('\n')) {
            final index = buffer.indexOf('\n');
            final line = buffer.substring(0, index);
            buffer = buffer.substring(index + 1);
            if (line.isNotEmpty) {
              lines.add(
                Map<String, dynamic>.from(jsonDecode(line) as Map),
              );
            }
          }
        },
        onDone: () {
          if (!lines.isClosed) lines.close();
        },
        onError: (_) {
          if (!lines.isClosed) lines.close();
        },
      );
      final iterator = StreamIterator(lines.stream);
      Future<Map<String, dynamic>> next() async {
        if (!await iterator.moveNext().timeout(
          const Duration(seconds: 10),
        )) {
          throw StateError('host closed');
        }
        return iterator.current;
      }

      final hello = await next();
      final key = CompanionKey.generate();
      final guestNonce = transferRandomHex();
      final transcript = transferTranscript(
        hostKey: hello['hostKey'] as String,
        guestKey: key.publicHex,
        hostNonce: hello['hostNonce'] as String,
        guestNonce: guestNonce,
        direction: TransferDirection.pushToHost,
        transferId: hello['transferId'] as String,
      );
      socket.add(
        utf8.encode(
          '${jsonEncode({'t': 'hello', 'v': transferProtocolVersion, 'guestKey': key.publicHex, 'guestNonce': guestNonce, 'direction': 'push', 'name': 'Raw', 'proof': transferProof(host.qr.secret, label: 'guest', transcript: transcript)})}\n',
        ),
      );
      await next(); // paired
      final keys = TransferSessionKeys.derive(
        sharedHex: key.shared(hello['hostKey'] as String),
        transcript: transcript,
      );
      final channel = SealedChannel(
        transferId: hello['transferId'] as String,
        sendKey: keys.guestToHost,
        receiveKey: keys.hostToGuest,
        sendLabel: 'guest',
        receiveLabel: 'host',
      );
      void sendSealed(String type, List<int> plain) {
        socket.add(
          utf8.encode('${jsonEncode(channel.seal(type, plain))}\n'),
        );
      }

      // Sealed intro first: names no longer ride the plaintext hello.
      sendSealed(
        'intro',
        utf8.encode(jsonEncode({'name': 'Raw'})),
      );
      final intro = await next();
      channel.open(intro);
      sendSealed('confirm', utf8.encode(jsonEncode({'sas': true})));
      final confirm = await next();
      channel.open(confirm);
      return (
        socket: socket,
        channel: channel,
        transferId: hello['transferId'] as String,
      );
    }

    void sendFrame(
      Socket socket,
      SealedChannel channel,
      String type,
      List<int> plain,
    ) {
      socket.add(utf8.encode('${jsonEncode(channel.seal(type, plain))}\n'));
    }

    test('duplicate chunk flood is capped, nothing commits', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      var committed = false;
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: _payload,
        decidePreview: (payload, planFor) async => planFor('default', false),
        commit: (plan) async {
          committed = true;
          return true;
        },
        currentSnapshot: _emptyCurrent,
      );
      final raw = await rawGuest(host);
      // Two-chunk manifest; then chunk 0 forever.
      final payload = List<int>.filled(transferChunkBytes + 10, 65);
      final manifest = TransferManifest.of(raw.transferId, payload);
      sendFrame(
        raw.socket,
        raw.channel,
        'manifest',
        utf8.encode(jsonEncode(manifest.toJson())),
      );
      final chunk0 = Uint8List(4 + transferChunkBytes);
      chunk0.setRange(4, chunk0.length, payload.sublist(0, transferChunkBytes));
      for (var i = 0; i < 40; i++) {
        try {
          sendFrame(raw.socket, raw.channel, 'chunk', chunk0);
        } catch (_) {
          break;
        }
      }
      await expectLater(
        hostFuture.timeout(const Duration(seconds: 15)),
        throwsA(isA<TransferException>()),
      );
      expect(committed, isFalse);
      raw.socket.destroy();
    });

    test('chunk phase total time is capped (slow loris)', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: _payload,
        decidePreview: (payload, planFor) async => planFor('default', false),
        commit: (plan) async => true,
        currentSnapshot: _emptyCurrent,
        chunkPhaseTimeout: const Duration(milliseconds: 400),
      );
      final raw = await rawGuest(host);
      final payload = List<int>.filled(transferChunkBytes + 10, 66);
      final manifest = TransferManifest.of(raw.transferId, payload);
      sendFrame(
        raw.socket,
        raw.channel,
        'manifest',
        utf8.encode(jsonEncode(manifest.toJson())),
      );
      final chunk0 = Uint8List(4 + transferChunkBytes);
      chunk0.setRange(4, chunk0.length, payload.sublist(0, transferChunkBytes));
      sendFrame(raw.socket, raw.channel, 'chunk', chunk0);
      // Then silence: per-chunk timeout is 60s, total cap must bite.
      await expectLater(
        hostFuture.timeout(const Duration(seconds: 15)),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'timeout'),
        ),
      );
      raw.socket.destroy();
    });

    test('frame flood during preview is capped, nothing commits', () async {
      final host = await TransferHost.start(addressOverride: '127.0.0.1');
      final previewStarted = Completer<void>();
      final decision = Completer<TransferMergePlan?>();
      var committed = false;
      final hostFuture = host.run(
        direction: TransferDirection.pushToHost,
        deviceName: 'TV',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: _payload,
        decidePreview: (payload, planFor) {
          if (!previewStarted.isCompleted) previewStarted.complete();
          return decision.future;
        },
        commit: (plan) async {
          committed = true;
          return true;
        },
        currentSnapshot: _emptyCurrent,
      );
      final raw = await rawGuest(host);
      final payload = _payload(raw.transferId);
      final manifest = TransferManifest.of(raw.transferId, payload);
      sendFrame(
        raw.socket,
        raw.channel,
        'manifest',
        utf8.encode(jsonEncode(manifest.toJson())),
      );
      final chunks = splitTransferPayload(payload);
      for (var i = 0; i < chunks.length; i++) {
        final body = Uint8List(4 + chunks[i].length);
        ByteData.sublistView(body).setUint32(0, i);
        body.setRange(4, body.length, chunks[i]);
        sendFrame(raw.socket, raw.channel, 'chunk', body);
      }
      await previewStarted.future.timeout(const Duration(seconds: 10));
      for (var i = 0; i < 200; i++) {
        try {
          sendFrame(
            raw.socket,
            raw.channel,
            'chunk',
            utf8.encode('flood-$i-${'x' * 512}'),
          );
        } catch (_) {
          break;
        }
      }
      await expectLater(
        hostFuture.timeout(const Duration(seconds: 15)),
        throwsA(isA<TransferException>()),
      );
      expect(committed, isFalse);
      if (!decision.isCompleted) decision.complete(null);
      raw.socket.destroy();
    });
  });
}
