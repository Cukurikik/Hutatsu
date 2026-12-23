// Service locator bersama (RB6 isi ulang 7).
//
// `sl` dulu didefinisikan di core/di/injector_init_once.dart dan
// di-re-export injector.dart, sehingga setiap modul yang hanya
// butuh locator (mis. 6 file core/playback) terpaksa mengimpor
// composition root core/di dan membentuk pasangan bidirectional
// core/di<->core/playback (18 lawan 6). Locator sekarang modul
// daun sendiri: tidak mengimpor apa pun dari lib/, jadi di dan
// playback sama-sama menunjuk ke sini tanpa siklus.
import 'package:get_it/get_it.dart';

final GetIt sl = GetIt.instance;
