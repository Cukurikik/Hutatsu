import 'package:flutter/material.dart';

import '../di/injector.dart';
import '../network/network_status.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/viewer_profile.dart';
import 'mode_indicator.dart';

/// Live UX19 mode chips for the top corner of every screen.
///
/// Rebuilds whenever any mode input changes — identity load, profile
/// switch (including an isKids flip on the active profile), incognito
/// toggle, or a proven online/offline change — so switching to Kids
/// or incognito, or losing the connection, is reflected immediately
/// on whatever screen is open, and clearing the mode removes the
/// chip just as immediately.
///
/// Fail-closed: when the profile store is not registered yet the
/// identity is unproven, so no Kids chip is asserted (see
/// [resolveModeIndicators]); incognito/offline still show because
/// they are device modes with generic labels only.
class ModeIndicatorOverlay extends StatelessWidget {
  const ModeIndicatorOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return AnimatedBuilder(
      animation: Listenable.merge([
        IncognitoMode.notifier,
        NetworkStatus.online,
        if (store != null) store.identityRevision,
        if (store != null) store.contextRevision,
        if (store != null) store.active,
      ]),
      builder: (context, _) => ModeIndicatorChips(
        kinds: resolveModeIndicators(
          identityLoaded: store?.isLoadedForCurrentUser ?? false,
          isKids: store?.activeProfile.isKids ?? false,
          incognito: IncognitoMode.on,
          online: NetworkStatus.online.value,
        ),
      ),
    );
  }
}
