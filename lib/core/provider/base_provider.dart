// Shim: definisi pindah ke core/models (hanya mengimpor models/
// types) agar aniyomi tidak mengimpor provider (pasangan
// aniyomi<->provider putus, RB6 isi ulang 24). Importir lama tetap.
export 'package:hutatsu/core/models/base_provider.dart';
