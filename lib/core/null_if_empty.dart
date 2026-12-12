/// `nullIfEmpty`: the value itself, or null when it is empty.
///
/// Replaces the repeated `x.isEmpty ? null : x` idiom. The receiver is
/// evaluated once (the ternary evaluated it twice), and a non-empty
/// receiver is returned as-is — for collections that is the identical
/// object, never a copy.
extension NullIfEmptyString on String {
  /// This string, or null when it is empty. Whitespace is kept as-is.
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// [NullIfEmptyString] for lists, sets and other iterables. The generic
/// receiver type is preserved, so a `List<T>` yields a `List<T>?`, not a
/// widened `Iterable<T>?`.
extension NullIfEmptyIterable<T, C extends Iterable<T>> on C {
  /// This iterable, or null when it is empty.
  C? get nullIfEmpty => isEmpty ? null : this;
}

/// [NullIfEmptyString] for maps, preserving the concrete map type.
extension NullIfEmptyMap<K, V, M extends Map<K, V>> on M {
  /// This map, or null when it is empty.
  M? get nullIfEmpty => isEmpty ? null : this;
}
