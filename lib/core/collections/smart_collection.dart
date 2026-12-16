import '../models/media_detail.dart';
import '../models/provider_info.dart';
import '../models/watch_status.dart';
import '../profiles/profile_scope.dart';

/// Smart collections (ronde 70): a named, rule-based view over My List.
///
/// Definitions are LOCAL to this device and scoped per profile (see
/// SmartCollectionStore). They are deliberately not smuggled into the
/// existing category cloud upsert: that table has no column for rules,
/// and sending one would fail the whole upsert. The editor says so
/// honestly instead of implying sync that does not exist.
///
/// Semantics locked for v1:
///  * One operator per collection (all rules AND, or any rule OR).
///  * Three-valued logic lives in the evaluator: missing data is
///    `unknown`, never a silent pass and never a silent fail.
///  * An empty rule set matches nothing (honest empty), never the
///    whole library — `every([]) == true` is the classic trap.
///  * Numeric bounds are inclusive on both ends; min > max is an
///    invalid rule, rejected by the editor and by import alike.
///  * Caps below are enforced by the editor AND by import/restore.

/// Hard caps. Tests read these constants, never copied numbers.
abstract final class SmartCollectionCaps {
  static const int maxCollectionsPerProfile = 50;
  static const int maxRulesPerCollection = 12;
  static const int maxValuesPerRule = 24;
  static const int maxNameLength = 60;
  static const int maxValueLength = 80;
  static const int maxMemberOrderKeys = 2000;
  static const int maxIdLength = 128;
  static const int maxMemberOrderKeyLength = 512;

  /// Display-order ceiling. A crafted 1e30 position saturates to
  /// int64 max on parse and would lock tab order forever; real
  /// positions are 0..49 (reorder) or last+1 (save/import).
  static const int maxPosition = 1000000;

  /// The only [SmartCollection.kind] values that name a real mode
  /// (ContentMode names). Anything else is an orphan collection no
  /// tab can show, edit or delete — refused at every gate.
  static const Set<String> validKinds = {'anime', 'manga', 'novel'};
  static const int minYear = 1900;
  static const int maxYear = 2100;
  static const int maxStaleDays = 3650;
}

/// How the rules of one collection combine. Exactly one per collection.
enum SmartOperator { all, any }

/// The kinds of rule a collection can hold. `catalogueScore` (the
/// community score on the saved item, 0-100) and `userScore` (the
/// tracker's own score for the user) are different numbers and are
/// never interchangeable; the UI labels them distinctly.
enum SmartRuleKind {
  genre,
  watchStatus,
  publicationStatus,
  catalogueScore,
  userScore,
  year,
  source,
  savedFrom,
  mediaType,
  unwatched,
  staleDays,
}

/// One rule. Immutable; equality is by value so preview, store
/// round-trip and import dedupe all compare the same thing.
final class SmartRule {
  SmartRule({
    required this.kind,
    List<String> values = const [],
    this.min,
    this.max,
    this.days,
  }) : values = List.unmodifiable(values);

  final SmartRuleKind kind;

  /// Genre names / status names / source ids / provider type names.
  /// Empty for numeric and flag rules.
  final List<String> values;

  /// Inclusive bounds for score/year rules. Null = open on that side,
  /// but at least one bound must be present (see [validate]).
  final double? min;
  final double? max;

  /// For [SmartRuleKind.staleDays]: untouched for at least this many
  /// days (inclusive at exactly N days).
  final int? days;

  /// Why this rule is invalid, or null when it is usable. The editor
  /// blocks saving on a non-null result; import refuses the whole
  /// collection and counts it invalid. One function, both gates.
  String? validate() {
    if (values.length > SmartCollectionCaps.maxValuesPerRule) {
      return 'too many values';
    }
    for (final v in values) {
      if (v.trim().isEmpty) return 'empty value';
      if (v.length > SmartCollectionCaps.maxValueLength) {
        return 'value too long';
      }
      if (profileTextHasUnsafeChars(v)) return 'unsafe characters';
    }
    switch (kind) {
      case SmartRuleKind.genre:
      case SmartRuleKind.source:
      case SmartRuleKind.savedFrom:
        if (values.isEmpty) return 'no values';
      case SmartRuleKind.watchStatus:
        if (values.isEmpty) return 'no values';
        for (final v in values) {
          if (watchStatusFromName(v) == null) return 'unknown watch status';
        }
      case SmartRuleKind.publicationStatus:
        if (values.isEmpty) return 'no values';
        for (final v in values) {
          if (!MediaStatus.values.any((s) => s.name == v)) {
            return 'unknown publication status';
          }
        }
      case SmartRuleKind.mediaType:
        if (values.isEmpty) return 'no values';
        for (final v in values) {
          if (!ProviderType.values.any((t) => t.name == v)) {
            return 'unknown media type';
          }
        }
      case SmartRuleKind.catalogueScore:
        return _validateRange(0, 100);
      case SmartRuleKind.userScore:
        return _validateRange(0, 10);
      case SmartRuleKind.year:
        final err = _validateRange(
          SmartCollectionCaps.minYear.toDouble(),
          SmartCollectionCaps.maxYear.toDouble(),
        );
        if (err != null) return err;
        if ((min != null && min != min!.roundToDouble()) ||
            (max != null && max != max!.roundToDouble())) {
          return 'year must be whole';
        }
      case SmartRuleKind.unwatched:
        break;
      case SmartRuleKind.staleDays:
        final d = days;
        if (d == null || d < 1 || d > SmartCollectionCaps.maxStaleDays) {
          return 'days out of range';
        }
    }
    return null;
  }

  String? _validateRange(double lo, double hi) {
    if (min == null && max == null) return 'no bounds';
    for (final b in [min, max]) {
      if (b == null) continue;
      if (!b.isFinite) return 'bound not finite';
      if (b < lo || b > hi) return 'bound out of range';
    }
    if (min != null && max != null && min! > max!) return 'min above max';
    return null;
  }

  Map<String, dynamic> toMap() => {
    'kind': kind.name,
    if (values.isNotEmpty) 'values': values,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
    if (days != null) 'days': days,
  };

  /// Strict parse for stored/imported payloads: wrong types, unknown
  /// kinds, non-finite numbers and invalid ranges all return null so
  /// one corrupt rule never takes its collection (or the restore)
  /// down with it. Unknown extra fields are ignored.
  static SmartRule? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final kindName = raw['kind'];
    if (kindName is! String) return null;
    SmartRuleKind? kind;
    for (final k in SmartRuleKind.values) {
      if (k.name == kindName) kind = k;
    }
    if (kind == null) return null;
    final rawValues = raw['values'];
    final values = <String>[];
    if (rawValues != null) {
      if (rawValues is! List) return null;
      if (rawValues.length > SmartCollectionCaps.maxValuesPerRule) {
        return null;
      }
      for (final v in rawValues) {
        if (v is! String) return null;
        values.add(v);
      }
    }
    double? bound(Object? v) {
      if (v == null) return null;
      if (v is! num) return double.nan;
      return v.toDouble();
    }

    final min = bound(raw['min']);
    final max = bound(raw['max']);
    if ((min != null && !min.isFinite) || (max != null && !max.isFinite)) {
      return null;
    }
    final rawDays = raw['days'];
    int? days;
    if (rawDays != null) {
      if (rawDays is! num || !rawDays.isFinite) return null;
      days = rawDays.toInt();
      if (days.toDouble() != rawDays.toDouble()) return null;
    }
    // Dedupe values case-insensitively for genre-like rules, exactly
    // for id-like rules; first spelling wins.
    final seen = <String>{};
    final deduped = <String>[];
    for (final v in values) {
      final key = kind == SmartRuleKind.genre
          ? v.trim().toLowerCase()
          : v;
      if (seen.add(key)) deduped.add(v);
    }
    final rule = SmartRule(
      kind: kind,
      values: deduped,
      min: min,
      max: max,
      days: days,
    );
    return rule.validate() == null ? rule : null;
  }

  @override
  bool operator ==(Object other) =>
      other is SmartRule &&
      other.kind == kind &&
      other.min == min &&
      other.max == max &&
      other.days == days &&
      _listEquals(other.values, values);

  @override
  int get hashCode =>
      Object.hash(kind, min, max, days, Object.hashAll(values));

  @override
  String toString() => 'SmartRule(${toMap()})';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// One smart collection definition. [kind] is the ContentMode name it
/// was made in (like ListCategory.kind), or null for all modes.
/// [memberOrder] holds identity keys (`sourceId::id`) of members as
/// last saved, so the evaluator can reconcileOrder: known members
/// keep their relative order, newly matching titles append.
final class SmartCollection {
  SmartCollection({
    required this.id,
    required this.name,
    required this.position,
    this.kind,
    this.operator = SmartOperator.all,
    List<SmartRule> rules = const [],
    List<String> memberOrder = const [],
  }) : rules = List.unmodifiable(rules),
       memberOrder = List.unmodifiable(memberOrder);

  final String id;
  final String name;
  final int position;
  final String? kind;
  final SmartOperator operator;
  final List<SmartRule> rules;
  final List<String> memberOrder;

  SmartCollection copyWith({
    String? name,
    int? position,
    String? kind,
    SmartOperator? operator,
    List<SmartRule>? rules,
    List<String>? memberOrder,
  }) => SmartCollection(
    id: id,
    name: name ?? this.name,
    position: position ?? this.position,
    kind: kind ?? this.kind,
    operator: operator ?? this.operator,
    rules: rules ?? this.rules,
    memberOrder: memberOrder ?? this.memberOrder,
  );

  /// Why this collection cannot be saved/imported, or null. An empty
  /// rule set is VALID to store (it honestly matches nothing and the
  /// editor prompts to add a rule); caps and names are not optional.
  /// Duplicate-detection key: case- and zero-width-insensitive, so
  /// `Visual` and `Visual\u200B` cannot pose as two collections in
  /// the delete dialog. The stored name itself is untouched.
  static String nameKey(String name) => name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[\u200B-\u200D\u2060\uFEFF]'), '');

  /// The one member-order key gate, shared by validate, fromMap,
  /// the store's remember path and the editor: a key this rejects
  /// must never be written, or the collection would read back as
  /// corrupt and vanish from the UI (review R70 fix 2, N1).
  static bool isValidMemberOrderKey(String key) =>
      key.isNotEmpty &&
      key.length <= SmartCollectionCaps.maxMemberOrderKeyLength &&
      !profileTextHasUnsafeChars(key);

  String? validate() {
    final trimmed = name.trim();
    // Zero-width-only names are invisible in every dialog: refuse
    // them like empty ones (nameKey strips zero-width chars).
    if (trimmed.isEmpty || nameKey(name).isEmpty) return 'empty name';
    if (trimmed.length > SmartCollectionCaps.maxNameLength) {
      return 'name too long';
    }
    if (profileTextHasUnsafeChars(name)) return 'unsafe characters';
    // An empty id is a not-yet-issued draft (the store mints a UUID
    // on save); a present id must be safe and bounded, same as the
    // import gate — save must not be the weaker door.
    if (id.isNotEmpty &&
        (id.length > SmartCollectionCaps.maxIdLength ||
            profileTextHasUnsafeChars(id))) {
      return 'invalid id';
    }
    if (kind != null && !SmartCollectionCaps.validKinds.contains(kind)) {
      return 'unknown kind';
    }
    if (position < 0 || position > SmartCollectionCaps.maxPosition) {
      return 'invalid position';
    }
    for (final k in memberOrder) {
      if (!isValidMemberOrderKey(k)) return 'invalid member order key';
    }
    if (rules.length > SmartCollectionCaps.maxRulesPerCollection) {
      return 'too many rules';
    }
    for (final r in rules) {
      final err = r.validate();
      if (err != null) return err;
    }
    return null;
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'position': position,
    if (kind != null) 'kind': kind,
    'operator': operator.name,
    'rules': [for (final r in rules) r.toMap()],
    if (memberOrder.isNotEmpty) 'memberOrder': memberOrder,
  };

  /// Strict per-collection parse. A corrupt collection returns null;
  /// its neighbours in the same payload are unaffected (and are
  /// preserved verbatim by the store, never silently erased). ANY
  /// corrupt rule refuses the WHOLE collection: dropping one rule
  /// from an AND set would silently widen what it matches, and a
  /// restore must never change a collection's meaning while
  /// reporting success. The caller counts the refusal as invalid.
  static SmartCollection? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String ||
        id.isEmpty ||
        id.length > SmartCollectionCaps.maxIdLength) {
      return null;
    }
    if (profileTextHasUnsafeChars(id)) return null;
    if (name is! String) return null;
    final rawRules = raw['rules'];
    if (rawRules is! List) return null;
    if (rawRules.length > SmartCollectionCaps.maxRulesPerCollection) {
      return null;
    }
    final rules = <SmartRule>[];
    for (final r in rawRules) {
      final rule = SmartRule.fromMap(r);
      if (rule == null) return null;
      rules.add(rule);
    }
    final opName = raw['operator'];
    final operator = switch (opName) {
      'all' => SmartOperator.all,
      'any' => SmartOperator.any,
      _ => null,
    };
    if (operator == null) return null;
    final kind = raw['kind'];
    if (kind != null && kind is! String) return null;
    final rawOrder = raw['memberOrder'];
    final memberOrder = <String>[];
    if (rawOrder != null) {
      if (rawOrder is! List ||
          rawOrder.length > SmartCollectionCaps.maxMemberOrderKeys) {
        return null;
      }
      final seenKeys = <String>{};
      for (final k in rawOrder) {
        if (k is! String || !isValidMemberOrderKey(k)) return null;
        if (seenKeys.add(k)) memberOrder.add(k);
      }
    }
    final position = raw['position'];
    if (position != null &&
        (position is! num ||
            !position.isFinite ||
            position.toDouble() != position.roundToDouble())) {
      return null;
    }
    final collection = SmartCollection(
      id: id,
      name: name,
      position: position is num ? position.toInt() : 0,
      kind: kind is String ? kind : null,
      operator: operator,
      rules: rules,
      memberOrder: memberOrder,
    );
    return collection.validate() == null ? collection : null;
  }

  @override
  bool operator ==(Object other) =>
      other is SmartCollection &&
      other.id == id &&
      other.name == name &&
      other.position == position &&
      other.kind == kind &&
      other.operator == operator &&
      _listEquals(other.rules, rules) &&
      _listEquals(other.memberOrder, memberOrder);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    position,
    kind,
    operator,
    Object.hashAll(rules),
    Object.hashAll(memberOrder),
  );

  @override
  String toString() => 'SmartCollection($id, $name, ${rules.length} rules)';
}
