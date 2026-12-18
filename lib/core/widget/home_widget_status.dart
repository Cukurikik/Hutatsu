/// Honest installed-widget status for the Settings pin tile.
///
/// Three states, never conflated:
/// - [HomeWidgetStatusKind.loading]: no answer yet (first check
///   in flight, or a gate flip invalidated the previous answer).
///   The UI must not show a count in this state.
/// - [HomeWidgetStatusKind.unknown]: the check ran but could
///   not answer (gated Kids/incognito/unloaded identity,
///   unsupported platform/TV, or plugin failure). Unknown is
///   never reported as zero installed widgets.
/// - [HomeWidgetStatusKind.installed]: the launcher answered;
///   [HomeWidgetInstalledStatus.count] is the real number of
///   pinned Continue widgets, zero included.
///
/// The status carries only a count — never a title, cover,
/// query, source/show id, or token.
enum HomeWidgetStatusKind { loading, unknown, installed }

class HomeWidgetInstalledStatus {
  const HomeWidgetInstalledStatus.loading()
    : kind = HomeWidgetStatusKind.loading,
      count = null;

  const HomeWidgetInstalledStatus.unknown()
    : kind = HomeWidgetStatusKind.unknown,
      count = null;

  const HomeWidgetInstalledStatus.installed(int this.count)
    : kind = HomeWidgetStatusKind.installed,
      assert(count >= 0);

  /// Maps a loader answer (`installedContinueCount`) to a
  /// status. A null or negative answer is unknown, never zero.
  factory HomeWidgetInstalledStatus.fromCount(int? count) {
    if (count == null || count < 0) {
      return const HomeWidgetInstalledStatus.unknown();
    }
    return HomeWidgetInstalledStatus.installed(count);
  }

  final HomeWidgetStatusKind kind;

  /// Pinned Continue widgets; non-null only when [kind] is
  /// [HomeWidgetStatusKind.installed].
  final int? count;

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetInstalledStatus &&
      other.kind == kind &&
      other.count == count;

  @override
  int get hashCode => Object.hash(kind, count);

  @override
  String toString() => switch (kind) {
    HomeWidgetStatusKind.loading => 'HomeWidgetStatus(loading)',
    HomeWidgetStatusKind.unknown => 'HomeWidgetStatus(unknown)',
    HomeWidgetStatusKind.installed => 'HomeWidgetStatus(installed: $count)',
  };
}

/// Owns refresh of [HomeWidgetInstalledStatus] for one tile.
///
/// A generation counter guards every await: [invalidate] (gate
/// flip: Kids/incognito/identity change) and each new
/// [refresh] supersede any check still in flight, so a stale
/// count from before the flip can never land on screen after
/// it. [dispose] drops late answers the same way.
///
/// The loader is expected to be the fail-closed
/// `HomeWidgetPinService.installedContinueCount`; a loader
/// that throws anyway is reported as unknown, never zero and
/// never a crash.
class HomeWidgetStatusController {
  HomeWidgetStatusController({
    required Future<int?> Function() load,
    void Function()? onChanged,
  }) : _load = load,
       _onChanged = onChanged;

  final Future<int?> Function() _load;
  final void Function()? _onChanged;

  HomeWidgetInstalledStatus _status =
      const HomeWidgetInstalledStatus.loading();
  int _generation = 0;
  bool _disposed = false;

  HomeWidgetInstalledStatus get status => _status;

  /// Drops the current answer back to loading and supersedes
  /// any in-flight check. Call on every gate flip so a count
  /// earned under the old identity/profile/incognito state is
  /// never displayed under the new one.
  void invalidate() {
    if (_disposed) return;
    _generation++;
    _set(const HomeWidgetInstalledStatus.loading());
  }

  /// Re-checks the installed count. Safe to call on screen
  /// entry, app resume (returning from the launcher pin
  /// dialog), and after a pin request. Overlapping calls are
  /// generation-guarded: only the newest answer applies.
  Future<void> refresh() async {
    if (_disposed) return;
    final generation = ++_generation;
    int? count;
    try {
      count = await _load();
    } catch (_) {
      count = null;
    }
    if (_disposed || generation != _generation) return;
    _set(HomeWidgetInstalledStatus.fromCount(count));
  }

  void dispose() {
    _disposed = true;
    _generation++;
  }

  void _set(HomeWidgetInstalledStatus next) {
    if (_status == next) return;
    _status = next;
    _onChanged?.call();
  }
}
