import '../mihon/mihon_source_info.dart';

/// Novel source descriptor from the IReader bridge. Same wire shape
/// as Mihon (`id/name/lang/nsfw/pkg/baseUrl/headers/version/
/// versionCode`), so the type is reused, not duplicated.
typedef IReaderSourceInfo = MihonSourceInfo;
