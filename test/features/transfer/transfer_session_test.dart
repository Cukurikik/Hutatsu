import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_session.dart';

TransferSnapshot _emptyCurrent(String targetProfileId) => const TransferSnapshot(
  profile: {'id': 'default', 'name': 'Home'},
  profiles: [
    {'id': 'default', 'name': 'Home'},
  ],
  profilesKey: 'profiles:local',
);

List<int> _payload(String transferId, {String title = 'Moved Show'}) =>
    utf8.encode(
      jsonEncode(
        buildTransferPayload(
          snapshot: TransferSnapshot(
            profile: const {'id': 'prof-b', 'name': 'Bee'},
            myList: [
              {'sourceId': 's', 'id': '1', 'title': title},
            ],
          ),
          transferId: transferId,
          createdAtMs: 1,
        ),
      ),
    );

void main() {
  test('HP→TV push: full sealed session commits on host', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    final committed = <TransferMergePlan>[];
    String? hostSas;
    String? guestSas;
    final hostFuture = host.run(
      direction: TransferDirection.pushToHost,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async {
        hostSas = sas;
        return true;
      },
      providePayload: (id) => _payload(id, title: 'From TV'),
      decidePreview: (payload, planFor) async =>
          planFor('default', false),
      commit: (plan) async {
        committed.add(plan);
        return true;
      },
      currentSnapshot: _emptyCurrent,
    );
    final guestResult = await TransferGuest.run(
      qr: host.qr,
      direction: TransferDirection.pushToHost,
      deviceName: 'Phone',
      confirmSas: (sas, peer, direction) async {
        guestSas = sas;
        return true;
      },
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    final hostResult = await hostFuture;
    expect(hostSas, isNotNull);
    expect(hostSas, guestSas);
    expect(committed.single.preview.newRows, 1);
    expect(hostResult.preview.newRows, 1);
    expect(guestResult.preview.newRows, 1);
    expect(guestResult.planHash, hostResult.planHash);
  });

  test('TV→HP export: guest requests, host sends, guest commits', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    final committed = <TransferMergePlan>[];
    final hostFuture = host.run(
      direction: TransferDirection.exportToGuest,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id, title: 'TV Library'),
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    final guestResult = await TransferGuest.run(
      qr: host.qr,
      direction: TransferDirection.exportToGuest,
      deviceName: 'Phone',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async =>
          planFor('default', false),
      commit: (plan) async {
        committed.add(plan);
        return true;
      },
      currentSnapshot: _emptyCurrent,
    );
    final hostResult = await hostFuture;
    expect(committed.single.preview.newRows, 1);
    expect(guestResult.direction, TransferDirection.exportToGuest);
    expect(hostResult.preview.newRows, 1);
  });

  test('B11 SAS rejection aborts before payload, secret burned', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    var payloadProvided = false;
    var committed = false;
    final hostFuture = host.run(
      direction: TransferDirection.pushToHost,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async => false,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => planFor('default', false),
      commit: (plan) async {
        committed = true;
        return true;
      },
      currentSnapshot: _emptyCurrent,
    );
    final guestFuture = TransferGuest.run(
      qr: host.qr,
      direction: TransferDirection.pushToHost,
      deviceName: 'Phone',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) {
        payloadProvided = true;
        return _payload(id);
      },
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    final hostExpectation = expectLater(
      hostFuture,
      throwsA(isA<TransferException>()),
    );
    final guestExpectation = expectLater(
      guestFuture,
      throwsA(isA<TransferException>()),
    );
    await hostExpectation;
    await guestExpectation;
    expect(payloadProvided, isFalse);
    expect(committed, isFalse);
  });

  test('H1 preview rejection commits nothing', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    var committed = false;
    final hostFuture = host.run(
      direction: TransferDirection.pushToHost,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async {
        committed = true;
        return true;
      },
      currentSnapshot: _emptyCurrent,
    );
    final guestFuture = TransferGuest.run(
      qr: host.qr,
      direction: TransferDirection.pushToHost,
      deviceName: 'Phone',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    final hostExpectation = expectLater(
      hostFuture,
      throwsA(isA<TransferException>()),
    );
    final guestExpectation = expectLater(
      guestFuture,
      throwsA(isA<TransferException>()),
    );
    await hostExpectation;
    await guestExpectation;
    expect(committed, isFalse);
  });

  test('A2/A6 wrong (companion-style) secret proof is refused', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    final hostFuture = host.run(
      direction: TransferDirection.pushToHost,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => planFor('default', false),
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    final wrongQr = TransferQr(
      address: host.qr.address,
      port: host.qr.port,
      secret: 'f' * 64,
    );
    await expectLater(
      TransferGuest.run(
        qr: wrongQr,
        direction: TransferDirection.pushToHost,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => _payload(id),
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: _emptyCurrent,
      ),
      throwsA(isA<TransferException>()),
    );
    // The unauthenticated attempt did not burn the QR (M6): the
    // legitimate guest still completes the same session.
    final guestResult = await TransferGuest.run(
      qr: host.qr,
      direction: TransferDirection.pushToHost,
      deviceName: 'Phone',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    await hostFuture;
    expect(guestResult.preview.newRows, 1);
  });

  test('direction mismatch is refused before payload', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    final hostFuture = host.run(
      direction: TransferDirection.pushToHost,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    await expectLater(
      TransferGuest.run(
        qr: host.qr,
        direction: TransferDirection.exportToGuest,
        deviceName: 'Phone',
        confirmSas: (sas, peer, direction) async => true,
        providePayload: (id) => _payload(id),
        decidePreview: (payload, planFor) async => null,
        commit: (plan) async => true,
        currentSnapshot: _emptyCurrent,
      ),
      throwsA(
        isA<TransferException>().having(
          (e) => e.code,
          'code',
          'direction_mismatch',
        ),
      ),
    );
    // That connection was dropped without burning the QR; cancel
    // ends the host wait.
    host.cancel();
    await expectLater(hostFuture, throwsA(isA<TransferException>()));
  });

  test('B8 old protocol version hello is refused (no downgrade)', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    final hostFuture = host.run(
      direction: TransferDirection.pushToHost,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: (id) => _payload(id),
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    final socket = await Socket.connect(host.qr.address, host.qr.port);
    final lines = <String>[];
    final sub = socket.listen((data) => lines.add(utf8.decode(data)));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    socket.add(
      utf8.encode(
        '${jsonEncode({'t': 'hello', 'v': 0, 'guestKey': '04${'1' * 128}', 'guestNonce': 'a' * 64, 'direction': 'push', 'proof': 'x'})}\n',
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    host.cancel();
    await expectLater(hostFuture, throwsA(isA<TransferException>()));
    await sub.cancel();
    socket.destroy();
    expect(lines.join().contains('Moved Show'), isFalse);
  });

  test('large payload chunks over loopback with progress', () async {
    final host = await TransferHost.start(addressOverride: '127.0.0.1');
    final progress = <int>[];
    List<int> bigPayload(String id) => utf8.encode(
      jsonEncode(
        buildTransferPayload(
          snapshot: TransferSnapshot(
            profile: const {'id': 'prof-b', 'name': 'Bee'},
            myList: [
              for (var i = 0; i < 3000; i++)
                {
                  'sourceId': 's',
                  'id': '$i',
                  'title': 'Show number $i with a reasonably long title',
                },
            ],
          ),
          transferId: id,
          createdAtMs: 1,
        ),
      ),
    );
    final hostFuture = host.run(
      direction: TransferDirection.pushToHost,
      deviceName: 'TV',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: bigPayload,
      decidePreview: (payload, planFor) async => planFor('default', false),
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
      onProgress: (done, total) => progress.add(done),
    );
    final guestResult = await TransferGuest.run(
      qr: host.qr,
      direction: TransferDirection.pushToHost,
      deviceName: 'Phone',
      confirmSas: (sas, peer, direction) async => true,
      providePayload: bigPayload,
      decidePreview: (payload, planFor) async => null,
      commit: (plan) async => true,
      currentSnapshot: _emptyCurrent,
    );
    await hostFuture;
    expect(guestResult.preview.newRows, 3000);
    expect(progress.length, greaterThan(1));
  });
}
