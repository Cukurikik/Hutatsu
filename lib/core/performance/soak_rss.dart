// Current process RSS in bytes, or 0 where the platform cannot
// report it. Conditional so web builds never import dart:io.
export 'soak_rss_stub.dart' if (dart.library.io) 'soak_rss_io.dart';
