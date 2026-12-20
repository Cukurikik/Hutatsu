import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class SupabaseService {
  SupabaseClient get client => Supabase.instance.client;

  /// True when [client] can be dereferenced at all. Boot may
  /// continue local-only after a Supabase init timeout/failure, and
  /// every auth path reached in that state must degrade instead of
  /// throwing on the uninitialized singleton. Probing the getter
  /// (instead of the package singleton directly) keeps test doubles
  /// that override [client] reporting ready.
  bool get isClientReady {
    try {
      client;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The signed-in user's id, or null when signed out OR when Supabase isn't
  /// initialized yet (e.g. its boot init timed out on a dead network). Either
  /// way the stores treat it as local-only — never crashes on an uninitialized
  /// client (`Supabase.instance` asserts when init never ran).
  UserId? currentUserId() {
    try {
      return UserId.fromNullable(client.auth.currentUser?.id);
    } catch (_) {
      return null;
    }
  }

  /// Public URL for an avatar Storage object path (bucket public-read).
  ImageUrl avatarUrl(String path) =>
      ImageUrl(client.storage.from('avatars').getPublicUrl(path));
}
