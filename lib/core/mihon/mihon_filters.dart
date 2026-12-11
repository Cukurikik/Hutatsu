import 'dart:convert';

/// Base type for all Mihon filter elements.
///
/// The 8 subtypes mirror the native `Filter` class hierarchy (manga side).
/// Verified against `MihonFilterJson.kt`: it produces the exact same JSON
/// shapes as `AniyomiFilterJson.kt` (same type strings, same extra-field
/// sets, same Sort/TriState conventions) — this is a clean rename twin of
/// `aniyomi_filters.dart`, not a re-derivation. The Dart side parses a schema
/// JSON string emitted by the native bridge, the UI sheet mutates the leaf
/// states in place, and [MihonFilters.toSelectionJson] re-serialises the list
/// so the native side can apply selections back by position.
sealed class MihonFilter {
  const MihonFilter({required this.name});

  /// Display label for this filter element.
  final String name;
}

/// A non-interactive section heading. Carries only a [name].
final class MihonHeader extends MihonFilter {
  const MihonHeader({required super.name});
}

/// A visual divider between filter sections.
final class MihonSeparator extends MihonFilter {
  const MihonSeparator({required super.name});
}

/// A single-choice drop-down. [state] is the currently selected index into
/// [values]. Mutable so the filter sheet can update the selection.
final class MihonSelect extends MihonFilter {
  MihonSelect({
    required super.name,
    required this.values,
    required this.state,
  });

  /// Ordered list of display labels; `state` is an index into this list.
  final List<String> values;

  /// Currently selected index. Updated by the filter sheet.
  int state;
}

/// A free-text input filter. [state] holds the current text.
final class MihonText extends MihonFilter {
  MihonText({required super.name, required this.state});

  /// Current text value. Updated by the filter sheet.
  String state;
}

/// A boolean toggle. [state] is `true` when the checkbox is checked.
final class MihonCheckBox extends MihonFilter {
  MihonCheckBox({required super.name, required this.state});

  /// Whether the checkbox is checked. Updated by the filter sheet.
  bool state;
}

/// A three-state toggle mirroring `Filter.TriState`:
/// - 0 = ignore
/// - 1 = include
/// - 2 = exclude
///
/// [state] is mutable so the filter sheet can cycle through the values.
final class MihonTriState extends MihonFilter {
  MihonTriState({required super.name, required this.state});

  /// Current tri-state value (0/1/2). Updated by the filter sheet.
  int state;

  /// `true` when the filter is in the "ignore" (no preference) state.
  bool get isIgnored => state == 0;

  /// `true` when the filter is in the "include" state.
  bool get isIncluded => state == 1;

  /// `true` when the filter is in the "exclude" state.
  bool get isExcluded => state == 2;
}

/// A named group of child filters (typically [MihonCheckBox] or
/// [MihonTriState] entries).
final class MihonGroup extends MihonFilter {
  MihonGroup({required super.name, required this.children});

  final List<MihonFilter> children;
}

/// A sort selector. [index] is nullable when no sort column is active.
/// Both [index] and [ascending] are mutable so the filter sheet can update
/// the active column and direction independently.
final class MihonSort extends MihonFilter {
  MihonSort({
    required super.name,
    required this.values,
    required this.index,
    required this.ascending,
  });

  /// Ordered list of sortable column labels.
  final List<String> values;

  /// Currently selected column index, or `null` when no sort is active.
  int? index;

  /// Sort direction. `true` = ascending. Updated by the filter sheet.
  bool ascending;
}

/// Utilities for converting between the native bridge JSON and a typed
/// [MihonFilter] list.
class MihonFilters {
  const MihonFilters._();

  /// Parses a schema JSON string produced by the native `filterListToJson`
  /// bridge into a typed [MihonFilter] list.
  ///
  /// Unknown `type` values are silently skipped. Returns an empty list when
  /// the input is completely malformed rather than throwing.
  static List<MihonFilter> parse(String json) {
    try {
      return switch (jsonDecode(json)) {
        List<dynamic> raw => _parseList(raw),
        _ => const <MihonFilter>[],
      };
    } catch (_) {
      return const [];
    }
  }

  static List<MihonFilter> _parseList(List<dynamic> raw) {
    final result = <MihonFilter>[];
    for (final element in raw) {
      // A non-map element is skipped. A map whose keys are not
      // strings - which the old cast rejected and the catch below
      // skipped - also simply does not match, same outcome.
      if (element case Map<String, dynamic> map) {
        try {
          if (_parseElement(map) case final filter?) result.add(filter);
        } catch (_) {
          // Skip malformed elements defensively.
        }
      }
    }
    return result;
  }

  static MihonFilter? _parseElement(Map<String, dynamic> e) {
    // Record pattern over (type, name): a missing key looks up as
    // null, so an absent name defaults to '' and an absent or
    // unknown type is skipped. A wrong-typed type or name matches
    // no branch and _rejectBadTypeOrName replays the original
    // casts, throwing the same TypeError the caller catches to
    // skip the element. (A whole-map pattern cannot express this:
    // a missing key makes it not match at all.)
    return switch ((e['type'], e['name'])) {
      ('header', String? name) => MihonHeader(name: name ?? ''),
      ('separator', String? name) => MihonSeparator(name: name ?? ''),
      ('select', String? name) =>
        _select(name ?? '', e['values'], e['state']),
      ('text', String? name) => MihonText(
          name: name ?? '',
          state: switch (e['state']) {
            String value => value,
            null => '',
            final other => (other as String?) ?? '',
          },
        ),
      ('checkbox', String? name) => MihonCheckBox(
          name: name ?? '',
          state: switch (e['state']) {
            bool value => value,
            null => false,
            final other => (other as bool?) ?? false,
          },
        ),
      ('tristate', String? name) => MihonTriState(
          name: name ?? '',
          state: switch (e['state']) {
            num value => value.toInt(),
            null => 0,
            final other => (other as num?)?.toInt() ?? 0,
          },
        ),
      ('sort', String? name) => _sort(name ?? '', e['values'], e['state']),
      ('group', String? name) => MihonGroup(
          name: name ?? '',
          children: switch (e['filters']) {
            List<dynamic> filters => _parseList(filters),
            _ => const <MihonFilter>[],
          },
        ),
      (String? _, String? _) => null,
      _ => _rejectBadTypeOrName(e),
    };
  }

  static Never _rejectBadTypeOrName(Map<String, dynamic> e) {
    // Original cast order: type first, then name. The switch above
    // only falls through when at least one of these throws.
    e['type'] as String?;
    e['name'] as String?;
    throw StateError('unreachable');
  }

  static MihonSelect _select(String name, Object? valuesRaw, Object? stateRaw) {
    final values = _stringList(valuesRaw);
    final state = switch (stateRaw) {
      num value => value.toInt(),
      null => 0,
      final other => (other as num?)?.toInt() ?? 0,
    };
    return MihonSelect(
      name: name,
      values: values,
      // The guard keeps an in-range index; anything else (including
      // an empty values list) resets to 0, as before.
      state: switch (state) {
        final value when value >= 0 && value < values.length => value,
        _ => 0,
      },
    );
  }

  static MihonSort _sort(String name, Object? valuesRaw, Object? stateRaw) {
    final values = _stringList(valuesRaw);
    final (index, ascending) = switch (stateRaw) {
      // Whole-shape map pattern: both keys present and correctly
      // typed (null counts, and keeps the old defaults).
      {'index': num? rawIndex, 'ascending': bool? rawAscending} =>
        (rawIndex?.toInt(), rawAscending ?? true),
      // A map missing either key - which a map pattern would not
      // match - or carrying a wrong-typed value: per-field
      // patterns preserve the defaults and the original cast
      // failure for the wrong-typed case.
      Map<dynamic, dynamic> state => (
          switch (state['index']) {
            num value => value.toInt(),
            null => null,
            final other => (other as num?)?.toInt(),
          },
          switch (state['ascending']) {
            bool value => value,
            null => true,
            final other => (other as bool?) ?? true,
          },
        ),
      // Non-map state (including null/missing): defaults, no throw.
      _ => (null, true),
    };
    return MihonSort(
      name: name,
      values: values,
      // Null-check pattern plus guard: only an in-range index
      // survives; null and out-of-range both become null, as before.
      index: switch (index) {
        final value? when value >= 0 && value < values.length => value,
        _ => null,
      },
      ascending: ascending,
    );
  }

  static List<String> _stringList(Object? raw) {
    return switch (raw) {
      [...final values] => values.map((v) => v.toString()).toList(),
      _ => const [],
    };
  }

  /// Serialises [list] to a selection JSON string consumed by the native
  /// `applySelectionJson` bridge.
  ///
  /// The output array preserves the SAME order as [parse] produced, so native
  /// applies mutations back by position. Every element (including
  /// header/separator/group) is emitted so positional alignment is exact.
  /// `values` arrays are included to keep a clean round-trip.
  static String toSelectionJson(List<MihonFilter> list) {
    return jsonEncode(list.map(_encode).toList());
  }

  static Map<String, dynamic> _encode(MihonFilter f) {
    return switch (f) {
      MihonHeader() => {'type': 'header', 'name': f.name},
      MihonSeparator() => {'type': 'separator', 'name': f.name},
      MihonSelect() => {
          'type': 'select',
          'name': f.name,
          'values': f.values,
          'state': f.state,
        },
      MihonText() => {
          'type': 'text',
          'name': f.name,
          'state': f.state,
        },
      MihonCheckBox() => {
          'type': 'checkbox',
          'name': f.name,
          'state': f.state,
        },
      MihonTriState() => {
          'type': 'tristate',
          'name': f.name,
          'state': f.state,
        },
      MihonSort() => {
          'type': 'sort',
          'name': f.name,
          'values': f.values,
          'state': f.index != null
              ? {'index': f.index, 'ascending': f.ascending}
              : null,
        },
      MihonGroup() => {
          'type': 'group',
          'name': f.name,
          'filters': f.children.map(_encode).toList(),
        },
    };
  }
}
