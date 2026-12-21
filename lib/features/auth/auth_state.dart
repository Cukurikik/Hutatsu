import 'package:equatable/equatable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../../core/supabase/auth_user.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// Auth view-state. [user] is the app-owned [AuthUser] when authenticated;
/// [avatarUrl] is derived from the `avatar_path` stored in the profile row.
class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.avatarUrl,
    this.busy = false,
    this.error,
    this.needsReconnect = false,
    this.mfaPendingFactorId,
  });

  final AuthStatus status;
  final AuthUser? user;
  final ImageUrl? avatarUrl;
  final bool busy; // an auth action (login/signup/upload) is in flight

  /// We show the user as logged-in (from cache) but the Supabase client has no
  /// live session, so cloud writes silently no-op. The UI surfaces a "reconnect"
  /// prompt; a password re-entry revives the session without logging out (which
  /// would wipe the local library). Distinct from [busy]/[error].
  final bool needsReconnect;

  /// Set while a signed-in session still owes a TOTP code: the
  /// account has a verified factor but this session is only
  /// `aal1`. Until the challenge succeeds the session does not
  /// count as signed in for a fresh login (status stays
  /// unknown, no identity is adopted); for a reconnect of the
  /// already-cached identity the cached user stays visible
  /// with [needsReconnect] set, so the local library is never
  /// wiped by an unfinished challenge. The factor id is not a
  /// secret; the code never enters state.
  final String? mfaPendingFactorId;
  final String? error;

  bool get isLoggedIn => status == AuthStatus.authenticated && user != null;

  /// True only when this state may act as the account: signed
  /// in AND no TOTP challenge outstanding. [isLoggedIn] alone
  /// stays true for the cached identity while a challenge is
  /// pending (so the local library is never wiped), but that
  /// aal1 session must not sync, approve pairing, or revoke
  /// sessions until the code succeeds (AY15).
  bool get hasUsableSession => isLoggedIn && !mfaChallengeRequired;

  /// A TOTP challenge must be completed before this session
  /// is usable. See [mfaPendingFactorId].
  bool get mfaChallengeRequired => mfaPendingFactorId != null;
  String get displayName =>
      user?.name.isNotEmpty == true ? user!.name : (user?.email ?? '');

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? Function()? user,
    String? Function()? avatarUrl,
    bool? busy,
    String? Function()? error,
    bool? needsReconnect,
    String? Function()? mfaPendingFactorId,
  }) => AuthState(
    status: status ?? this.status,
    user: user != null ? user() : this.user,
    avatarUrl: ImageUrl.fromNullable(avatarUrl != null ? avatarUrl() : this.avatarUrl),
    busy: busy ?? this.busy,
    error: error != null ? error() : this.error,
    needsReconnect: needsReconnect ?? this.needsReconnect,
    mfaPendingFactorId: mfaPendingFactorId != null
        ? mfaPendingFactorId()
        : this.mfaPendingFactorId,
  );

  @override
  List<Object?> get props => [
    status,
    user?.id,
    user?.name,
    user?.email,
    avatarUrl,
    busy,
    error,
    needsReconnect,
    mfaPendingFactorId,
  ];
}

/// Whether an auth emission replaces the signed-in identity and
/// therefore needs the full auth-change handling (profile load,
/// library sync, torrent park): a status change OR a user-id
/// change. Authenticated -> authenticated with a different id is
/// a real account switch with no status change — restore()
/// emitting the cached user A and _validate then emitting the
/// session user B, adoptCurrentSession() on TV pairing over an
/// old session, and login() over a previous session all take
/// that shape. Listening on status alone left the old account's
/// profile loaded and its torrent downloads/stream seeding under
/// the new account (ronde 58 re-review ke-3 HIGH 1). Same-id
/// emissions (busy, needsReconnect, name/avatar refresh) are not
/// identity changes and must not churn profile/torrent work.
bool authIdentityChanged(AuthState previous, AuthState current) =>
    previous.status != current.status ||
    previous.user?.id != current.user?.id;

