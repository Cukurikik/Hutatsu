// S124 jarum124: redeemEmailToken menerima token sebelum
// issuedAt (now < issuedAt lolos ok) — token masa depan /
// jam miring fail-open. Redeem hanya dalam jendela
// [issuedAt, expiresAt); sebelum issuedAt malformed
// (error publik generik sama), tepat issuedAt sah utuh.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/email_auth/email_auth_policy.dart';

void main() {
  test('jarum124: token belum terbit ditolak fail-closed', () {
    final issued = DateTime.utc(2026, 12, 23, 12);
    final hash = 'a' * 64;
    final token = EmailActionToken(
      tokenHash: hash,
      purpose: EmailAuthPurpose.resetPassword,
      addressKey: 'u@example.com',
      issuedAt: issued,
      expiresAt: issued.add(const Duration(minutes: 30)),
    );
    EmailRedemption at(DateTime now) => redeemEmailToken(
          token: token,
          presentedHash: hash,
          purpose: EmailAuthPurpose.resetPassword,
          addressKey: 'u@example.com',
          now: now,
        );
    expect(at(issued.subtract(const Duration(seconds: 1))),
        EmailRedemption.malformed);
    expect(at(issued.subtract(const Duration(days: 365))),
        EmailRedemption.malformed);
    expect(at(issued), EmailRedemption.ok);
    expect(at(issued.add(const Duration(minutes: 5))), EmailRedemption.ok);
    expect(at(issued.add(const Duration(minutes: 30))),
        EmailRedemption.expired);
  });
}
