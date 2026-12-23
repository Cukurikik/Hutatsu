// Shim: definisi pindah ke core/messenger (daun, hanya flutter)
// agar logging tidak mengimpor ui/notify (pasangan
// logging<->ui putus, RB6 isi ulang 22). Importir lama tetap.
export 'package:hutatsu/core/messenger/global_messenger.dart';
