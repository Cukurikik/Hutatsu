import 'dart:async';

/// Why a bounded stream read stopped early.
enum BoundedStreamFailure { tooLarge, timedOut }

class BoundedStreamException implements Exception {
  const BoundedStreamException(this.failure);
  final BoundedStreamFailure failure;
  @override
  String toString() => 'BoundedStreamException($failure)';
}

/// Reads [stream] fully, but stops as soon as more than
/// [maxBytes] arrive or [deadline] passes. The deadline is total:
/// a slow drip that keeps every individual chunk prompt still
/// dies at [deadline], unlike a per-event stream timeout.
///
/// [onAbandon] fires when the read stops early. Dio's response
/// stream handler listens to the socket eagerly and does NOT
/// propagate a downstream subscription cancel to it — only the
/// request's CancelToken cuts the sender off — so Dio callers
/// pass `cancelToken.cancel` here; without it the body would
/// keep downloading into Dio's sink after the cap tripped.
Future<List<int>> readStreamBounded(
  Stream<List<int>> stream, {
  required int maxBytes,
  required DateTime deadline,
  void Function()? onAbandon,
}) {
  final bytes = <int>[];
  final completer = Completer<List<int>>();
  late final StreamSubscription<List<int>> sub;
  Timer? timer;

  void abandon() {
    try {
      onAbandon?.call();
    } catch (_) {
      // Cutting the sender off is best-effort: a throwing cancel
      // must never swallow the bounded-read error itself.
    }
  }

  void fail(BoundedStreamFailure failure) {
    if (completer.isCompleted) return;
    timer?.cancel();
    abandon();
    unawaited(sub.cancel());
    completer.completeError(BoundedStreamException(failure));
  }

  final remaining = deadline.difference(DateTime.now());
  if (maxBytes < 0 || remaining <= Duration.zero) {
    // Already over budget before subscribing: still abandon, or a
    // Dio body keeps downloading into its sink uncut.
    abandon();
    return Future.error(
      BoundedStreamException(
        maxBytes < 0
            ? BoundedStreamFailure.tooLarge
            : BoundedStreamFailure.timedOut,
      ),
    );
  }
  timer = Timer(
    remaining,
    () => fail(BoundedStreamFailure.timedOut),
  );
  sub = stream.listen(
    (chunk) {
      bytes.addAll(chunk);
      if (bytes.length > maxBytes) {
        fail(BoundedStreamFailure.tooLarge);
      }
    },
    onError: (Object e, StackTrace st) {
      if (completer.isCompleted) return;
      timer?.cancel();
      completer.completeError(e, st);
    },
    onDone: () {
      if (completer.isCompleted) return;
      timer?.cancel();
      completer.complete(bytes);
    },
    cancelOnError: true,
  );
  return completer.future;
}

/// Abandons [stream] without reading it (a redirect body nobody
/// wants): cancelling the subscription closes the response instead
/// of draining it with no time bound.
Future<void> cancelStream(Stream<List<int>>? stream) async {
  if (stream == null) return;
  try {
    await stream.listen((_) {}).cancel();
  } catch (_) {
    // Already gone; abandoning is best-effort by definition.
  }
}
