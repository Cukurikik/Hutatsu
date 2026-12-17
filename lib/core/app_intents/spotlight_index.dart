import 'dart:async';

import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_en.dart';
import '../locale/locale_controller.dart';

import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../privacy/adult_genre.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Spotlight indexing of the active profile's library (ronde 73).
///
/// Spotlight results are readable by anyone holding the unlocked
/// phone and survive outside the app, so this surface is stricter
/// than the library screen itself:
///
/// * Adult/NSFW items NEVER enter the index — not behind the NSFW
///   toggles, not for an adult profile. An item is out when the
///   catalogue marks it adult, when any genre names adult content
///   ([isAdultGenreName], the ronde 71/72 shared rule, compounds
///   included), when its source (or the catalogue it was saved
///   from) is an NSFW source, or when its title / alternative
///   (English) title itself carries an adult marker — the ronde 71
///   lesson that a clean-looking copy can hide an adult alias.
/// * A Kids profile only indexes proven-safe items: genres must be
///   present (an item with no genre data is unproven, not safe)
///   and every genre clean, on top of all the rules above.
/// * Incognito, an identity that has not finished loading for the
///   current account, the user's Spotlight opt-out, or a non-iOS
///   platform empties the index instead of filling it. Profile
///   switch / logout / account transition clears first, then
///   rebuilds under the new identity only (see the injector
///   wiring); a generation counter stops a stale rebuild from
///   resurrecting the previous identity's items after a clear.
/// * Items carry no cover URL (covers can need Referer headers and
///   would leak the source host to the system index), no source
///   name, and no progress — title, clean keywords, and a generic
///   localized description only. The tap target is the existing
///   `hutatsu://open?…` share link, re-gated at open time.
class SpotlightGate {
  const SpotlightGate({
    this.supported = false,
    this.incognito = false,
    this.identityLoaded = false,
    this.optedIn = true,
    this.isKids = false,
    this.nsfwSourceIds = const {},
  });

  /// iOS phone/tablet only (not tvOS, not Android/desktop).
  final bool supported;

  /// Incognito on: nothing is indexed, existing index is cleared.
  final bool incognito;

  /// The profile store has loaded for the CURRENT account. Before
  /// that (boot, mid account-switch) the library bucket on disk may
  /// still belong to the previous identity, so indexing is refused
  /// and the old index cleared. A local/guest identity counts as
  /// loaded once its own load finished; its items come only from
  /// its isolated bucket, never the signed-in account's.
  final bool identityLoaded;

  /// User opt-out in Privacy settings (default on).
  final bool optedIn;

  /// Active profile is a Kids profile: proven-safe items only.
  final bool isKids;

  /// Source ids flagged NSFW in their repo manifest.
  final Set<SourceId> nsfwSourceIds;

  bool get mayIndex => supported && !incognito && identityLoaded && optedIn;
}

/// One Spotlight entry, ready for the native bridge.
class SpotlightItem {
  const SpotlightItem({
    required this.id,
    required this.title,
    required this.keywords,
    required this.description,
  });

  /// `hutatsu://open?…` deep link; also the unique identifier.
  final String id;
  final String title;
  final List<String> keywords;
  final String description;

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'keywords': keywords,
    'description': description,
  };
}

/// Hard cap so a huge library cannot flood the system index; the
/// most recently saved items win.
const int spotlightMaxItems = 200;

/// Whether [item] may enter the Spotlight index under [gate].
bool spotlightItemAllowed(MediaItem item, SpotlightGate gate) {
  if (!gate.mayIndex) return false;
  if (item.title.trim().isEmpty) return false;
  if (item.sourceId.isEmpty || item.url.isEmpty) return false;
  if (item.isAdult) return false;
  if (gate.nsfwSourceIds.contains(item.sourceId)) return false;
  final savedFrom = item.savedFrom;
  if (savedFrom != null &&
      savedFrom.isNotEmpty &&
      gate.nsfwSourceIds.contains(SourceId(savedFrom))) {
    return false;
  }
  // Adult marker in any genre, compounds included (ronde 71 rule).
  if (item.genres.any(isAdultGenreName)) return false;
  // The title Spotlight would print, and its alternative title,
  // must not themselves carry an adult marker. This deliberately
  // also drops innocent-but-marked titles ("Sex Education"):
  // fail-closed on a surface outside the app.
  if (isAdultGenreName(item.title)) return false;
  final english = item.englishTitle;
  if (english != null && english.isNotEmpty && isAdultGenreName(english)) {
    return false;
  }
  // Kids: proven-safe only. No genre data means unproven, and
  // Ecchi — a non-adult genre for adults (see adult_genre.dart) —
  // is still not proven-safe for a Kids profile (ronde 72 rule).
  if (gate.isKids) {
    if (item.genres.isEmpty) return false;
    bool ecchi(String v) => v.toLowerCase().contains('ecchi');
    if (item.genres.any(ecchi) || ecchi(item.title)) return false;
    if (english != null && ecchi(english)) return false;
  }
  return true;
}

/// The `hutatsu://open?…` tap target for [item] — the same payload
/// ShareLink encodes, under the app scheme. No cover: see above.
String spotlightDeepLink(MediaItem item) => Uri(
  scheme: 'hutatsu',
  host: 'open',
  queryParameters: {
    's': item.sourceId,
    'u': item.url,
    't': item.title,
    'y': item.type == ProviderType.movie ? 'm' : 'a',
    if (item.savedFrom != null && item.savedFrom!.isNotEmpty)
      'p': item.savedFrom!,
  },
).toString();

/// Builds the index payload from [items] (the active profile's
/// library) under [gate]. Empty when the gate refuses — the caller
/// treats empty as "clear the index", never "leave it stale".
/// Order is deterministic: most recently saved first, title then
/// deep link as tie-breaks, deduped by deep link, capped.
List<SpotlightItem> buildSpotlightItems(
  Iterable<MediaItem> items, {
  required SpotlightGate gate,
  required String description,
}) {
  if (!gate.mayIndex) return const [];
  final allowed = items.where((i) => spotlightItemAllowed(i, gate)).toList()
    ..sort((a, b) {
      final bySaved = (b.savedAtMs ?? -1).compareTo(a.savedAtMs ?? -1);
      if (bySaved != 0) return bySaved;
      final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      if (byTitle != 0) return byTitle;
      return spotlightDeepLink(a).compareTo(spotlightDeepLink(b));
    });
  final seen = <String>{};
  final out = <SpotlightItem>[];
  for (final item in allowed) {
    final id = spotlightDeepLink(item);
    if (!seen.add(id)) continue;
    out.add(
      SpotlightItem(
        id: id,
        title: item.title.trim(),
        keywords: [
          for (final g in item.genres)
            if (g.trim().isNotEmpty) g.trim(),
          if (item.englishTitle != null &&
              item.englishTitle!.trim().isNotEmpty &&
              item.englishTitle!.trim() != item.title.trim())
            item.englishTitle!.trim(),
        ],
        description: description,
      ),
    );
    if (out.length >= spotlightMaxItems) break;
  }
  return out;
}

/// Keeps the native Spotlight index in step with the library.
///
/// Sends are serialized and generation-guarded (the ronde 72
/// lesson): a rebuild that started under the previous identity
/// can never land after the clear that identity change triggered.
/// [refresh] debounces library churn; [clearNow] is immediate and
/// also cancels any pending refresh.
class SpotlightIndexService {
  SpotlightIndexService({
    required Future<void> Function(List<SpotlightItem> items) sender,
    required SpotlightGate Function() gate,
    required List<MediaItem> Function() library,
    required String Function() description,
  }) : _sender = sender,
       _gate = gate,
       _library = library,
       _description = description;

  final Future<void> Function(List<SpotlightItem> items) _sender;
  final SpotlightGate Function() _gate;
  final List<MediaItem> Function() _library;
  final String Function() _description;

  Timer? _debounce;
  int _generation = 0;
  Future<void> _chain = Future.value();
  String? _lastSignature;

  /// Debounced rebuild (library changed, profile settled, …).
  void refresh() {
    if (!_gate().supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      unawaited(_rebuild());
    });
  }

  /// Immediate clear + rebuild under the current identity. Used on
  /// profile switch / logout / account transition and incognito
  /// flips, where the previous index must not linger.
  Future<void> clearAndRefresh() async {
    if (!_gate().supported) return;
    _debounce?.cancel();
    _generation++;
    _lastSignature = null;
    await _enqueue(const []);
    await _rebuild();
  }

  /// Immediate clear with no rebuild (opt-out, incognito on).
  Future<void> clearNow() async {
    if (!_gate().supported) return;
    _debounce?.cancel();
    _generation++;
    _lastSignature = null;
    await _enqueue(const []);
  }

  Future<void> _rebuild() async {
    final generation = _generation;
    final items = buildSpotlightItems(
      _library(),
      gate: _gate(),
      description: _description(),
    );
    final signature = items
        .map((i) => '${i.id}|${i.title}|${i.description}|${i.keywords.join(',')}')
        .join('\n');
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    await _enqueue(items, generation: generation);
  }

  Future<void> _enqueue(List<SpotlightItem> items, {int? generation}) {
    final gen = generation ?? _generation;
    _chain = _chain.then((_) async {
      // A clear (or newer identity) superseded this send.
      if (gen != _generation) return;
      try {
        await _sender(items);
      } catch (_) {
        // Spotlight is a nicety; never surface a native failure.
        // Forget the signature so the next refresh retries.
        _lastSignature = null;
      }
    });
    return _chain;
  }
}

/// Localized strings for the Siri/Spotlight surfaces, resolved in
/// Dart from the 12 ARB files (same pattern as ronde 72 labels).
class SiriSpotlightLabels {
  const SiriSpotlightLabels({
    required this.inLibrary,
    required this.nothingToContinue,
  });

  /// Spotlight item description.
  final String inLibrary;

  /// Toast when Continue has nothing it may open.
  final String nothingToContinue;

  factory SiriSpotlightLabels.current() {
    try {
      final locale =
          LocaleController.locale ??
          WidgetsBinding.instance.platformDispatcher.locale;
      return SiriSpotlightLabels.fromL10n(lookupAppLocalizations(locale));
    } catch (_) {
      return SiriSpotlightLabels.fromL10n(AppLocalizationsEn());
    }
  }

  factory SiriSpotlightLabels.fromL10n(AppLocalizations l10n) =>
      SiriSpotlightLabels(
        inLibrary: l10n.spotlightInLibrary,
        nothingToContinue: l10n.siriNothingToContinue,
      );

  static const english = SiriSpotlightLabels(
    inLibrary: 'In your Hutatsu library',
    nothingToContinue: 'Nothing to continue yet',
  );
}
