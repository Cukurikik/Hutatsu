import 'package:flutter/cupertino.dart';

import '../platform/platform_info.dart';

/// One action in an [IosContextMenu].
class IosContextAction {
  const IosContextAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool destructive;
}

/// Native iOS long-press context menu (UX22): press-and-hold lifts
/// a preview of [child] with [actions] under it, the way stock iOS
/// apps behave, instead of the Material long-press the rest of the
/// app uses.
///
/// iOS only. On every other platform [child] is returned untouched,
/// so the caller's existing tap/long-press behaviour (InkWell etc.)
/// is preserved exactly. On iOS the caller must not also attach a
/// long-press handler to [child]: the context menu owns the
/// press-and-hold gesture, and two owners would fight. Actions are
/// capped so a menu can never grow past what iOS renders well, and
/// an empty action list degrades to the plain child everywhere.
class IosContextMenu extends StatelessWidget {
  const IosContextMenu({
    super.key,
    required this.child,
    required this.actions,
    this.platform,
  });

  final Widget child;
  final List<IosContextAction> actions;

  /// Test seam; production reads the running OS.
  final PlatformInfo? platform;

  static const int maxActions = 6;

  @override
  Widget build(BuildContext context) {
    final isIos = (platform ?? PlatformInfo.system()).isIos;
    if (!isIos || actions.isEmpty) return child;
    return CupertinoContextMenu(
      actions: [
        for (final action in actions.take(maxActions))
          CupertinoContextMenuAction(
            isDestructiveAction: action.destructive,
            trailingIcon: action.icon,
            onPressed: () {
              Navigator.of(context).pop();
              action.onPressed();
            },
            child: Text(action.label),
          ),
      ],
      child: child,
    );
  }
}
