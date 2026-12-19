import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException;

import '../supabase/supabase_service.dart';
import 'account_data_service.dart';

/// Supabase implementation of [AccountRemote].
///
/// The auth user itself can only be deleted server-side (the admin
/// API needs a service-role key, which must never ship in the app),
/// so deletion goes through the `delete_my_account` RPC: a
/// SECURITY DEFINER function that deletes only `auth.uid()`'s own
/// rows. Its SQL lives in `supabase/migrations/20261219000000_delete_my_account.sql` and must
/// be applied by the owner in the Supabase dashboard; until then
/// [preflightDelete] returns false and the flow aborts before any
/// data is tombstoned.
class SupabaseAccountRemote implements AccountRemote {
  SupabaseAccountRemote(this._sb);

  final SupabaseService _sb;

  @override
  Future<String?> reauthenticate({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _sb.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      return res.user?.id;
    } on AuthException {
      return null;
    } catch (_) {
      // Network/other failure is not a wrong password; surface it
      // as a remote failure instead of blaming the credential.
      throw const AccountDataException(AccountDataError.remoteFailed);
    }
  }

  @override
  Future<bool> preflightDelete() async {
    try {
      final result = await _sb.client.rpc(
        'delete_my_account',
        params: {'p_dry_run': true},
      );
      return result == true;
    } catch (_) {
      // Missing function, missing grant, offline: all mean the
      // deletion cannot be completed, so nothing may start.
      return false;
    }
  }

  @override
  Future<void> deleteProfileData(String userId) async {
    // Avatar objects live under `<uid>/` in the avatars bucket.
    // Best-effort: a storage policy refusal must not block account
    // deletion forever; orphaned objects are named by uid and can
    // be swept server-side.
    try {
      final objects = await _sb.client.storage
          .from('avatars')
          .list(path: userId);
      if (objects.isNotEmpty) {
        await _sb.client.storage.from('avatars').remove([
          for (final object in objects) '$userId/${object.name}',
        ]);
      }
    } catch (_) {}
    await _sb.client.from('profiles').delete().eq('id', userId);
  }

  @override
  Future<void> deleteAuthUser() async {
    final result = await _sb.client.rpc(
      'delete_my_account',
      params: {'p_dry_run': false},
    );
    if (result != true) {
      throw const AccountDataException(AccountDataError.remoteFailed);
    }
  }
}
