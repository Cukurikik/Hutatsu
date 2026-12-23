// Moved to core/models (RB6 isi ulang 17): the funnel vocabulary is
// a leaf type over ProviderType; logging/observability importing it
// from analytics closed the analytics<->logging cycle. This shim
// keeps existing analytics importers working unchanged.
export '../models/detail_funnel_types.dart';
