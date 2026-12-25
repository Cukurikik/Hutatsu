import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/privacy/account_data.dart';

AccountDataGateContext _ctx({
  bool identityLoaded = true,
  bool incognito = false,
}) => AccountDataGateContext(
  signedIn: true,
  identityLoaded: identityLoaded,
  incognito: incognito,
  needsReconnect: false,
  mfaChallengePending: false,
  accountId: 'user-1',
  email: 'user@example.com',
);

void main() {
  test('account data gate has no kids leg siklus156', () {
    final gate = File('lib/core/privacy/account_data.dart').readAsStringSync();
    final caller =
        File('lib/features/auth/account_data_actions.dart').readAsStringSync();
    expect(gate.contains('isKids'), isFalse);
    expect(gate.contains('kidsProfile'), isFalse);
    expect(caller.contains('isKids'), isFalse);
    expect(evaluateAccountDataGate(_ctx()), isNull);
    expect(
      evaluateAccountDataGate(_ctx(incognito: true)),
      AccountDataBlock.incognito,
    );
    expect(
      evaluateAccountDataGate(_ctx(identityLoaded: false)),
      AccountDataBlock.identityNotLoaded,
    );
  });
}
