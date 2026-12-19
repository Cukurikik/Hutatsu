import 'dart:async';

/// Wipe token/cache saat logout (audit A2).
///
/// Kontrak fail-closed dan jujur:
/// - SEMUA langkah dijalankan walau langkah sebelumnya gagal, supaya
///   satu store rusak tidak meninggalkan data akun sebelumnya.
/// - Laporan hanya [LogoutWipeReport.isClean] bila setiap langkah
///   sukses; kegagalan sebagian disebut namanya, tidak pernah
///   diklaim bersih.
/// - Langkah yang menggantung dibatasi timeout dan dilaporkan gagal,
///   bukan menunggu selamanya.
enum WipeCategory { session, accountCache, syncState, notification }

class WipeStep {
  const WipeStep({
    required this.name,
    required this.category,
    required this.run,
  });

  final String name;
  final WipeCategory category;
  final Future<void> Function() run;
}

class WipeStepResult {
  const WipeStepResult({required this.name, required this.ok, this.error});

  final String name;
  final bool ok;

  /// Jenis kegagalan saja (tanpa isi token/data).
  final String? error;
}

class LogoutWipeReport {
  const LogoutWipeReport(this.results);

  final List<WipeStepResult> results;

  bool get isClean => results.every((r) => r.ok);

  List<String> get failedSteps => [
    for (final r in results)
      if (!r.ok) r.name,
  ];

  /// Ringkasan aman untuk log/UI: nama langkah saja.
  String get summary => isClean
      ? 'logout-wipe:clean(${results.length})'
      : 'logout-wipe:partial(failed=${failedSteps.join(',')})';
}

class LogoutWipeRunner {
  const LogoutWipeRunner({
    this.stepTimeout = const Duration(seconds: 20),
  });

  final Duration stepTimeout;

  Future<LogoutWipeReport> run(List<WipeStep> steps) async {
    final results = <WipeStepResult>[];
    for (final step in steps) {
      try {
        await step.run().timeout(stepTimeout);
        results.add(WipeStepResult(name: step.name, ok: true));
      } catch (error) {
        results.add(
          WipeStepResult(
            name: step.name,
            ok: false,
            error: error.runtimeType.toString(),
          ),
        );
      }
    }
    return LogoutWipeReport(results);
  }
}
