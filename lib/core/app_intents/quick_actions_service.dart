import 'dart:async';

import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:quick_actions/quick_actions.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_en.dart';
import '../locale/locale_controller.dart';
import 'app_intent_link.dart';

/// Home-screen quick actions (Android App Shortcuts / iOS Quick
/// Actions) via the official `quick_actions` plugin, pinned exact.
///
/// The shortcut set is deliberately tiny and generic: Continue
/// Watching and Search, reusing the ronde-73 [AppIntentLink]
/// allowlist. A shortcut names no title, source, URL, or query, so
/// nothing about what the user watched can leak onto the home
/// screen, and a forged/unknown action type resolves to null.
///
/// Gate (fail-closed, mirroring the Spotlight index): shortcuts are
/// only published for a loaded, non-Kids identity with incognito
/// off on a supported phone platform. Kids, incognito, an unloaded
/// identity, or an unsupported platform clears any shortcuts a
/// previous profile/account left behind. The tap handler re-reads
/// the gate live, so a tap racing the clear still cannot open
/// Continue under Kids/incognito; the destination screens keep
/// their own gates unchanged.
enum HutatsuQuickAction {
  continueWatching('hutatsu.continue'),
  search('hutatsu.search');

  const HutatsuQuickAction(this.type);

  /// Stable plugin action type; never carries user data.
  final String type;

  /// The allowlisted intent this shortcut opens.
  AppIntentLink get intent => switch (this) {
    HutatsuQuickAction.continueWatching => const ContinueIntentLink(),
    HutatsuQuickAction.search => const SearchIntentLink(null),
  };

  static HutatsuQuickAction? fromType(String type) {
    for (final action in values) {
      if (action.type == type) return action;
    }
    return null;
  }
}

/// Live privacy/platform gate snapshot, read at publish and tap time.
final class QuickActionsGate {
  const QuickActionsGate({
    required this.supported,
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
  });

  /// Android/iOS phone only; tvOS and desktop have no quick actions.
  final bool supported;
  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  bool get allowsShortcuts =>
      supported && identityLoaded && !isKids && !incognito;
}

/// Localized generic titles, supplied by the host from app l10n.
/// Never a watched title.
final class QuickActionsLabels {
  const QuickActionsLabels({
    required this.continueWatching,
    required this.search,
  });

  final String continueWatching;
  final String search;

  factory QuickActionsLabels.current() {
    try {
      final locale =
          LocaleController.locale ??
          WidgetsBinding.instance.platformDispatcher.locale;
      return QuickActionsLabels.fromL10n(lookupAppLocalizations(locale));
    } catch (_) {
      return QuickActionsLabels.fromL10n(AppLocalizationsEn());
    }
  }

  factory QuickActionsLabels.fromL10n(AppLocalizations l10n) =>
      QuickActionsLabels(
        continueWatching: l10n.continueWatching,
        search: l10n.search,
      );

  String titleFor(HutatsuQuickAction action) => switch (action) {
    HutatsuQuickAction.continueWatching => continueWatching,
    HutatsuQuickAction.search => search,
  };
}

/// Plugin seam so tests never touch a platform channel.
abstract interface class QuickActionsAdapter {
  Future<void> initialize(void Function(String type) onAction);
  Future<void> setShortcutItems(List<ShortcutItem> items);
  Future<void> clearShortcutItems();
}

final class PluginQuickActionsAdapter implements QuickActionsAdapter {
  const PluginQuickActionsAdapter([this._plugin = const QuickActions()]);

  final QuickActions _plugin;

  @override
  Future<void> initialize(void Function(String type) onAction) =>
      _plugin.initialize(onAction);

  @override
  Future<void> setShortcutItems(List<ShortcutItem> items) =>
      _plugin.setShortcutItems(items);

  @override
  Future<void> clearShortcutItems() => _plugin.clearShortcutItems();
}

final class QuickActionsService {
  QuickActionsService({
    required QuickActionsGate Function() gate,
    required QuickActionsLabels Function() labels,
    required void Function(AppIntentLink intent) onIntent,
    QuickActionsAdapter adapter = const PluginQuickActionsAdapter(),
  }) : _gate = gate,
       _labels = labels,
       _onIntent = onIntent,
       _adapter = adapter;

  final QuickActionsGate Function() _gate;
  final QuickActionsLabels Function() _labels;
  final void Function(AppIntentLink intent) _onIntent;
  final QuickActionsAdapter _adapter;

  bool _initialized = false;
  String? _publishedSignature;

  /// Bumped on identity transition so a sync started under the old
  /// identity cannot republish after the clear.
  int _generation = 0;

  /// Longest title published to the launcher; l10n strings are far
  /// shorter, this only bounds a corrupt/hostile label source.
  static const int maxTitleLength = 60;

  static String? sanitizeTitle(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return null;
    return cleaned.length <= maxTitleLength
        ? cleaned
        : cleaned.substring(0, maxTitleLength).trimRight();
  }

  /// Items for the current gate/labels; empty when gated out or a
  /// label is unusable (fail-closed: publish nothing, not a blank).
  List<ShortcutItem> plannedItems() {
    if (!_gate().allowsShortcuts) return const [];
    final labels = _labels();
    final items = <ShortcutItem>[];
    for (final action in HutatsuQuickAction.values) {
      final title = sanitizeTitle(labels.titleFor(action));
      if (title == null) return const [];
      items.add(ShortcutItem(type: action.type, localizedTitle: title));
    }
    return items;
  }

  /// Registers the tap handler once, then publishes/clears to match
  /// the live gate. Safe to call on every identity/profile change;
  /// an unchanged set is not republished. Plugin errors are
  /// swallowed and forget the signature so the next sync retries —
  /// a launcher shortcut must never break boot.
  Future<void> sync() async {
    final generation = _generation;
    try {
      if (!_initialized) {
        await _adapter.initialize(_onActionType);
        _initialized = true;
      }
      if (generation != _generation) return;
      final items = plannedItems();
      final signature = items
          .map((item) => '${item.type}\u0000${item.localizedTitle}')
          .join('\u0001');
      if (signature == _publishedSignature) return;
      if (items.isEmpty) {
        await _adapter.clearShortcutItems();
      } else {
        await _adapter.setShortcutItems(items);
      }
      if (generation == _generation) _publishedSignature = signature;
    } catch (_) {
      _publishedSignature = null;
    }
  }

  /// Identity transition: drop the previous identity's shortcuts
  /// first, then republish under the new gate.
  Future<void> clearAndSync() async {
    _generation++;
    _publishedSignature = null;
    try {
      await _adapter.clearShortcutItems();
    } catch (_) {
      // Best effort; sync() below re-clears when gated out.
    }
    await sync();
  }

  void _onActionType(String type) {
    final action = HutatsuQuickAction.fromType(type);
    if (action == null) return;
    // Re-gate at tap time: the published set may predate a profile
    // switch to Kids or incognito being turned on.
    if (!_gate().allowsShortcuts) return;
    _onIntent(action.intent);
  }
}
