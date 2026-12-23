// Log-report context lookups (RB6 isi ulang 21).
//
// log_report_service (core/logging) only needed two values out of
// core/repository and core/mode: the pickable source ids and the
// content-mode name. Importing those modules from logging closed
// the logging<->repository and mode<->logging cycles (repository
// and mode both import logging/error_reporting). The lookups live
// here instead: diagnostics imports repository/mode/locator, and
// neither repository nor mode imports diagnostics, so both edges
// stay one-way. Failures propagate to the caller, whose put()
// already omits a field whose builder throws.
import '../locator/service_locator.dart';
import '../mode/content_mode_cubit.dart';
import '../repository/source_repository.dart';
import '../types/id_url_types.dart';

/// Ids of the sources the user can pick, for the X-Sources header.
List<EntityId> pickableSourceIds() =>
    sl<SourceRepository>().pickableSources.map((s) => s.id).toList();

/// Current content-mode name, for the X-Mode header.
String contentModeName() => sl<ContentModeCubit>().state.name;
