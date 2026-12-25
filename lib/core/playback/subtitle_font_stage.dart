import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import '../locator/service_locator.dart';
import '../../core/platform/app_paths.dart';

import 'playback_prefs.dart' show PlaybackPrefs, kBundledSubtitleFonts;
import 'tv_track_helpers.dart' show subtitleFontAsset, subtitleFontFileName;

/// True when [path] itself is a regular non-empty file.
///
/// The same judgement SubtitleFontService applies: a symlink planted in
/// `sub_fonts/` (wherever it points), a FIFO or directory, and a
/// zero-byte leftover from a cut-short copy are none of them a font this
/// app wrote, so none of them may stage to the native player.
bool _usableFontFile(String path) {
  try {
    return FileSystemEntity.typeSync(path, followLinks: false) ==
            FileSystemEntityType.file &&
        File(path).lengthSync() > 0;
  } catch (_) {
    return false;
  }
}

/// True when [path] starts with an sfnt magic: TrueType (0x00010000 or
/// 'true'), OpenType/CFF ('OTTO'), or a TrueType Collection ('ttcf') --
/// the same judgement SubtitleFontService applies to fetched bytes.
bool _hasFontMagic(String path) {
  try {
    final raf = File(path).openSync();
    try {
      final head = raf.readSync(4);
      if (head.length < 4) return false;
      final magic = String.fromCharCodes(head);
      return magic == 'true' ||
          magic == 'OTTO' ||
          magic == 'ttcf' ||
          (head[0] == 0 && head[1] == 1 && head[2] == 0 && head[3] == 0);
    } finally {
      raf.closeSync();
    }
  } catch (_) {
    return false;
  }
}

/// Copies / locates a subtitle font under `<appSupport>/sub_fonts/` so native
/// TV players can `Typeface.createFromFile` it.
///
/// Callers must [SubtitleFontService.ensure] download-on-demand families first.
/// Bundled APK fonts (Inter, Nunito, Noto Sans) are copied from assets here.
/// Returns null for Default ('') or when the file is missing.
Future<String?> stageSubtitleFont(String family) async {
  if (family.isEmpty) return null;

  final dir = await writableAppSubdir('sub_fonts');

  final asset = subtitleFontAsset(family);
  if (asset != null) {
    // Bundled in the APK — copy from assets once.
    try {
      final out = File('${dir.path}/${asset.split('/').last}');
      // Only a regular file this app wrote, or nothing at all, may sit
      // at the copy path. Anything else already there (a symlink, a
      // FIFO, a directory) is refused before the copy: staging it
      // would hand the native player the link target, and writing the
      // asset bytes onto a dangling symlink would follow it and
      // overwrite a file outside `sub_fonts/`.
      final type = FileSystemEntity.typeSync(out.path, followLinks: false);
      if (type != FileSystemEntityType.file &&
          type != FileSystemEntityType.notFound) {
        return null;
      }
      // A zero-byte copy is a cut-short earlier write, not a font:
      // copy it again instead of staging nothing forever. The same
      // holds for a non-empty corrupt copy -- wrong magic, or a
      // cut-short write that kept its magic but not the font behind
      // it (its length cannot match the asset): staging it hands the
      // native player garbage on every play and it is never recopied.
      // A copy that matches the asset in length and magic is kept
      // exactly as before.
      final bytes = await rootBundle.load(asset);
      final assetBytes = bytes.buffer.asUint8List();
      if (!_usableFontFile(out.path) ||
          out.lengthSync() != assetBytes.length ||
          !_hasFontMagic(out.path)) {
        await out.writeAsBytes(assetBytes, flush: true);
      }
      return out.path;
    } catch (_) {
      return null;
    }
  }

  // A font the user added, or one downloaded on demand — both already sit in
  // this folder. Customs are looked up first because [subtitleFontFileName]
  // only knows the built-in families and answers null for anything else.
  //
  // On a TV this lookup finds nothing for a custom family (the file cannot
  // travel between devices), so it returns null and the native player falls
  // back to Typeface.DEFAULT — the same path any unknown family takes.
  final custom = sl.isRegistered<PlaybackPrefs>()
      ? sl<PlaybackPrefs>().customSubtitleFonts[family]
      : null;
  // A built-in family always stages its own file: the custom map can
  // arrive via backup/sync and addCustomFont never stores a built-in
  // family, so a restored entry naming one (e.g. Roboto) must not
  // shadow the downloaded Roboto-Regular.ttf with a custom file.
  // A custom entry aliasing a built-in's filename (Mine ->
  // Poppins-Regular.ttf) can only arrive from a backup or sync:
  // addCustomFont only ever writes custom_<safe>.ttf/.otf/.ttc, and
  // SubtitleFontService refuses that alias for availability, ensure,
  // and registration. Staging it here would hand the native player
  // the built-in file under a family its name table does not match,
  // so the alias stages nothing; the built-in itself, asked for by
  // its own name, still stages its own file exactly as before.
  final builtinName = subtitleFontFileName(family);
  if (builtinName == null &&
      custom != null &&
      kBundledSubtitleFonts
          .map(subtitleFontFileName)
          .contains(custom)) {
    return null;
  }
  final fname = builtinName ?? custom;
  // The custom map can arrive via backup/sync, so its filename is
  // untrusted: only a plain basename may stage. Anything carrying a
  // path separator (or . / ..) could point the native player at a
  // file outside sub_fonts/; the legitimate writer only ever stores
  // custom_<safe>.ttf/.otf basenames.
  if (fname == null ||
      fname.isEmpty ||
      fname == '.' ||
      fname == '..' ||
      fname.contains('/') ||
      fname.contains(r'\')) {
    return null;
  }
  final f = File('${dir.path}/$fname');
  return _usableFontFile(f.path) ? f.path : null;
}
