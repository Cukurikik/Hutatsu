import 'dart:async';

import 'package:flutter/foundation.dart';

/// Listener/subscription yang dipasang selama `initDependencies`.
///
/// Boot bisa menjalankan ulang seluruh init sesudah kegagalan (Retry/
/// Lanjutkan di splash, Try again di layar error): container GetIt
/// di-reset, tetapi listener yang menempel pada notifier statis
/// (IncognitoMode, PlaybackPrefs.*Changes, LocaleController, opt-out
/// Firebase, ...) dan subscription stream tidak ikut terlepas, jadi
/// tiap retry menumpuk satu salinan lagi dan satu perubahan memicu
/// sync berkali-kali dengan closure basi.
///
/// Semua pemasangan listener di injector wajib lewat
/// [InitListenable.addInitListener] / [InitStream.listenInit] agar
/// tercatat di sini. `runDependencyInitOnce` memanggil
/// [clearInitListeners] sebelum run baru dan saat run gagal, jadi
/// sesudah retry berapa kali pun tepat satu salinan yang hidup.
final List<void Function()> _removers = <void Function()>[];

/// Jumlah listener/subscription init yang sedang tercatat (test).
@visibleForTesting
int get initListenerCountForTest => _removers.length;

/// Lepas semua listener/subscription yang dipasang run init
/// sebelumnya. Aman dipanggil berulang; pelepas yang throw tidak
/// boleh menghalangi pelepas berikutnya maupun error boot asli.
void clearInitListeners() {
  final removers = List<void Function()>.of(_removers);
  _removers.clear();
  for (final remove in removers) {
    try {
      remove();
    } catch (_) {}
  }
}

extension InitListenable on Listenable {
  /// Seperti [Listenable.addListener], tetapi pelepasnya tercatat
  /// untuk [clearInitListeners].
  void addInitListener(VoidCallback listener) {
    addListener(listener);
    _removers.add(() => removeListener(listener));
  }
}

extension InitStream<T> on Stream<T> {
  /// Seperti [Stream.listen], tetapi subscription-nya tercatat
  /// untuk [clearInitListeners] (dibatalkan saat retry/gagal).
  StreamSubscription<T> listenInit(
    void Function(T event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final subscription = listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
    _removers.add(() => unawaited(subscription.cancel()));
    return subscription;
  }
}
