import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

User _user() => User(
      id: 'user-1',
      appMetadata: const {},
      userMetadata: const {'name': 'Andi'},
      aud: 'authenticated',
      email: 'a@x.com',
      createdAt: '2026-12-19T00:00:00Z',
    );

void main() {
  group('jarum114 auth_user avatar_path cast mentah', () {
    test('avatar_path bukan-String jadi null, nama sah utuh', () {
      for (final bad in [123, true, {'p': 'x'}, ['x']]) {
        final u = AuthUser.fromSupabase(_user(), {'avatar_path': bad});
        expect(u.avatarPath, isNull);
        expect(u.name, 'Andi');
      }
    });

    test('avatar_path sah utuh, spasi tepi di-trim, kosong/spasi null', () {
      expect(
        AuthUser.fromSupabase(_user(), {'avatar_path': 'avatars/a.png'})
            .avatarPath,
        'avatars/a.png',
      );
      expect(
        AuthUser.fromSupabase(_user(), {'avatar_path': '  avatars/a.png  '})
            .avatarPath,
        'avatars/a.png',
      );
      expect(
        AuthUser.fromSupabase(_user(), {'avatar_path': '   '}).avatarPath,
        isNull,
      );
      expect(
        AuthUser.fromSupabase(_user(), {'avatar_path': ''}).avatarPath,
        isNull,
      );
      expect(AuthUser.fromSupabase(_user(), null).avatarPath, isNull);
      expect(AuthUser.fromSupabase(_user(), const {}).avatarPath, isNull);
    });
  });
}
