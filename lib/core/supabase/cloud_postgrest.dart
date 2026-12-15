import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestClient, PostgrestQueryBuilder;

import '../environment.dart';
import 'supabase_service.dart';

/// Sends app cloud-data table access to the VPS using a Supabase access token.
///
/// R61: sign-in moved to the owner's Supabase project, whose tokens the
/// previous backend's VPS does not trust. Until a sync server for this
/// sign-in is configured explicitly (--dart-define=VPS_SYNC_URL=...),
/// [syncAvailable] is false and every call fails immediately with an honest
/// message instead of looping 401s that look like a broken login. The sync
/// feature itself is unchanged and reactivates with that override.
class CloudPostgrest {
  CloudPostgrest(
    this._service, {
    PostgrestClient? vpsClient,
    String? Function()? accessToken,
    bool syncAvailable = Environment.cloudSyncAvailable,
  }) : _vpsClient = vpsClient,
       _accessToken = accessToken,
       _syncAvailable = syncAvailable;

  final SupabaseService _service;
  final PostgrestClient? _vpsClient;
  final String? Function()? _accessToken;
  final bool _syncAvailable;

  PostgrestQueryBuilder from(String table) {
    final vpsClient = _vpsClient;
    if (vpsClient == null) {
      throw StateError('VPS cloud backend is not configured');
    }
    if (!_syncAvailable) {
      throw StateError(
        'Cloud sync is unavailable until a sync server that trusts this '
        'sign-in is configured',
      );
    }
    final token =
        (_accessToken ??
                () => _service.client.auth.currentSession?.accessToken)()
            ?.trim();
    if (token == null || token.isEmpty) {
      throw StateError('A signed-in session is required for cloud sync');
    }
    return vpsClient.setAuth(token).from(table);
  }
}
