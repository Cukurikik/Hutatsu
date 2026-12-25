import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../app_config.dart';
import '../locator/service_locator.dart';
import '../mode/content_mode.dart';
import '../reading/cbz_image.dart';
import 'chapter_download.dart';
import 'download_prefs.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Hive-backed index of saved manga/novel chapters, plus the on-disk layout
/// they live in.
///
/// Deliberately separate from the `downloads` box: video records carry
/// quality/sub/dub/torrent fields, and nothing about a chapter fits them.
///
/// A chapter is fetched into an app-private staging folder and only published
/// once every page is on disk, so a run that dies can't leave a half chapter
/// reading as complete. Publishing puts it where the "Saving to" line on the
/// Downloads screen says it goes:
///   `Hutatsu/<Show>/<Chapter>.cbz` (manga — a zip of the pages)
///   `Hutatsu/<Show>/<Chapter>/text.html` (novel)
///
/// Manga is packed into a `.cbz` rather than left as loose images for two
/// reasons: the gallery scanner picks up loose pages and floods the user's
/// photos with them, and any comic reader can open a cbz.
/// under the shared Downloads folder, or under a picked drive if the user set
/// one. From Android 10 the app can't write there directly, so pages go in via
/// MediaStore and the resulting paths are recorded on the chapter — see
/// [ChapterDownload.pagePaths].
class ChapterDownloadStore {
  static const String boxName = 'chapter_downloads';

  /// Sibling of the real chapter folder that a download writes into. It's
  /// renamed into place once the whole chapter is on disk, so an app killed
  /// mid-run can never leave a half chapter that reads as complete.
  static const String partSuffix = '.part';

  static const String textFile = 'text.html';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  /// The box if it is open in a readable spelling, else null.
  /// A download unwinding after cancel/shutdown can race the
  /// box closing under it; that race must be a quiet no-op,
  /// not a HiveError escaping into an already-finished
  /// operation (the splash-style prefs guard is the same
  /// pattern). A box already open as a foreign typed box
  /// (`Box<String>` and friends) is the same quiet no-op: a
  /// plain `Hive.box<Map>(boxName)` then throws HiveError,
  /// aborting every read/write below despite the fail-closed
  /// defaults documented on them. Only the
  /// Map/dynamic/Object?/Object spellings are read or
  /// written, non-Map values are filtered out, and a
  /// foreign/closed box is left untouched (fail-closed:
  /// empty defaults on read, zero-write on write).
  _ChapterBox? get _openBoxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return _ChapterBox(Hive.box<Map>(boxName));
    } on HiveError {
      // Fall through to the dynamic/Object spellings.
    }
    try {
      return _ChapterBox(Hive.box<dynamic>(boxName));
    } on HiveError {
      // Fall through.
    }
    try {
      return _ChapterBox(Hive.box<Object?>(boxName));
    } on HiveError {
      // Fall through.
    }
    try {
      return _ChapterBox(Hive.box<Object>(boxName));
    } on HiveError {
      return null;
    }
  }

  /// Bumped on every successful add/update/delete, shared across
  /// instances. A revision notifier instead of the box's own
  /// listenable: that one throws when the box is closed, which
  /// is exactly the shutdown race the guards below exist for.
  /// Builders read through [all] anyway, never the box value.
  static final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  /// Notifies the downloads screen on any add/update/delete.
  /// Safe to call with the box closed.
  ValueListenable<int> listenable() => _revision;

  /// Parsed records, newest first.
  ///
  /// Cached, because this deserialises and sorts the whole box and the
  /// downloads screen asks for it on every rebuild — with a few thousand saved
  /// chapters that was the screen's entire frame budget. Every write below
  /// drops the cache, and writes are the only way the box changes.
  List<ChapterDownload> all() {
    final box = _openBoxOrNull;
    if (box == null) {
      _cache = null;
      _cacheBox = null;
      return const [];
    }
    final cached = _cache;
    // The cache is shared across instances and tied to the box
    // instance it was parsed from: a write through any store
    // instance drops it, and a closed/reopened box (shutdown,
    // tests) never serves the previous box's records.
    if (cached != null && identical(_cacheBox, box.token)) return cached;
    final out = box.values
        .map(ChapterDownload.fromJson)
        .whereType<ChapterDownload>()
        .toList();
    _cacheBox = box.token;
    return _cache = List.unmodifiable(
      stableSorted<ChapterDownload>(
        out,
        ((ChapterDownload a, ChapterDownload b) =>
                b.createdAt.compareTo(a.createdAt))
            .thenBy((d) => d.showTitle.toLowerCase())
            .thenBy((d) => d.chapterTitle.toLowerCase())
            .thenBy((d) => d.id),
      ),
    );
  }

  static List<ChapterDownload>? _cache;
  static Object? _cacheBox;

  /// Serializes put/putAll/remove across instances: a remove
  /// deleting files must not interleave with a put of the same
  /// id recreating the record (or vice versa), which could
  /// leave a live record pointing at deleted files or delete a
  /// freshly written record.
  static Future<void> _mutationTail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() body) {
    final run = _mutationTail.then((_) => body());
    _mutationTail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Counts without building the parsed list — the Downloads screen only wants
  /// two numbers, and reading the raw maps skips a few thousand `fromJson`.
  int countDone(ContentMode mode) {
    final box = _openBoxOrNull;
    if (box == null) return 0;
    final name = mode.name;
    var n = 0;
    for (final raw in box.values) {
      if (raw['status'] == 'done' && raw['mode'] == name) n++;
    }
    return n;
  }

  @visibleForTesting
  void invalidateCache() {
    _cache = null;
    _cacheBox = null;
  }

  ChapterDownload? get(EntityId id) {
    final box = _openBoxOrNull;
    if (box == null) return null;
    return ChapterDownload.fromJson(box.get(id));
  }

  /// True only for a chapter that finished — a queued or failed one still has
  /// a record, but nothing readable behind it.
  bool isDownloaded(SourceId sourceId, ChapterUrl chapterUrl) =>
      get(EntityId(ChapterDownload.idFor(sourceId, chapterUrl)))?.status ==
      ChapterDownloadStatus.done;

  /// False when the box was closed (shutdown/cancel unwind) and
  /// the record was NOT saved — callers must not claim it was.
  /// A real storage error while the box is open still throws.
  Future<bool> put(ChapterDownload d) => _serialized(() async {
    _cache = null;
    _cacheBox = null;
    final box = _openBoxOrNull;
    if (box == null) return false;
    try {
      if (!await box.put(d.id, d.toJson())) return false;
    } on HiveError {
      if (!Hive.isBoxOpen(boxName)) return false;
      rethrow;
    }
    _cache = null;
    _cacheBox = null;
    _revision.value++;
    return true;
  });

  /// One write for a whole batch. Queueing a long series chapter-by-chapter
  /// meant a box write and a listener notify each, which is what made a big
  /// "download all" lock the UI up.
  Future<bool> putAll(List<ChapterDownload> ds) => _serialized(() async {
    _cache = null;
    _cacheBox = null;
    final box = _openBoxOrNull;
    if (box == null) return false;
    try {
      if (!await box.putAll({for (final d in ds) d.id: d.toJson()})) {
        return false;
      }
    } on HiveError {
      if (!Hive.isBoxOpen(boxName)) return false;
      rethrow;
    }
    _cache = null;
    _cacheBox = null;
    _revision.value++;
    return true;
  });

  /// Drops the record and the files. The record goes FIRST,
  /// inside the mutation lock: if the box closes mid-remove the
  /// files are still untouched and the surviving record stays
  /// truthful, and a concurrent put of the same id cannot be
  /// deleted by (or resurrect files under) this remove. File
  /// deletion after the record is best-effort — an orphan folder
  /// is worth less than a record pointing at deleted files.
  /// False when the box is closed before the record delete.
  Future<bool> remove(EntityId id) =>
      _serialized(() => _removeLocked(id));

  /// Like [remove], but only when the row still present is the
  /// record identified by [createdAt]. The identity check runs
  /// inside the mutation lock, so it is atomic against a fresh
  /// re-enqueue's put/putAll: either the fresh row lands first
  /// and this remove skips it (false), or this remove lands
  /// first and the fresh row is written after it. A stale
  /// park/discard owner can therefore never delete a fresh
  /// attempt's row, however the two interleave (re-review4).
  Future<bool> removeIfMatches(
    EntityId id, {
    required int createdAt,
  }) =>
      _serialized(() async {
        final current = get(id);
        if (current == null || current.createdAt != createdAt) {
          return false;
        }
        return _removeLocked(id);
      });

  Future<bool> _removeLocked(EntityId id) async {
    _cache = null;
    _cacheBox = null;
    final box = _openBoxOrNull;
    if (box == null) return false;
    final d = get(id);
    try {
      if (!await box.delete(id)) return false;
    } on HiveError {
      if (!Hive.isBoxOpen(boxName)) return false;
      rethrow;
    }
    _cache = null;
    _cacheBox = null;
    _revision.value++;
    if (d != null) {
      // The reader may still hold the archive open.
      if (d.archivePath != null) releaseCbz();
      for (final p in [...d.pagePaths, ?d.textPath, ?d.archivePath]) {
        try {
          await File(p).delete();
        } catch (_) {
          // Already gone, or the user deleted it themselves. The
          // record is already gone either way.
        }
      }
      final owned = ownedFolder(d);
      if (owned != null) {
        try {
          await deleteDir(owned);
        } catch (_) {
          // Best-effort, like the file deletes above.
        }
      }
      try {
        final dir = await dirFor(d);
        await deleteDir(dir);
        await deleteDir(Directory('${dir.path}$partSuffix'));
      } catch (_) {
        // Staging root unresolvable (path_provider down): the
        // record is already gone; orphan staging is best-effort.
      }
    }
    return true;
  }

  /// The published folder that belongs to this chapter ALONE, or null when it
  /// shares one with other chapters.
  ///
  /// A novel is published to `<Show>/<Chapter>/` and owns it — the html plus
  /// any images saved beside it — so deleting the chapter has to take the
  /// folder, or the pictures are orphaned in the user's Downloads with nothing
  /// left pointing at them. A manga is published as `<Show>/Chapter N.cbz`,
  /// whose parent is the SHOW folder shared with every other chapter; deleting
  /// that would take the whole series with it.
  @visibleForTesting
  static Directory? ownedFolder(ChapterDownload d) =>
      d.mode == ContentMode.novel && d.textPath != null
      ? File(d.textPath!).parent
      : null;

  Future<Directory> dirFor(ChapterDownload d) async {
    final root = await _root();
    return Directory(
      '${root.path}/${safeName(d.sourceId)}/${_hash(WebUrl(d.chapterUrl))}',
    );
  }

  /// Absolute page paths in reading order. Empty when the chapter isn't
  /// downloaded (or is a novel).
  Future<List<String>> localPages(ChapterDownload d) async {
    if (d.mode == ContentMode.novel) return const [];
    final archive = d.archivePath;
    if (archive != null) {
      // Trust the recorded count, but check the archive still holds that many
      // — a half-copied file would otherwise read as a chapter with holes.
      final n = await cbzPageCount(archive);
      if (n == 0) return const [];
      // Arsip setengah tersalin: jumlah halaman harus sama
      // dengan yang tercatat, bukan sekadar tidak kosong.
      if (d.pageCount > 0 && n != d.pageCount) return const [];
      return [for (var i = 0; i < n; i++) cbzUrl(archive, i)];
    }
    if (d.pagePaths.isNotEmpty) {
      // Published chapter. Every page has to still be there — a user who
      // deleted a few from a file manager should get the source's pages, not a
      // chapter with holes in it.
      for (final p in d.pagePaths) {
        if (!await File(p).exists()) return const [];
      }
      return d.pagePaths;
    }
    final dir = await dirFor(d);
    if (!await dir.exists()) return const [];
    final files = (await dir.list().toList())
        .whereType<File>()
        .where((f) => !f.path.endsWith(partSuffix))
        .toList();
    // Names are zero-padded (001, 002 …) so plain string order is page order.
    files.sort((a, b) => a.path.compareTo(b.path));
    // Jalur folder staging sama seperti pagePaths: halaman
    // hilang = chapter berlubang, jangan disajikan offline
    // dengan nomor halaman bergeser diam-diam.
    if (d.pageCount > 0 && files.length != d.pageCount) return const [];
    return files.map((f) => f.path).toList();
  }

  /// Saved chapter HTML, or null when it isn't downloaded.
  Future<String?> localText(ChapterDownload d) async {
    if (d.textPath != null) {
      final saved = File(d.textPath!);
      return await saved.exists() ? saved.readAsString() : null;
    }
    final f = File('${(await dirFor(d)).path}/$textFile');
    return await f.exists() ? f.readAsString() : null;
  }

  /// Move a finished chapter out of staging and into the user's download
  /// folder. Returns the record with the published paths recorded on it, or
  /// unchanged if publishing failed — a chapter that's readable where it
  /// already sits beats one lost to a failed move.
  Future<ChapterDownload> publish(ChapterDownload d, Directory staged) async {
    final files = (await staged.list().toList()).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    if (files.isEmpty) return d;

    final show = '$kDownloadsFolder/${safeName(d.showTitle)}';
    final chapter = safeName(d.chapterTitle);
    // Manga leaves as one archive; a novel is a single html file already.
    final packed = d.mode == ContentMode.novel
        ? files
        : [await zipPages(files, staged, chapter)];
    final sub = d.mode == ContentMode.novel ? '$show/$chapter' : show;

    final drive = _drivePath();
    final moved = <String>[];
    try {
      for (final f in packed) {
        final to = drive != null
            ? await _moveToDrive(f, '$drive/$sub')
            : await FileDownloader().moveFileToSharedStorage(
                f.path,
                SharedStorage.downloads,
                directory: sub,
              );
        if (to == null) throw const FileSystemException('move returned null');
        moved.add(to);
      }
    } catch (e) {
      ErrorReporting.warning(
        '[chapters] keeping ${d.chapterTitle} in app storage — $e');
      // Roll back the half-move so the chapter isn't split across two places.
      for (final m in moved) {
        try {
          await File(m).delete();
        } catch (_) {}
      }
      return d;
    }

    await deleteDir(staged);
    if (d.mode != ContentMode.novel) {
      return d.copyWith(archivePath: moved.first, pageCount: files.length);
    }
    // A novel's chapter images (img_0.jpg, ...) sort before text.html
    // alphabetically, so `moved.first` is no longer safe once a chapter has
    // pictures — pick the actual HTML file by name instead.
    final text = moved.firstWhere(
      (p) => p.endsWith('/$textFile'),
      orElse: () => moved.first,
    );
    return d.copyWith(textPath: text);
  }

  /// Pack a chapter's pages into a `.cbz` beside the staging folder.
  ///
  /// Stored, not deflated — JPEG and WebP are already compressed, so deflating
  /// them burns CPU to save nothing, and stored entries read back as a plain
  /// seek and copy.
  @visibleForTesting
  static Future<File> zipPages(
    List<File> pages,
    Directory staged,
    String chapterName,
  ) async {
    final out = '${staged.parent.path}/$chapterName.cbz';
    final encoder = ZipFileEncoder()..create(out);
    final streams = <InputFileStream>[];
    try {
      for (final p in pages) {
        // `level` doesn't decide this — the encoder reads `compression` off
        // the entry and defaults it to deflate, so it has to be set here.
        final stream = InputFileStream(p.path);
        streams.add(stream);
        encoder.addArchiveFile(
          ArchiveFile.stream(p.uri.pathSegments.last, stream)
            ..compression = CompressionType.none,
        );
      }
    } finally {
      await encoder.close();
      for (final st in streams) {
        await st.close();
      }
    }
    return File(out);
  }

  /// A picked drive (USB/SD) is a plain path we can write to directly. A SAF
  /// `content://` tree isn't — pages there couldn't be opened back as images,
  /// so those users get the shared Downloads folder instead.
  static String? _drivePath() {
    if (!sl.isRegistered<DownloadPrefs>()) return null;
    final loc = sl<DownloadPrefs>().locationUri;
    if (loc == null || loc.isEmpty || isUriPath(loc)) return null;
    return loc;
  }

  static Future<String> _moveToDrive(File f, String dirPath) async {
    await Directory(dirPath).create(recursive: true);
    final to = '$dirPath/${f.uri.pathSegments.last}';
    await f.copy(to);
    await f.delete();
    return to;
  }

  static Future<void> deleteDir(Directory d) async {
    try {
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {
      // A locked or already-vanished folder isn't worth failing a delete over.
    }
  }

  Directory? _cachedRoot;

  /// Staging root, and where chapters from older builds still live.
  Future<Directory> _root() async =>
      _cachedRoot ??= Directory(
        '${(await getApplicationSupportDirectory()).path}/chapters',
      );

  static String _hash(WebUrl url) =>
      crypto.sha1.convert(utf8.encode(url)).toString();

  /// Trim a title down to something a filesystem accepts, keeping it readable.
  ///
  /// Only the characters that are actually illegal go — spaces are fine, and
  /// replacing them turned `Chapter 1: Outer Court Disciple` into
  /// `Chapter_1___Outer_Court_Disciple`. Trailing dots and spaces go too
  /// (FAT/exFAT on an SD card rejects them), and the length is capped well
  /// under the 255-byte limit most filesystems have.
  static String safeName(String s) {
    final cleaned = s
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final capped = cleaned.length > 120 ? cleaned.substring(0, 120) : cleaned;
    final trimmed = capped.replaceAll(RegExp(r'[. ]+$'), '');
    return trimmed.isEmpty ? 'source' : trimmed;
  }
}


/// Thin adapter over the readable box spellings
/// (Map/dynamic/Object?/Object) so the store never touches
/// a foreign typed box. Values that are not Maps are junk
/// and are filtered out of reads.
class _ChapterBox {
  _ChapterBox(this._box);

  final Box<dynamic> _box;

  /// Identity of the underlying box, for the parse cache.
  Object get token => _box;

  Iterable<Map> get values => _box.values.whereType<Map>();

  Object? get(Object key) => _box.get(key);

  Future<bool> put(Object key, Map value) async {
    try {
      await _box.put(key, value);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> putAll(Map<dynamic, Map> entries) async {
    try {
      await _box.putAll(entries);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(Object key) async {
    try {
      await _box.delete(key);
      return true;
    } catch (_) {
      return false;
    }
  }
}
