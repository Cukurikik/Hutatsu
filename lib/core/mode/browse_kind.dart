import '../identity/zmode_ids.dart';
import '../prefs/zmode_prefs.dart';
import 'content_mode.dart';

/// The catalogue kind to browse: the content mode, with Movie/TV split out of
/// `anime` by the stream kind. Pure, so it is unit-testable.
///
/// Moved from core/zmode/zmode_module (RB6 isi ulang 23): it only needs
/// ContentMode + ZKind + StreamKind, and core/ui/source_switcher importing
/// zmode_module for it closed the ui<->zmode cycle (zmode_module reads
/// categorizedSources from source_switcher). zmode_module re-exports this
/// so existing importers keep working unchanged.
ZKind browseKindFor(ContentMode mode, StreamKind stream) => switch (mode) {
  ContentMode.manga => ZKind.manga,
  ContentMode.novel => ZKind.novel,
  ContentMode.anime => stream == StreamKind.movie ? ZKind.movie : ZKind.anime,
};
