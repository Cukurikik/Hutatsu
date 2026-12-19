/// UI picker impor berkas danmaku lokal — fail-closed, sesi saja.
///
/// Sheet ini adalah seam UI di atas modul impor lokal
/// (`danmaku_local_import.dart` + `danmaku_local_import_file.dart`):
/// user memilih berkas `.xml`/`.json` miliknya sendiri lewat
/// file_picker yang sama dengan picker subtitle, berkas dibaca lokal,
/// tidak diunggah, tidak dipersist, dan nama/path/isi berkas tidak
/// pernah ditampilkan atau di-log.
///
/// Yang dikunci UI ini:
/// - Opt-in dan pengakuan hak adalah toggle per pembukaan sheet,
///   default mati, tidak dipersist. Picker tidak bisa dibuka sebelum
///   keduanya menyala.
/// - Gate identitas (termuat + bukan Anak + incognito mati) dan gate
///   tampil (konten terbukti aman atau toggle 18+) dicek ulang dari
///   provider segar sebelum picker dibuka, sesudah picker kembali
///   (berkas belum dibaca), dan sesudah impor selesai. Gate yang
///   menutup di tengah jalan membuang hasil impor.
/// - Impor terikat identitas pemilik sesi: ganti akun/profil membuang
///   impor lama, episode lain tidak menerima item.
/// - Registry provider produksi tetap kosong; overlay membaca item
///   lewat [DanmakuImportSession.itemsForOverlay] dengan persetujuan
///   (opt-in + pengakuan hak) yang dicatat sesi saat impor berhasil.
library;

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'danmaku_local_import.dart';
import 'danmaku_local_import_file.dart';

/// Provider snapshot gate segar (identitas/Anak/incognito/NSFW dibaca
/// ulang tiap panggilan; opt-in + pengakuan hak diisi sheet ini).
typedef DanmakuImportGateProvider = DanmakuImportGateContext Function();

/// Pemilih path berkas; null berarti user membatalkan. Di-inject di
/// test supaya picker platform tidak pernah dibuka.
typedef DanmakuFilePathPicker = Future<String?> Function();

/// Picker produksi: hanya `.xml`/`.json`, sama seperti ekstensi yang
/// diterima pembaca disk. Path tidak ditampilkan ke UI.
Future<String?> pickDanmakuLocalFilePath() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const <String>['xml', 'json'],
  );
  return file?.path;
}

/// True bila bagian identitas gate terbuka (termuat, bukan Anak,
/// incognito mati), tanpa opt-in/pengakuan hak/tampil.
bool danmakuIdentityGateOpen(DanmakuImportGateContext gate) =>
    gate.identityLoaded && !gate.isKidsProfile && !gate.incognito;

/// Kunci episode sesi impor/overlay: sumber + judul + episode.
/// Picker dan overlay WAJIB memakai kunci yang sama persis, kalau
/// tidak overlay menganggap episode berganti dan membuang impor.
String danmakuEpisodeKey({
  required String sourceId,
  required String? showUrl,
  required String episodeId,
}) => '$sourceId:${showUrl ?? ''}:$episodeId';

/// Sesi impor danmaku lokal: satu store memori terikat pemilik.
///
/// [shared] adalah sesi aplikasi; overlay membaca dari sini. Test
/// membuat instance sendiri supaya tidak saling mencemari.
class DanmakuImportSession extends ChangeNotifier {
  DanmakuImportSession();

  static final DanmakuImportSession shared = DanmakuImportSession();

  final DanmakuLocalImportStore store = DanmakuLocalImportStore();
  String? _ownerKey;
  String? _episodeKey;
  bool _optIn = false;
  bool _rights = false;
  bool _notifyQueued = false;

  bool get hasImport => store.hasImport;

  /// Persetujuan sesi yang tercatat saat impor berhasil; overlay
  /// menggabungkannya dengan snapshot gate segar tiap build.
  bool get optInEnabled => _optIn;
  bool get rightsAcknowledged => _rights;

  /// Episode pemilik impor saat ini; null bila tidak ada impor.
  String? get importedEpisodeKey => hasImport ? _episodeKey : null;

  void _notifySoon() {
    // Ditunda ke microtask: sesi bisa dibersihkan di tengah build
    // overlay (gate menutup), dan notify sinkron saat itu akan
    // memicu setState di tengah build.
    if (_notifyQueued) return;
    _notifyQueued = true;
    scheduleMicrotask(() {
      _notifyQueued = false;
      notifyListeners();
    });
  }

  /// Ikat sesi ke [ownerKey]. Pemilik berganti atau gate identitas
  /// tertutup membuang impor lama (fail-closed, tidak dihidupkan lagi
  /// saat gate membuka kembali). Mengembalikan true bila sesi boleh
  /// dipakai pemilik ini sekarang.
  bool bind({
    required String ownerKey,
    required DanmakuImportGateContext gate,
  }) {
    if (!danmakuIdentityGateOpen(gate) || ownerKey.isEmpty) {
      clear();
      return false;
    }
    if (_ownerKey != null && _ownerKey != ownerKey) {
      _clearImport();
    }
    _ownerKey = ownerKey;
    return true;
  }

  /// Catat persetujuan sesudah impor berhasil untuk [episodeKey].
  /// Gate tampil tertutup pada saat pencatatan membuang impor:
  /// persetujuan tidak pernah dicatat untuk gate yang tertutup.
  bool recordImport({
    required String ownerKey,
    required String episodeKey,
    required DanmakuImportGateContext gate,
  }) {
    if (!gate.canShow || !bind(ownerKey: ownerKey, gate: gate)) {
      clear();
      return false;
    }
    _episodeKey = episodeKey;
    _optIn = gate.optInEnabled;
    _rights = gate.rightsAcknowledged;
    _notifySoon();
    return true;
  }

  /// Item untuk overlay; kosong + impor dibuang bila pemilik tidak
  /// cocok atau gate tampil tertutup (lihat store). [gate] adalah
  /// snapshot segar identitas/Anak/incognito/18+; opt-in dan
  /// pengakuan hak diambil dari persetujuan sesi tercatat, jadi
  /// impor tanpa persetujuan tercatat tidak pernah tampil.
  List<DanmakuLocalItem> itemsFor({
    required String ownerKey,
    required String episodeKey,
    required DanmakuImportGateContext gate,
  }) {
    if (!bind(ownerKey: ownerKey, gate: gate)) {
      return const <DanmakuLocalItem>[];
    }
    return store.itemsFor(episodeKey: episodeKey, gate: gate);
  }

  /// Jalur overlay: sama seperti [itemsFor] tetapi gate efektif
  /// dibangun dari snapshot segar + persetujuan sesi, dan episode
  /// yang berganti dari episode impor membuang impor (bukan sekadar
  /// menyembunyikannya sampai episode lama dibuka lagi).
  List<DanmakuLocalItem> itemsForOverlay({
    required String ownerKey,
    required String episodeKey,
    required DanmakuImportGateContext gate,
  }) {
    if (!bind(ownerKey: ownerKey, gate: gate)) {
      return const <DanmakuLocalItem>[];
    }
    if (!hasImport) return const <DanmakuLocalItem>[];
    if (_episodeKey != episodeKey) {
      _clearImport();
      return const <DanmakuLocalItem>[];
    }
    final effective = DanmakuImportGateContext(
      identityLoaded: gate.identityLoaded,
      isKidsProfile: gate.isKidsProfile,
      incognito: gate.incognito,
      optInEnabled: _optIn,
      rightsAcknowledged: _rights,
      contentProvenSafe: gate.contentProvenSafe,
      adultToggleEnabled: gate.adultToggleEnabled,
    );
    if (!effective.canShow) {
      _clearImport();
      return const <DanmakuLocalItem>[];
    }
    return store.itemsFor(episodeKey: episodeKey, gate: effective);
  }

  /// Buang impor hanya bila ia milik [episodeKey] (dispose player
  /// episode lain tidak membunuh impor sesi ini).
  void clearIfEpisode(String episodeKey) {
    if (hasImport && _episodeKey == episodeKey) _clearImport();
  }

  void _clearImport() {
    final had = hasImport || _optIn || _rights || _episodeKey != null;
    store.clear();
    _episodeKey = null;
    _optIn = false;
    _rights = false;
    if (had) _notifySoon();
  }

  void clear() {
    _ownerKey = null;
    _clearImport();
  }
}

/// Sheet picker impor danmaku lokal untuk satu episode.
class DanmakuImportPickerSheet extends StatefulWidget {
  const DanmakuImportPickerSheet({
    super.key,
    required this.episodeKey,
    required this.ownerKey,
    required this.gateProvider,
    this.session,
    this.filePicker = pickDanmakuLocalFilePath,
    this.gateListenable,
    this.onImported,
    this.onCleared,
  });

  /// Kunci episode sesi (sumber + judul + episode); bukan URL rahasia.
  final String episodeKey;

  /// Identitas pemilik sesi (akun + profil); ganti pemilik = buang.
  final String ownerKey;

  /// Snapshot gate segar; opt-in/pengakuan hak dari sheet ini.
  final DanmakuImportGateProvider gateProvider;

  /// Sesi impor; default [DanmakuImportSession.shared].
  final DanmakuImportSession? session;

  final DanmakuFilePathPicker filePicker;

  /// Berubah saat identitas/Anak/incognito berubah; sheet mengecek
  /// ulang gate dan membuang impor bila gate menutup.
  final Listenable? gateListenable;

  final ValueChanged<DanmakuLocalImportResult>? onImported;
  final VoidCallback? onCleared;

  @override
  State<DanmakuImportPickerSheet> createState() =>
      DanmakuImportPickerSheetState();
}

class DanmakuImportPickerSheetState extends State<DanmakuImportPickerSheet> {
  bool _optIn = false;
  bool _rights = false;
  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  DanmakuImportSession get _session =>
      widget.session ?? DanmakuImportSession.shared;

  DanmakuImportGateContext _effectiveGate() {
    final base = widget.gateProvider();
    return DanmakuImportGateContext(
      identityLoaded: base.identityLoaded,
      isKidsProfile: base.isKidsProfile,
      incognito: base.incognito,
      optInEnabled: _optIn,
      rightsAcknowledged: _rights,
      contentProvenSafe: base.contentProvenSafe,
      adultToggleEnabled: base.adultToggleEnabled,
    );
  }

  @override
  void initState() {
    super.initState();
    _session.bind(ownerKey: widget.ownerKey, gate: widget.gateProvider());
    // Impor yang sedang tampil untuk episode ini: toggle mencerminkan
    // persetujuan tercatat, dan mematikannya membuang impor.
    if (_session.importedEpisodeKey == widget.episodeKey) {
      _optIn = _session.optInEnabled;
      _rights = _session.rightsAcknowledged;
    }
    widget.gateListenable?.addListener(_onGateChanged);
  }

  @override
  void dispose() {
    widget.gateListenable?.removeListener(_onGateChanged);
    super.dispose();
  }

  void _onGateChanged() {
    final gate = widget.gateProvider();
    final usable = _session.bind(ownerKey: widget.ownerKey, gate: gate);
    if (!mounted) return;
    setState(() {
      if (!usable) {
        // Gate menutup: opt-in/pengakuan hak ikut direset supaya
        // membuka lagi butuh persetujuan eksplisit baru.
        _optIn = false;
        _rights = false;
        _status = 'Danmaku import is unavailable right now.';
        _statusIsError = true;
      }
    });
  }

  String _errorText(DanmakuLocalImportError error) => switch (error) {
    DanmakuLocalImportError.tooLarge =>
      'That file is too large to import.',
    DanmakuLocalImportError.notUtf8 =>
      'That file is not readable text (UTF-8).',
    DanmakuLocalImportError.unsupportedFormat =>
      'Choose a danmaku .xml or .json file.',
    DanmakuLocalImportError.unsafeXml =>
      'That XML file was rejected for safety.',
    DanmakuLocalImportError.malformed =>
      'That file could not be read as danmaku.',
  };

  Future<void> _pick() async {
    if (_busy) return;
    // Gate segar sebelum picker platform dibuka sama sekali.
    if (!_effectiveGate().canShow ||
        !_session.bind(
          ownerKey: widget.ownerKey,
          gate: widget.gateProvider(),
        )) {
      setState(() {
        _status = 'Danmaku import is unavailable right now.';
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final path = await widget.filePicker();
      if (!mounted) return;
      if (path == null || path.isEmpty) {
        setState(() {
          _status = 'Import cancelled.';
          _statusIsError = false;
        });
        return;
      }
      // Gate dicek ulang sesudah picker kembali, sebelum berkas
      // dibaca: profil/incognito bisa berubah selama picker terbuka.
      final gate = _effectiveGate();
      if (!gate.canShow ||
          !_session.bind(ownerKey: widget.ownerKey, gate: gate)) {
        _session.clear();
        setState(() {
          _optIn = false;
          _rights = false;
          _status = 'Danmaku import is unavailable right now.';
          _statusIsError = true;
        });
        return;
      }
      final result = await importDanmakuLocalFile(
        path: path,
        episodeKey: widget.episodeKey,
        gate: gate,
        store: _session.store,
      );
      if (!mounted) return;
      // Gate menutup selama berkas dibaca: buang hasil, jangan tampil.
      final after = _effectiveGate();
      if (!after.canShow ||
          !_session.bind(ownerKey: widget.ownerKey, gate: after)) {
        _session.clear();
        setState(() {
          _optIn = false;
          _rights = false;
          _status = 'Danmaku import is unavailable right now.';
          _statusIsError = true;
        });
        return;
      }
      // Catat persetujuan sesi supaya overlay boleh menampilkan;
      // gate yang menutup tepat di sini membuang impor lagi.
      if (!_session.recordImport(
        ownerKey: widget.ownerKey,
        episodeKey: widget.episodeKey,
        gate: after,
      )) {
        setState(() {
          _optIn = false;
          _rights = false;
          _status = 'Danmaku import is unavailable right now.';
          _statusIsError = true;
        });
        return;
      }
      setState(() {
        _status = result.items.isEmpty
            ? 'No usable comments were found in that file.'
            : 'Imported ${result.items.length} comments for this '
                  'episode session only.'
                  '${result.truncated ? ' The file was trimmed to the safety limit.' : ''}';
        _statusIsError = result.items.isEmpty;
      });
      widget.onImported?.call(result);
    } on DanmakuLocalImportException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _errorText(e.error);
        _statusIsError = true;
      });
    } on StateError {
      if (!mounted) return;
      _session.clear();
      setState(() {
        _optIn = false;
        _rights = false;
        _status = 'Danmaku import is unavailable right now.';
        _statusIsError = true;
      });
    } catch (_) {
      // Tanpa detail exception: path/isi berkas tidak bocor ke UI/log.
      if (!mounted) return;
      setState(() {
        _status = 'That file could not be imported.';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clear() {
    _session.clear();
    setState(() {
      _status = 'Imported danmaku cleared.';
      _statusIsError = false;
    });
    widget.onCleared?.call();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.gateProvider();
    final identityOpen = danmakuIdentityGateOpen(base);
    final gate = _effectiveGate();
    final theme = Theme.of(context);
    return SingleChildScrollView(
      child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Import danmaku file',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Choose your own danmaku .xml or .json file. It stays on '
            'this device for this episode session only: nothing is '
            'uploaded or saved.',
          ),
          if (!identityOpen) ...[
            const SizedBox(height: 12),
            const Text(
              'Danmaku import is unavailable for this profile or '
              'while incognito is on.',
              key: Key('danmaku-import-gate-closed'),
            ),
          ],
          SwitchListTile(
            key: const Key('danmaku-import-opt-in'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Show imported danmaku'),
            value: _optIn,
            onChanged: identityOpen && !_busy
                ? (value) {
                    setState(() => _optIn = value);
                    if (!value &&
                        _session.importedEpisodeKey ==
                            widget.episodeKey) {
                      _session.clear();
                      widget.onCleared?.call();
                    }
                  }
                : null,
          ),
          CheckboxListTile(
            key: const Key('danmaku-import-rights'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'This is my file and I have the right to use it.',
            ),
            value: _rights,
            onChanged: identityOpen && !_busy
                ? (value) {
                    setState(() => _rights = value ?? false);
                    if (!(value ?? false) &&
                        _session.importedEpisodeKey ==
                            widget.episodeKey) {
                      _session.clear();
                      widget.onCleared?.call();
                    }
                  }
                : null,
          ),
          if (identityOpen &&
              _optIn &&
              _rights &&
              !gate.canShow) ...[
            const SizedBox(height: 4),
            const Text(
              'Imported comments stay hidden until the adult-content '
              'toggle is on, because this file is not verified safe.',
              key: Key('danmaku-import-nsfw-closed'),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('danmaku-import-pick'),
            onPressed: gate.canShow && !_busy ? _pick : null,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.upload_file),
            label: Text(_busy ? 'Importing…' : 'Choose file…'),
          ),
          if (_session.hasImport)
            TextButton(
              key: const Key('danmaku-import-clear'),
              onPressed: _busy ? null : _clear,
              child: const Text('Clear imported danmaku'),
            ),
          if (_status != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                _status!,
                key: const Key('danmaku-import-status'),
                style: TextStyle(
                  color: _statusIsError
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }
}
