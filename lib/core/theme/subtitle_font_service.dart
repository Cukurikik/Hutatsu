import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show FontLoader;
import '../locator/service_locator.dart';
import '../platform/app_paths.dart';
import '../playback/font_family_name.dart';

import '../playback/playback_prefs.dart'
    show PlaybackPrefs, kBundledSubtitleFonts;
import '../playback/tv_track_helpers.dart' show subtitleFontFileName;
import 'package:hutatsu/core/logging/error_reporting.dart';

/// Download-on-demand for subtitle fonts. Only Inter, Nunito (UI fonts) and
/// Noto Sans (the libass Android fallback) ship in the APK; the rest are
/// fetched from the app's own public repo (`assets/fonts/` on `main`, the
/// same raw-GitHub source announcements use) on first pick, cached to
/// `<appSupport>/sub_fonts/`, and registered with Flutter's [FontLoader]
/// so the overlay + preview can use them.
/// The same folder is mpv's `sub-fonts-dir`, so libass sees them too.
///
/// Best-effort throughout: a failed download just means the picked font falls
/// back to the default until it's fetched — subtitles are never broken.
class SubtitleFontService {
  SubtitleFontService._();
  static final SubtitleFontService instance = SubtitleFontService._();

  /// Families bundled in the APK (registered in pubspec) — always available.
  static const Set<String> bundled = {'Inter', 'Nunito', 'Noto Sans'};

  /// Where download-on-demand families are fetched from: the font files
  /// tracked in this app's own public repo. Every non-bundled family in
  /// [kBundledSubtitleFonts] has its file at `<downloadBase><filename>`.
  @visibleForTesting
  static const String downloadBase =
      'https://raw.githubusercontent.com/Cukurikik/Hutatsu/main/assets/fonts/';

  final Dio _dio = NetworkClientProfile.longFetch.create();

  /// Overall deadline for one [ensure]. The Dio profile only bounds
  /// waiting for response headers; a body that stalls mid-download
  /// would otherwise hang every caller forever — the subtitle sheet
  /// spinner, the Appearance font pick, TV playback start, and
  /// `AppFontPrefs.init`, which boot awaits before the first frame.
  static const Duration ensureDeadline = Duration(seconds: 30);

  /// Test seam: swap the transport so a stalled body can be proven
  /// to hit [ensureDeadline] without real network.
  @visibleForTesting
  set httpAdapterForTest(HttpClientAdapter adapter) =>
      _dio.httpClientAdapter = adapter;
  final Set<String> _registered = {}; // FontLoader-registered this session
  final Map<String, Future<bool>> _inFlight = {}; // ensure() per family
  Future<void> _addChain = Future<void>.value(); // addCustomFont() queue
  Directory? _dir;

  Future<Directory> _fontsDir() async {
    final d = _dir ??= await writableAppSubdir('sub_fonts');
    return d;
  }

  /// Drop the cached directory and the FontLoader bookkeeping.
  ///
  /// This is a process-wide singleton, so without it a test would keep the
  /// previous test's temp folder and its registrations.
  @visibleForTesting
  void resetForTest() {
    _dir = null;
    _registered.clear();
    _inFlight.clear();
    _addChain = Future<void>.value();
  }

  /// Families handed to [FontLoader] this session. Only the overlay can tell
  /// whether a font was registered, so tests read it from here.
  @visibleForTesting
  Set<String> get registeredForTest => _registered;

  /// The user's own fonts: family → filename in the same `sub_fonts/` folder.
  ///
  /// Read through GetIt rather than injected because this is a singleton the
  /// player reaches for directly, and it must degrade to "no custom fonts"
  /// rather than throw in a shell that has not registered prefs yet.
  Map<String, String> get _customs => sl.isRegistered<PlaybackPrefs>()
      ? sl<PlaybackPrefs>().customSubtitleFonts
      : const {};

  /// A filename from the custom-fonts map, but only as a plain basename.
  ///
  /// The map can arrive from a backup or sync, so its values are not trusted:
  /// the only legitimate writer ([addCustomFont]) stores
  /// `custom_<safe>.ttf`/`.otf`/`.ttc`. Anything with a separator (or `.`/`..`/empty)
  /// would escape `sub_fonts/` when joined onto the folder — reading,
  /// registering, or in [removeCustomFont] deleting a file outside it — so it
  /// is treated as no custom font at all. The map entry itself is left alone;
  /// removing the family still drops it.
  static String? _plainFileName(String? fname) =>
      (fname == null ||
              fname.isEmpty ||
              fname == '.' ||
              fname == '..' ||
              fname.contains('/') ||
              fname.contains('\\'))
          ? null
          : fname;

  /// Filename for [family], whether it was downloaded or added by the user.
  ///
  /// Custom fonts are checked FIRST: [subtitleFontFileName] only knows the ten
  /// built-in families and returns null for anything else, so a custom family
  /// would otherwise look unavailable everywhere.
  /// True when [path] itself is a symlink, wherever it points.
  ///
  /// A plain basename (see [_plainFileName]) can still be a link planted
  /// inside `sub_fonts/` aimed outside it: reading or registering it would
  /// use the outside file, and `writeAsBytes` (download cache, custom-font
  /// copy) would follow the link and overwrite that outside file. The only
  /// legitimate entries are regular files this service wrote, so a link is
  /// treated as no font at all — never read, written, or deleted through.
  static bool _isSymlink(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false) ==
      FileSystemEntityType.link;

  /// True when [path] is a regular non-empty file this service can use.
  ///
  /// A zero-byte cache entry (a download or copy write cut short) passes
  /// a plain existence check, so the font looked available, [ensure]
  /// returned true without re-downloading the built-in, and registration
  /// silently failed. [addCustomFont] refuses an empty source and the
  /// download path refuses an empty response; the cached file gets the
  /// same judgement here. A non-empty file is judged exactly as before.
  /// True when [bytes] start with an sfnt magic: TrueType (0x00010000 or
  /// 'true'), OpenType/CFF ('OTTO'), or a TrueType Collection ('ttcf').
  /// Every downloadable built-in is a plain TrueType file; the other
  /// magics are accepted so a future .otf built-in is not refused.
  static bool _hasFontMagic(List<int> bytes) {
    if (bytes.length < 4) return false;
    final magic = String.fromCharCodes(bytes.sublist(0, 4));
    return magic == 'true' ||
        magic == 'OTTO' ||
        magic == 'ttcf' ||
        (bytes[0] == 0 && bytes[1] == 1 && bytes[2] == 0 && bytes[3] == 0);
  }

  static bool _usableFile(String path) {
    if (_isSymlink(path)) return false;
    final f = File(path);
    return f.existsSync() && f.lengthSync() > 0;
  }

  /// Custom filename for [family], unless it shadows a built-in.
  ///
  /// [addCustomFont] never stores a built-in family name (it renumbers to
  /// `Name (2)`), so an entry keyed by one can only arrive from a backup
  /// or sync. Trusting it would let that file stand in for the built-in
  /// everywhere: availability, [ensure], and [registerCached] registering
  /// it under the built-in's name. The entry is left in the map (removing
  /// the family still drops it); it is simply not a custom font here.
  /// Filenames of the downloaded built-in fonts in the same folder.
  static Set<String> get _builtinFileNames => {
        for (final family in kBundledSubtitleFonts)
          ?subtitleFontFileName(family),
      };

  String? _customFileName(String family) {
    if (kBundledSubtitleFonts.contains(family)) return null;
    final fname = _plainFileName(_customs[family]);
    // A value naming a downloaded built-in's file (Mine ->
    // Poppins-Regular.ttf) can only arrive from a backup or sync:
    // addCustomFont only ever writes custom_<safe>.ttf/.otf/.ttc. Trusting it
    // would alias the built-in file as that custom family everywhere
    // (availability, ensure, registerCached registering it under the
    // custom name, whose libass name table does not match). The entry is
    // left in the map; removing the family still drops it without
    // deleting the built-in file (see removeCustomFont).
    return (fname == null || _builtinFileNames.contains(fname))
        ? null
        : fname;
  }

  String? _fileNameFor(String family) =>
      _customFileName(family) ?? subtitleFontFileName(family);

  /// True when [family] is usable right now (Default, bundled, downloaded, or
  /// a custom font whose file is still on disk).
  Future<bool> isAvailable(String family) async {
    if (family.isEmpty || bundled.contains(family)) return true;
    final fname = _fileNameFor(family);
    if (fname == null) return false;
    final dir = await _fontsDir();
    final path = '${dir.path}/$fname';
    return _usableFile(path);
  }

  /// Ensure [family] is downloaded + registered. Returns true if usable after
  /// (already-available counts as success). Never throws.
  ///
  /// A custom font is never downloaded — its file is already local, so a
  /// missing one is simply false (the user deleted it) and the caller falls
  /// back to the default.
  Future<bool> ensure(String family, {Duration? deadline}) {
    // Callers overlap: an unawaited ensure at player setup, the style
    // sheet pick, and the TV paths can all ask for the same family at
    // once. Without sharing, each passes the empty-cache check, each
    // downloads, and each writes the same cache path -- one truncates
    // while another registers, so registration can read a partial file.
    // Concurrent asks for one family share the first future; a later
    // ask after it completes runs exactly as before.
    final limit = deadline ?? ensureDeadline;
    final running = _inFlight[family];
    if (running != null) {
      // Grace beyond the inner deadline so the download's own
      // CancelToken fires first; this bound only catches a hang
      // elsewhere (dir/register) for this caller.
      return running.timeout(
        limit + const Duration(seconds: 2),
        onTimeout: () => false,
      );
    }
    final future = _ensureOnce(family, limit);
    _inFlight[family] = future;
    future.whenComplete(() {
      if (identical(_inFlight[family], future)) _inFlight.remove(family);
    });
    return future.timeout(
      limit + const Duration(seconds: 2),
      onTimeout: () => false,
    );
  }

  Future<bool> _ensureOnce(String family, Duration limit) async {
    if (family.isEmpty || bundled.contains(family)) return true;
    final custom = _customFileName(family);
    if (custom != null) {
      try {
        final dir = await _fontsDir();
        final f = File('${dir.path}/$custom');
        if (!_usableFile(f.path)) return false;
        await _register(family, f);
        return true;
      } catch (_) {
        return false;
      }
    }
    final fname = subtitleFontFileName(family);
    if (fname == null) return false;
    try {
      final dir = await _fontsDir();
      final f = File('${dir.path}/$fname');
      // Only a regular file this service wrote may sit at the cache
      // path. Anything else already there (a symlink, a FIFO, a
      // directory) is refused before the download: writing the fetched
      // bytes onto it would follow the link out of sub_fonts/, block
      // forever on the FIFO, or throw on the directory after fetching.
      final cachedType =
          FileSystemEntity.typeSync(f.path, followLinks: false);
      if (cachedType != FileSystemEntityType.file &&
          cachedType != FileSystemEntityType.notFound) {
        return false;
      }
      // A zero-byte cache entry is a cut-short earlier download, not a
      // font: fetch it again instead of reporting success on nothing.
      if (!_usableFile(f.path)) {
        final token = CancelToken();
        final resp = await _dio
            .get<List<int>>(
              '$downloadBase$fname',
              options: Options(responseType: ResponseType.bytes),
              cancelToken: token,
            )
            .timeout(
              limit,
              onTimeout: () {
                // Stop the stalled transfer itself, not just the
                // wait: a zombie download must not write the file
                // later or hold the connection open.
                token.cancel('font download deadline');
                throw TimeoutException('font download deadline', limit);
              },
            );
        final bytes = resp.data;
        if (bytes == null || bytes.isEmpty) return false;
        // A non-empty body is not necessarily a font: an HTML error page
        // or a truncated proxy body written to the cache would pass
        // _usableFile forever after, so the family would never be
        // fetched again and registration would fail silently. Judge the
        // fetched bytes by their sfnt magic before caching them; an
        // already-cached file is judged exactly as before.
        if (!_hasFontMagic(bytes)) return false;
        await f.writeAsBytes(bytes, flush: true);
      }
      await _register(family, f);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _register(String family, File f) async {
    if (_registered.contains(family)) return;
    try {
      final bytes = await f.readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      _registered.add(family);
    } catch (e) {
      ErrorReporting.warning('font register failed: $e', context: 'player');
    }
  }

  /// Register every already-downloaded font with Flutter, so the overlay can
  /// use them immediately after a restart. Called once on player init.
  ///
  /// Custom fonts are included: [FontLoader] registrations do not survive a
  /// restart, so without this a font the user added would silently stop being
  /// applied the next time they opened the app.
  Future<void> registerCached() async {
    try {
      final dir = await _fontsDir();
      final families = <String, String>{
        for (final family in kBundledSubtitleFonts)
          if (family.isNotEmpty && !bundled.contains(family))
            family: ?subtitleFontFileName(family),
        for (final e in _customs.entries)
          if (_customFileName(e.key) != null) e.key: e.value,
      };
      for (final e in families.entries) {
        final f = File('${dir.path}/${e.value}');
        if (_usableFile(f.path)) {
          await _register(e.key, f);
        }
      }
    } catch (e) {
      ErrorReporting.warning('font scan failed: $e', context: 'player');
    }
  }

  /// Copy a font the user picked into `sub_fonts/` and remember it.
  ///
  /// Returns the family name to store in `subtitleFont`, or null when the file
  /// could not be read. The family comes from the font's own name table
  /// ([fontFamilyFromBytes]) because libass matches `sub-font` against that,
  /// not against the filename; the filename stem is only a fallback so a font
  /// with an unreadable name table still works in the overlay and on TV.
  Future<String?> addCustomFont(String sourcePath) {
    // Adds overlap (a double-tap on the style sheet, two overlapping
    // callers), and the taken-family and used-filename checks below read
    // the prefs map before the copy and the prefs write are awaited.
    // Without a queue, concurrent adds of one family both pass those
    // checks, both return the same family name instead of renumbering
    // like sequential adds, the second map entry overwrites the first,
    // and one copied file is orphaned. Run adds one at a time; a
    // sequential add behaves exactly as before.
    final result = _addChain.then((_) => _addCustomFontOnce(sourcePath));
    _addChain = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<String?> _addCustomFontOnce(String sourcePath) async {
    try {
      final src = File(sourcePath);
      final bytes = await src.readAsBytes();
      if (bytes.isEmpty) return null;

      final stem = sourcePath
          .split('/')
          .last
          .replaceAll(RegExp(r'\.(ttf|otf|ttc)$', caseSensitive: false), '');
      var family = (fontFamilyFromBytes(bytes) ?? stem).trim();
      if (family.isEmpty) return null;

      // Never shadow a built-in: two entries with one name would make the
      // picker ambiguous and the wrong file could win in sub-fonts-dir.
      final taken = {...kBundledSubtitleFonts, ..._customs.keys};
      if (taken.contains(family)) {
        var n = 2;
        while (taken.contains('$family ($n)')) {
          n++;
        }
        family = '$family ($n)';
      }

      // The copied extension follows the container magic, not the picked
      // name: a TrueType Collection (.ttc, the usual CJK packaging)
      // copied under a .ttf name is mislabelled for libass and the
      // native TV player, which judge the file by name as well as by
      // magic -- and a renamed pick (collection as .ttf, OTTO as .ttf,
      // TrueType as .otf) is exactly that mislabel. Bytes with no
      // recognised magic keep the picked extension as before.
      final lower = sourcePath.toLowerCase();
      final magic = bytes.length >= 4
          ? String.fromCharCodes(bytes.sublist(0, 4))
          : '';
      final ext = magic == 'ttcf'
          ? 'ttc'
          : magic == 'OTTO'
              ? 'otf'
              : (magic == 'true' ||
                      (bytes.length >= 4 &&
                          bytes[0] == 0 &&
                          bytes[1] == 1 &&
                          bytes[2] == 0 &&
                          bytes[3] == 0))
                  ? 'ttf'
                  : lower.endsWith('.otf')
                      ? 'otf'
                      : lower.endsWith('.ttc')
                          ? 'ttc'
                          : 'ttf';
      final safe = family.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      // custom_ prefix so a user's "Roboto-Regular.ttf" can never overwrite the
      // downloaded one sitting in the same folder.
      // Distinct families can sanitize to the same stem ("A B" and "A_B"):
      // sharing one filename would let the second copy overwrite the first
      // font's file while both map entries point at it, so take a free
      // suffixed name instead. A free name is kept exactly as before.
      final dir = await _fontsDir();
      final used = _customs.values.toSet();
      var fname = 'custom_$safe.$ext';
      var suffix = 2;
      // The map is not the whole folder: an orphan entry no map value
      // references (a failed delete, a restored map, a planted hardlink
      // to a file outside) still sits on disk under a name this loop
      // would happily take, and writeAsBytes would overwrite it — for a
      // hardlink, the outside file too. A directory or symlink orphan
      // instead makes the add fail outright. Step around any entity
      // already there, link or not; a genuinely free name is kept
      // exactly as before.
      while (used.contains(fname) ||
          FileSystemEntity.typeSync('${dir.path}/$fname',
                  followLinks: false) !=
              FileSystemEntityType.notFound) {
        fname = 'custom_${safe}_$suffix.$ext';
        suffix++;
      }

      if (_isSymlink('${dir.path}/$fname')) return null;
      await File('${dir.path}/$fname').writeAsBytes(bytes, flush: true);

      final prefs = sl<PlaybackPrefs>();
      await prefs.setCustomSubtitleFonts({
        ...prefs.customSubtitleFonts,
        family: fname,
      });
      await _register(family, File('${dir.path}/$fname'));
      return family;
    } catch (_) {
      return null;
    }
  }

  /// Forget a custom font and delete its file.
  ///
  /// Clearing [PlaybackPrefs.subtitleFont] when the removed font was the
  /// selected one matters: leaving it set would name a family with no file, and
  /// subtitles would quietly render in the default with no way to tell why.
  Future<void> removeCustomFont(String family) async {
    try {
      final prefs = sl<PlaybackPrefs>();
      final map = {...prefs.customSubtitleFonts};
      final fname = _plainFileName(map.remove(family));
      await prefs.setCustomSubtitleFonts(map);
      if (prefs.subtitleFont == family) await prefs.setSubtitleFont('');
      _registered.remove(family);
      // A restored map can point two families at one filename; deleting it
      // while another family still references it would orphan that font.
      // It can also point at a downloaded built-in's filename (a shadow
      // entry keyed by the built-in, or any custom key): addCustomFont
      // only ever writes custom_<safe>.ttf/.otf/.ttc, so that file is never
      // this family's to delete. The map entry above is still dropped.
      if (fname != null &&
          !map.values.contains(fname) &&
          !_builtinFileNames.contains(fname)) {
        final dir = await _fontsDir();
        final f = File('${dir.path}/$fname');
        if (!_isSymlink(f.path) && f.existsSync()) await f.delete();
      }
    } catch (e) {
      ErrorReporting.warning('font delete failed: $e', context: 'player');
    }
  }
}
