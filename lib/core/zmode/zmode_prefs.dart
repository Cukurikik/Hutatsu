// Moved to core/prefs (RB6 isi ulang 18): zmode prefs are a leaf
// over hive; logging importing them from zmode closed the
// zmode<->logging cycle. This shim keeps existing zmode
// importers working unchanged.
export '../prefs/zmode_prefs.dart';
