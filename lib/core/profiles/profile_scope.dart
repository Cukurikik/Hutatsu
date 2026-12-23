// Moved to core/identity (RB6 isi ulang 18): profile scope is a
// leaf over hive/types; stats importing it from profiles closed
// the stats<->profiles cycle. This shim keeps existing profiles
// importers working unchanged.
export '../identity/profile_scope.dart';
