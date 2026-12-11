import 'failure.dart';

/// The outcome of an operation that can fail in a way the caller must
/// handle (ronde 22): either [Ok] with a value or [Err] with a typed
/// [Failure].
///
/// This is the repository-boundary contract the catalogue slice migrated
/// to. Exceptions are caught once, where the operation runs ([guard]),
/// and consumers branch on the value — with an exhaustive `switch`, so
/// forgetting the failure case is a compile error instead of an uncaught
/// throw or a `null` that means three different things. No dependency:
/// Dart 3 sealed classes give the same exhaustiveness an `Either` package
/// would, in the naming (`Ok`/`Err`) the audit proposed for this repo.
sealed class Result<T> {
  const Result();

  /// Runs [operation], returning its value as [Ok] or mapping whatever it
  /// throws to an [Err] via [Failure.fromException], stack included.
  ///
  /// This is the one place the migrated slice still catches. Logging is
  /// NOT done here: each consumer already logged (or deliberately did
  /// not log) its failures through `ErrorReporting`, and moving the log
  /// into the boundary would double-record some failures and invent
  /// records for others. The [Failure] carries the original cause and
  /// stack so the consumer's existing log line stays identical.
  static Future<Result<T>> guard<T>(Future<T> Function() operation) async {
    try {
      return Ok(await operation());
    } catch (e, st) {
      return Err(Failure.fromException(e, st));
    }
  }

  /// Collapses both cases to one value: [onErr] for a failure, [onOk] for
  /// a value. The `Either.fold(failure, success)` order.
  R fold<R>(R Function(Failure failure) onErr, R Function(T value) onOk) =>
      switch (this) {
        Ok(:final value) => onOk(value),
        Err(:final failure) => onErr(failure),
      };

  /// Transforms the value inside [Ok]; an [Err] passes through untouched,
  /// failure object included.
  Result<U> map<U>(U Function(T value) transform) => switch (this) {
    Ok(:final value) => Ok(transform(value)),
    Err(:final failure) => Err(failure),
  };
}

/// The operation succeeded; [value] is its result (which may legitimately
/// be empty — an empty catalogue is an answer, not a failure).
final class Ok<T> extends Result<T> {
  const Ok(this.value);

  final T value;
}

/// The operation failed; [failure] says how, in typed form.
final class Err<T> extends Result<T> {
  const Err(this.failure);

  final Failure failure;
}
