import 'dart:async';

/// AY31: bounded, really-cancelable search fan-out.
///
/// Before this, all-sources search launched every source and catalogue
/// at once (`Future.wait` over the whole set) and "cancelling" only
/// orphaned the generation — queued work did not exist, so every
/// request still ran to completion against the user's network and the
/// sources. Now at most [runBoundedFanout]'s `maxConcurrent` tasks run
/// at once, and cancelling the [SearchCancelToken] stops every task
/// that has not started yet from ever starting. Tasks already running
/// cannot be un-sent; their callers still drop stale results by
/// generation, but no new work is launched for a superseded query.
class SearchCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

/// Runs [tasks] with at most [maxConcurrent] in flight, in order.
/// A task whose turn comes after [token] is cancelled never starts.
/// Task errors propagate like `Future.wait` (first error wins) after
/// in-flight tasks settle; queued tasks still honour cancellation.
Future<void> runBoundedFanout(
  List<Future<void> Function()> tasks, {
  int maxConcurrent = 6,
  SearchCancelToken? token,
}) async {
  if (tasks.isEmpty) return;
  final limit = maxConcurrent < 1 ? 1 : maxConcurrent;
  var next = 0;
  Object? firstError;
  StackTrace? firstTrace;

  Future<void> worker() async {
    while (true) {
      if (token?.isCancelled ?? false) return;
      final index = next++;
      if (index >= tasks.length) return;
      try {
        await tasks[index]();
      } catch (error, trace) {
        firstError ??= error;
        firstTrace ??= trace;
      }
    }
  }

  final workers = limit < tasks.length ? limit : tasks.length;
  await Future.wait([for (var i = 0; i < workers; i++) worker()]);
  if (firstError != null) {
    Error.throwWithStackTrace(firstError!, firstTrace!);
  }
}
