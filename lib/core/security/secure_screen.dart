import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:hutatsu/core/routing/app_routes.dart';

/// FLAG_SECURE per route (Audit Skills C7).
///
/// Only routes that display credentials, pairing codes, recovery/backup
/// material or profile-lock surfaces are screenshot/recording protected.
/// Ordinary browsing, Detail and the player stay capturable on purpose:
/// blanket FLAG_SECURE would break legitimate screenshots and support
/// reports without protecting anything secret.
///
/// Android is the only platform with a real FLAG_SECURE. On iOS/tvOS and
/// desktop the channel is absent; that is recorded honestly in
/// [SecureScreenObserver.lastApplyFailed] instead of pretending the
/// screen is protected. No blur-overlay substitute is claimed here.
abstract final class SecureScreenPolicy {
  static const Set<String> secureRoutes = {
    AppRoutes.login,
    AppRoutes.loginTv,
    AppRoutes.signup,
    AppRoutes.signupTv,
    AppRoutes.pairTv,
    AppRoutes.tvPair,
    AppRoutes.sendTrackers,
    AppRoutes.companion,
    AppRoutes.backup,
    AppRoutes.profilePicker,
    AppRoutes.viewerProfiles,
    AppRoutes.profileEditor,
    AppRoutes.drmPlayer,
  };

  /// Unknown or unnamed routes (dialogs, cover, shell tabs) are not
  /// secure by name. The PIN gate is a dialog over the profile picker,
  /// whose route underneath is already secure, so the window flag stays
  /// on while it is shown.
  static bool isSecureRoute(String? routeName) =>
      routeName != null && secureRoutes.contains(routeName);
}

typedef SecureScreenApplier = Future<void> Function(bool secure);

Future<void> _channelApplier(bool secure) async {
  await const MethodChannel(
    'hutatsu/secure_screen',
  ).invokeMethod<void>('setSecure', {'secure': secure});
}

/// Tracks the route stack and applies FLAG_SECURE for the top route.
///
/// The flag follows the effective top route: a sensitive route buried
/// under a named player route is not what a screenshot would capture,
/// but an unnamed dialog over a sensitive route keeps the flag on. Apply failures never
/// crash navigation; they set [lastApplyFailed] and the next navigation
/// event retries, so a transient channel failure cannot silently leave
/// a sensitive screen unprotected for the whole session.
class SecureScreenObserver extends NavigatorObserver {
  SecureScreenObserver({SecureScreenApplier? applier})
    : _applier = applier ?? _channelApplier;

  final SecureScreenApplier _applier;
  final List<String?> _stack = [];
  bool? _applied;
  bool _applyInFlight = false;
  bool? _pending;

  /// Last value successfully handed to the platform, null before the
  /// first apply. Informational; features must not gate on it.
  bool? get appliedSecure => _applied;

  /// True when the most recent apply attempt failed (including
  /// MissingPluginException on platforms without FLAG_SECURE).
  bool lastApplyFailed = false;

  /// Effective top route: unnamed routes (PIN dialog, cover) inherit
  /// the named route beneath them, so a dialog over the login/profile
  /// picker never drops FLAG_SECURE while credentials are visible.
  bool get _desired {
    for (final name in _stack.reversed) {
      if (name != null) return SecureScreenPolicy.isSecureRoute(name);
    }
    return false;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route.settings.name);
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _remove(route.settings.name);
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _remove(route.settings.name);
    _sync();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = _stack.lastIndexOf(oldRoute?.settings.name);
    if (index >= 0) {
      _stack[index] = newRoute?.settings.name;
    } else if (newRoute != null) {
      _stack.add(newRoute.settings.name);
    }
    _sync();
  }

  void _remove(String? name) {
    final index = _stack.lastIndexOf(name);
    if (index >= 0) _stack.removeAt(index);
  }

  void _sync() {
    final desired = _desired;
    if (_applyInFlight) {
      _pending = desired;
      return;
    }
    if (_applied == desired && !lastApplyFailed) return;
    _applyInFlight = true;
    unawaited(
      _applier(desired)
          .then((_) {
            _applied = desired;
            lastApplyFailed = false;
          })
          .catchError((Object _) {
            // Fail honest, not fail crash: navigation continues, the
            // failure is visible in lastApplyFailed, and the next
            // navigation event retries the apply.
            lastApplyFailed = true;
          })
          .whenComplete(() {
            _applyInFlight = false;
            final pending = _pending;
            _pending = null;
            if (pending != null && pending != _applied) _sync();
          }),
    );
  }
}
