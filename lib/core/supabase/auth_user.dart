import 'package:json_annotation/json_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;
import 'package:hutatsu/core/types/id_url_types.dart';

part 'auth_user.g.dart';

/// App-owned auth user model — decoupled from the Supabase SDK types so the
/// rest of the app (cubits, cache) never imports `supabase_flutter` directly.
@JsonSerializable()
class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    this.avatarPath,
  });

  final EntityId id;
  final String name;
  final String email;
  final String? avatarPath;

  String get displayName => name.isNotEmpty ? name : email;

  Map<String, dynamic> toJson() => _$AuthUserToJson(this);

  factory AuthUser.fromJson(Map<String, dynamic> json) =>
      _$AuthUserFromJson(json);

  /// Build from a Supabase [User] + its `profiles` row (may be null if the
  /// row hasn't been created/synced yet).
  factory AuthUser.fromSupabase(User u, Map<String, dynamic>? profile) {
    // Provider sign-ins seed user_metadata with different keys
    // (name / full_name / user_name / preferred_username); take
    // the first non-empty one so a provider account never shows
    // a blank display name just because it has no email either.
    String? meta(String key) {
      final value = u.userMetadata?[key];
      return value is String && value.trim().isNotEmpty ? value : null;
    }

    final profileName = profile?['display_name'];
    final name = (profileName is String && profileName.trim().isNotEmpty
            ? profileName
            : null) ??
        meta('name') ??
        meta('full_name') ??
        meta('user_name') ??
        meta('preferred_username') ??
        '';
    // S114 jarum114: avatar_path cast mentah throw pada
    // nilai bukan-String dari baris profiles dan
    // meruntuhkan fromSupabase di jalur sign-in; hanya
    // String ter-trim non-kosong yang lolos (pola
    // display_name/meta di atas), sisanya null.
    final rawAvatar = profile?['avatar_path'];
    final avatarPath = rawAvatar is String && rawAvatar.trim().isNotEmpty
        ? rawAvatar.trim()
        : null;
    return AuthUser(
      id: EntityId(u.id),
      name: name,
      email: u.email ?? '',
      avatarPath: avatarPath,
    );
  }
}
