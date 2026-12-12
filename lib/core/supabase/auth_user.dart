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
    final name = (profile?['display_name'] as String?) ??
        (u.userMetadata?['name'] as String?) ??
        '';
    return AuthUser(
      id: EntityId(u.id),
      name: name,
      email: u.email ?? '',
      avatarPath: profile?['avatar_path'] as String?,
    );
  }
}
