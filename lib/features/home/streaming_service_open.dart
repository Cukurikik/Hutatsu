import 'dart:async';

import '../../core/metadata/streaming_service.dart';
import '../../core/models/home_section.dart';
import '../../core/models/media_item.dart';
import '../../core/zmode/tmdb_catalogue.dart';
import '../../core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Opens one streaming service's catalogue from the home rail,
/// shared by the phone and TV homes (RB4 siklus 36, jarum
/// review35 sisa penulis). The two homes each carried an
/// identical copy that swallowed the first-page fetch error
/// into `first = []` and pushed an empty grid — a fake
/// "no results" whose load-more would then request page 2 past
/// the failed page 1 — with no busy guard (double tap fetched
/// and pushed twice), no deadline (a hung fetch made the tap
/// dead forever) and no catch around the push.
///
/// One opener per home state: [open] is busy-guarded across the
/// fetch AND the push, the fetch is deadline-bound, and every
/// failure surfaces through `showError` instead of pushing an
/// empty grid. Deadline boundary mirrors the streaming
/// services screen (siklus 34/35): Future.timeout does not
/// cancel the fetch underneath (the browseMore chain takes no
/// CancelToken, core papan item); a late result is discarded,
/// never pushed. Busy still releases at the deadline while
/// that stale fetch may run on underneath, so a retry can run
/// concurrently with it — holding busy until the stale fetch
/// settled would make the tap dead again on a true hang. The
/// late result/error is discarded either way (pinned siklus
/// 37, jarum review36).
class StreamingServiceOpener {
  bool _busy = false;

  /// True while an open is in flight (fetch or pushed route).
  bool get busy => _busy;

  Future<void> open({
    required StreamingService service,
    required Future<List<MediaItem>> Function(BrowseMore more) fetchFirst,
    required Future<void> Function(List<MediaItem> first, BrowseMore more)
    push,
    required void Function() showError,
    required bool Function() isMounted,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (_busy) return;
    _busy = true;
    try {
      final more = BrowseMore(
        sourceId: ZmodeIds.sourceId,
        kind: 'zm_video',
        categoryId: CategoryId(TmdbCatalogue.wpRowId(ProviderId(service.id))),
      );
      final List<MediaItem> first;
      try {
        first = await fetchFirst(more).timeout(timeout);
      } catch (_) {
        // Honest error, no empty grid: the user stays on home
        // and can tap again instead of paging past a failed
        // first page.
        showError();
        return;
      }
      if (!isMounted()) return;
      try {
        await push(first, more);
      } catch (_) {
        showError();
      }
    } finally {
      _busy = false;
    }
  }
}
