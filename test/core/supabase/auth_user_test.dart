import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('displayName prefers name, falls back to email', () {
    expect(const AuthUser(id: EntityId('1'), name: 'Krishna', email: 'k@x.com').displayName, 'Krishna');
    expect(const AuthUser(id: EntityId('1'), name: '', email: 'k@x.com').displayName, 'k@x.com');
  });
}
