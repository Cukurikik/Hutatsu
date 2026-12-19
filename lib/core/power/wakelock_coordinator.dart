import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// P6 audit baterai/wakelock: satu-satunya pemilik toggle wakelock global.
///
/// Sebelumnya lima permukaan (player ponsel, player DRM, player TV Exo,
/// reader manga, reader novel) memanggil `WakelockPlus.enable/disable`
/// langsung. Toggle itu global dan bukan refcount: reader yang ditutup
/// mematikan wakelock player yang masih memutar di bawahnya, player yang
/// jeda mematikan wakelock reader, dan seterusnya — layar bisa tidur di
/// tengah putar/baca, atau sebaliknya tetap menyala tanpa pemilik.
///
/// Koordinator ini refcount per pemilik (token identitas, biasanya State):
/// platform hanya di-enable saat pemilik pertama datang dan hanya
/// di-disable saat pemilik terakhir pergi. Pemilik wajib [release] di
/// dispose; [setWanted] idempoten untuk perubahan pref/playing.
class WakelockCoordinator {
  WakelockCoordinator({
    Future<void> Function()? enable,
    Future<void> Function()? disable,
  }) : _enable = enable ?? (() => WakelockPlus.enable()),
       _disable = disable ?? (() => WakelockPlus.disable());

  static final WakelockCoordinator instance = WakelockCoordinator();

  final Future<void> Function() _enable;
  final Future<void> Function() _disable;
  final Set<Object> _owners = <Object>{};

  /// Jumlah pemilik yang sedang menahan wakelock (bukti test/diagnostik).
  int get ownerCount => _owners.length;

  bool get held => _owners.isNotEmpty;

  /// Nyatakan [owner] ingin/tidak ingin layar tetap menyala. Aman dipanggil
  /// berulang dengan nilai sama; hanya transisi 0↔1 yang menyentuh platform.
  void setWanted(Object owner, bool want) {
    final wasHeld = held;
    if (want) {
      _owners.add(owner);
    } else {
      _owners.remove(owner);
    }
    _sync(wasHeld);
  }

  /// Lepas kepemilikan [owner] (dispose). Pemilik lain tidak terganggu.
  void release(Object owner) => setWanted(owner, false);

  void _sync(bool wasHeld) {
    if (held == wasHeld) return;
    // Best-effort seperti pemanggil lama: kegagalan platform channel tidak
    // boleh menjatuhkan player/reader.
    unawaited((held ? _enable() : _disable()).catchError((_) {}));
  }

  @visibleForTesting
  void resetForTest() {
    _owners.clear();
  }
}
