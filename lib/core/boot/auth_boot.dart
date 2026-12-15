import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/supabase/auth_route.dart';
import 'package:hutatsu/features/auth/auth_connection_screen.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

final authConnectionPhase = ValueNotifier(AuthConnectionPhase.idle);
bool authConnectionVerified = false;
bool hadStoredAuthSession = false;
UserId? expectedAuthUserId;

Future<AuthRouteDecision> selectLaunchAuthRoute() async {
  // Explicit build overrides are for staging and remain authoritative,
  // but URL and key must arrive as a pair: an override URL silently
  // paired with the owner project's key (or the reverse) would fail
  // every sign-in with no visible cause. Fail the build loudly instead.
  if (Environment.hasSupabaseOverride !=
      Environment.hasSupabaseKeyOverride) {
    throw StateError(
      'SUPABASE_URL and SUPABASE_ANON_KEY must be provided together',
    );
  }
  if (Environment.hasSupabaseOverride) {
    return const AuthRouteDecision(AuthRoute.cloud, changed: false);
  }
  return AuthRouteResolver(
    preferences: await SharedPreferences.getInstance(),
  ).resolve();
}

Future<bool> verifyLaunchAuthConnection() async {
  try {
    final client = Supabase.instance.client;
    if (hadStoredAuthSession || client.auth.currentSession != null) {
      if (client.auth.currentSession == null) return false;
      final result = await client.auth.getUser().timeout(
        const Duration(seconds: 5),
      );
      return result.user != null &&
          (!hadStoredAuthSession || result.user!.id == expectedAuthUserId);
    }
    final httpClient = http.Client();
    try {
      final response = await httpClient
          .send(
            http.Request(
                'GET',
                Uri.parse('${AuthRoute.active.url}/auth/v1/health'),
              )
              ..followRedirects = false
              ..headers['apikey'] = AuthRoute.active.anonKey,
          )
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } finally {
      httpClient.close();
    }
  } catch (_) {
    return false;
  }
}

/// True once Supabase.initialize has set up its singleton. Accessing
/// Supabase.instance asserts when init never ran, so probe it via try/catch.
bool supabaseReady() {
  try {
    Supabase.instance;
    return true;
  } catch (_) {
    return false;
  }
}

/// After a boot-time Supabase init failure (dead/slow network), keep retrying in
/// the background. Once it comes up, re-run the auth restore so a logged-in
/// user's login + cloud sync reappear WITHOUT an app restart (AuthCubit only
/// restores once, at boot). Fire-and-forget and bounded — gives up quietly if
/// the network stays down (next launch will try again).
Future<void> retrySupabaseInit() async {
  for (var attempt = 0; attempt < 15; attempt++) {
    await Future.delayed(const Duration(seconds: 15));
    if (supabaseReady()) break; // a prior attempt already set the client
    try {
      await Supabase.initialize(
        url: AuthRoute.active.url,
        publishableKey: AuthRoute.active.anonKey,
        // Same pinned persisted-session key as the boot init above.
        authOptions: FlutterAuthClientOptions(
          detectSessionInUri: !isAppleTv,
          localStorage: SharedPreferencesLocalStorage(
            persistSessionKey: Environment.supabaseSessionStorageKey,
          ),
        ),
      ).timeout(const Duration(seconds: 8));
      break; // initialized
    } catch (_) {
      // still down — try again next loop
    }
  }
  // Client is up now → refresh auth so the UI reflects the restored session.
  // A boot that probed offline also skipped the profile cloud merge — run it
  // now that the network is back.
  if (supabaseReady() && sl.isRegistered<AuthCubit>()) {
    try {
      await sl<AuthCubit>().restore();
    } catch (_) {}
    try {
      if (sl.isRegistered<ViewerProfileStore>()) {
        await sl<ViewerProfileStore>().loadForUser(
          displayName: sl<AuthCubit>().state.displayName,
        );
      }
    } catch (_) {}
  }
}
