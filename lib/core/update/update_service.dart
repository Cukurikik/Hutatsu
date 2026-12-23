// Moved to core/network (RB6 isi ulang 18): the update service
// rides the network client; mangayomi/lnreader importing it from
// update closed the mangayomi<->update and update<->lnreader
// cycles. This shim keeps existing update importers unchanged.
export '../network/update_service.dart';
