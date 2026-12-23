// Moved to core/subscriptions (RB6 isi ulang 18): the store is a
// leaf over hive/mode/time; background/download importing it
// from notify closed the background<->notify and
// notify<->download cycles. This shim keeps existing notify
// importers working unchanged.
export '../subscriptions/subscription_store.dart';
