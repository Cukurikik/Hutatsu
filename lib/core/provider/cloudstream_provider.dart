/// CloudStream plugin sources: channel bridge, catalog models,
/// per-source provider, repo grouping and the installed-source
/// manager. Split into focused libraries (P10 god-file wave);
/// this barrel keeps every existing import working unchanged.
library;

export 'cloudstream_channel.dart';
export 'cloudstream_manager.dart';
export 'cloudstream_models.dart';
export 'cloudstream_repo_groups.dart';
export 'cloudstream_source.dart';
