import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import '../../core/platform/app_paths.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../core/playback/shader_choice.dart';

/// Anime4K — real-time GLSL upscaling (MIT-licensed, bloc97). Two dimensions:
///   • STYLE (the filter): off / a Sharpen / b De-blur / c Denoise
///   • TIER (GPU cost): mid (light M networks) / high (heavy VL + auto-downscale)
/// The `.glsl` files are downloaded on demand (not bundled) and fed to mpv via
/// `glsl-shaders`. When on, playback runs on the gpu-next/Vulkan renderer so the
/// shaders stay smooth.
class ShaderStyle {
  final EntityId id; // 'off' | 'a' | 'b' | 'c'
  final String label;
  final String description;
  const ShaderStyle(this.id, this.label, this.description);
}

class ShaderPresets {
  ShaderPresets._();

  // ── Styles (the visible picker) ─────────────────────────────────────────────
  static const List<ShaderStyle> styles = [
    ShaderStyle(EntityId('off'), 'Off', 'No enhancement'),
    ShaderStyle(EntityId('a'), 'Sharpen', 'Restore detail — best for clean sources'),
    ShaderStyle(EntityId('b'), 'De-blur', 'Softer restore — for blurry / soft sources'),
    ShaderStyle(EntityId('c'), 'Denoise', 'Clean up grain — for compressed sources'),
  ];

  // ── GPU tiers ────────────────────────────────────────────────────────────────
  static const List<String> tiers = ['mid', 'high'];
  static String tierLabel(String t) =>
      t == 'high' ? 'High-end GPU' : 'Mid-range GPU';
  static String tierDescription(String t) => t == 'high'
      ? 'Heavier VL upscalers + HQ scaling — needs a strong GPU'
      : 'Light upscalers + deband — smooth on most phones';

  // ── Shader chains: tier → style → ordered .glsl filenames ───────────────────
  // Mid uses M networks (light); High uses VL + the auto-downscale passes.
  static const Map<String, Map<String, List<String>>> _chains = {
    'mid': {
      'a': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'b': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'c': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_M.glsl',
      ],
    },
    'high': {
      'a': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'b': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'c': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
    },
  };

  /// Every file any chain needs — the download set (~0.8 MB).
  static const List<String> _allFiles = [
    'Anime4K_Clamp_Highlights.glsl',
    'Anime4K_Restore_CNN_M.glsl',
    'Anime4K_Restore_CNN_Soft_M.glsl',
    'Anime4K_Restore_CNN_VL.glsl',
    'Anime4K_Restore_CNN_Soft_VL.glsl',
    'Anime4K_Upscale_CNN_x2_M.glsl',
    'Anime4K_Upscale_CNN_x2_VL.glsl',
    'Anime4K_Upscale_Denoise_CNN_x2_M.glsl',
    'Anime4K_Upscale_Denoise_CNN_x2_VL.glsl',
    'Anime4K_AutoDownscalePre_x2.glsl',
    'Anime4K_AutoDownscalePre_x4.glsl',
  ];

  /// Official Anime4K (bloc97, MIT) raw source; folder inferred from the name.
  static String _urlFor(String f) {
    const base =
        'https://raw.githubusercontent.com/bloc97/Anime4K/master/glsl';
    final folder = f.contains('Denoise')
        ? 'Upscale+Denoise'
        : (f.contains('Upscale') || f.contains('AutoDownscale'))
        ? 'Upscale'
        : 'Restore'; // Clamp_Highlights + Restore_CNN_*
    return '$base/$folder/$f';
  }

  static Directory? _cachedDir;
  static Future<Directory> _dir() async {
    return _cachedDir ??= await writableAppSubdir('shaders/anime4k');
  }

  /// Cached "are the shaders on disk?" flag so sync UI (the in-player picker)
  /// can gate without an async check. Refreshed by [refreshDownloaded]/[download].
  static bool downloaded = false;

  /// A payload only counts as a shader when it carries the mpv
  /// `//!HOOK` directive near the top. An empty body, an error page
  /// or a truncated write must never be handed to mpv as a shader:
  /// mpv would fail the whole chain silently and the picker would
  /// still claim enhancement is on.
  static bool isValidShaderBytes(List<int> bytes) {
    if (bytes.isEmpty) return false;
    final head = bytes.length > 4096 ? bytes.sublist(0, 4096) : bytes;
    return String.fromCharCodes(head).contains('//!HOOK');
  }

  static bool _isValidShaderFile(File file) {
    try {
      if (!file.existsSync() || file.lengthSync() == 0) return false;
      final raf = file.openSync();
      try {
        return isValidShaderBytes(raf.readSync(4096));
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  /// Re-check disk and update [downloaded]. Call on player/settings open.
  /// A file that exists but is not a valid shader does not count.
  static Future<bool> refreshDownloaded() async {
    final dir = await _dir();
    downloaded =
        dir.existsSync() &&
        _allFiles.every((f) => _isValidShaderFile(File('${dir.path}/$f')));
    return downloaded;
  }

  /// Download every shader file (skips ones already present). Reports 0..1
  /// progress. Returns true on full success; a failure leaves partial files and
  /// returns false so the UI can offer a retry.
  static Future<bool> download({void Function(double)? onProgress}) async {
    try {
      final dir = await _dir();
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final dio = NetworkClientProfile.unbounded.create();
      for (var i = 0; i < _allFiles.length; i++) {
        final f = _allFiles[i];
        final out = File('${dir.path}/$f');
        if (!_isValidShaderFile(out)) {
          final resp = await dio.get<List<int>>(
            _urlFor(f),
            options: Options(responseType: ResponseType.bytes),
          );
          final bytes = resp.data ?? const <int>[];
          // Never persist a non-shader payload, and write via a
          // .part file + rename so a crash mid-write cannot leave a
          // truncated file that later counts as downloaded.
          if (!isValidShaderBytes(bytes)) {
            await refreshDownloaded();
            return false;
          }
          final part = File('${out.path}.part');
          await part.writeAsBytes(bytes, flush: true);
          // Rename cannot replace an existing file on Windows;
          // the existing one is invalid by construction here.
          if (out.existsSync()) await out.delete();
          await part.rename(out.path);
        }
        onProgress?.call((i + 1) / _allFiles.length);
      }
      return await refreshDownloaded();
    } catch (_) {
      await refreshDownloaded();
      return false;
    }
  }

  static ShaderStyle styleById(EntityId id) =>
      styles.firstWhere((s) => s.id == id, orElse: () => styles.first);

  /// Ordered .glsl filenames for a choice, after sanitizing both
  /// halves: a hostile style is off (no chain), a hostile tier is
  /// the lighter mid chain.
  static List<String> chainFiles(Object? tier, Object? style) =>
      _chains[sanitizeShaderTier(tier)]?[sanitizeShaderStyle(style)] ??
      const [];

  /// The mpv `glsl-shaders` value for a choice inside [dirPath], or
  /// '' when off or when any chain file is missing/invalid — a
  /// partial chain is never handed to mpv.
  static String mpvValueInDir(
    String dirPath,
    Object? tier,
    Object? style,
    bool Function(String path) fileValid,
  ) {
    final files = chainFiles(tier, style);
    if (files.isEmpty) return '';
    final paths = files.map((f) => '$dirPath/$f').toList();
    if (!paths.every(fileValid)) return '';
    return paths.join(':');
  }

  /// The mpv `glsl-shaders` value (colon-joined absolute paths) for [tier] /
  /// [style], or '' when off / not downloaded / any file invalid.
  static Future<String> mpvValue(String tier, String style) async {
    if (chainFiles(tier, style).isEmpty) return '';
    final dir = await _dir();
    return mpvValueInDir(
      dir.path,
      tier,
      style,
      (path) => _isValidShaderFile(File(path)),
    );
  }
}
