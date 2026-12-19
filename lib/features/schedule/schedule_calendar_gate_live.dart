import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'schedule_calendar.dart';

/// Reads the live UX12 calendar gate. Fail-closed: when the profile
/// store is not registered yet the identity is unproven, so followed
/// titles stay hidden instead of flashing before the first load.
ScheduleCalendarGate liveScheduleCalendarGate() {
  if (!sl.isRegistered<ViewerProfileStore>()) {
    return const ScheduleCalendarGate();
  }
  final store = sl<ViewerProfileStore>();
  return ScheduleCalendarGate(
    identityLoaded: store.isLoadedForCurrentUser,
    isKids: store.activeProfile.isKids,
    incognito: IncognitoMode.on,
  );
}

/// Rebuilds [builder] whenever the live gate inputs change (identity
/// load, profile switch, incognito flip), so a Kids/incognito switch
/// hides followed titles immediately instead of on the next rebuild.
class ScheduleCalendarGateBuilder extends StatelessWidget {
  const ScheduleCalendarGateBuilder({
    super.key,
    this.gateOverride,
    required this.builder,
  });

  /// Test seam: when set, the live store is never read.
  final ScheduleCalendarGate? gateOverride;
  final Widget Function(BuildContext context, ScheduleCalendarGate gate)
  builder;

  @override
  Widget build(BuildContext context) {
    final override = gateOverride;
    if (override != null) return builder(context, override);
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return AnimatedBuilder(
      animation: Listenable.merge([
        IncognitoMode.notifier,
        if (store != null) store.identityRevision,
        if (store != null) store.contextRevision,
      ]),
      builder: (context, _) => builder(context, liveScheduleCalendarGate()),
    );
  }
}
