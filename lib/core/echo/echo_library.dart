import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../async/serial_queue.dart';
import '../hive/safe_box.dart';
import '../network/public_https_url.dart';
import '../profiles/profile_scope.dart';
import '../types/id_url_types.dart';
import 'echo_loudness_metadata.dart';
import 'echo_replay_gain.dart';
import 'echo_track.dart';

/// How the queue behaves at the end of a track (ronde 76).
/// [one] only affects automatic advance: a manual next still
/// moves, so repeat-one can never trap the listener.
enum EchoRepeatMode { off, all, one }

const int echoMaxFavorites = 500;
const int echoMaxPlaylists = 100;
const int echoMaxPlaylistTracks = 500;
const int echoMaxHistory = 200;
const int echoMaxQueueTracks = 500;
const int echoMaxPlaylistName = 80;

/// Upper bound for one persisted opaque [EchoTrack.trackJson],
/// measured as its JSON encoding. A payload beyond this is not
/// truncated (truncation would hand the extension a different
/// track than it issued); the save is refused honestly.
const int echoMaxTrackJsonBytes = 32 * 1024;

/// Aggregate upper bound for one profile's whole library
/// payload (favorites + playlists + history + queue), measured
/// as JSON. Per-track and per-list caps alone still multiply
/// out to gigabytes (100 playlists x 500 tracks x 32 KiB); a
/// write that would cross this is refused, while a write that
/// shrinks an already-oversized legacy payload is allowed so
/// deletions can always recover the bucket.
const int echoMaxLibraryPayloadBytes = 8 * 1024 * 1024;

/// One local playlist: an ordered list of persisted tracks.
/// Stream URLs are never stored; playback re-resolves through
/// the owning extension, exactly like a fresh search result.
class EchoPlaylist {
  const EchoPlaylist({
    required this.id,
    required this.name,
    required this.tracks,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final String id;
  final String name;
  final List<EchoTrack> tracks;
  final int createdAtMs;
  final int updatedAtMs;

  EchoPlaylist copyWith({String? name, List<EchoTrack>? tracks, int? updatedAtMs}) =>
      EchoPlaylist(
        id: id,
        name: name ?? this.name,
        tracks: tracks ?? this.tracks,
        createdAtMs: createdAtMs,
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      );
}

/// One listening-history row, most recent first in the store.
/// Replaying a track refreshes [playedAtMs] and bumps
/// [playCount] instead of duplicating the row.
class EchoHistoryEntry {
  const EchoHistoryEntry({
    required this.track,
    required this.playedAtMs,
    required this.playCount,
  });

  final EchoTrack track;
  final int playedAtMs;
  final int playCount;
}

/// A persisted queue snapshot: play order, position in it, and
/// the shuffle/repeat modes. Restoring never autoplays and
/// never resolves a stream; resume re-resolves fresh. The
/// same track may legitimately appear more than once.
/// One explicit track hidden from a restored queue by the
/// closed adult gate (R76 fix2 MEDIUM-5). It is not shown or
/// played while gated, but it is preserved — with its exact
/// place in both the play order and the source order — so a
/// queue mutation made while it is hidden merges it back into
/// the persisted snapshot instead of overwriting it, and
/// reopening the gate restores it where it was.
/// [playAfterVisible] is the index into
/// [EchoQueueSnapshot.tracks] of the visible track it follows
/// in play order (-1 when it precedes every visible track);
/// [sourceAfterVisible] is the same for the source order.
class EchoQueueHiddenTrack {
  const EchoQueueHiddenTrack({
    required this.track,
    required this.playAfterVisible,
    required this.sourceAfterVisible,
  });

  final EchoTrack track;
  final int playAfterVisible;
  final int sourceAfterVisible;
}

class EchoQueueSnapshot {
  const EchoQueueSnapshot({
    required this.tracks,
    required this.index,
    required this.shuffle,
    required this.repeat,
    this.sourceOrder = const [],
    this.hiddenTracks = const [],
    this.hiddenSourceOrder = const [],
  });

  /// Visible tracks in play order (gated explicit tracks are
  /// in [hiddenTracks], never here, while the gate is closed).
  final List<EchoTrack> tracks;
  final int index;
  final bool shuffle;
  final EchoRepeatMode repeat;

  /// The handed-over (unshuffled) order as indices into
  /// [tracks] (R76 fix2 MEDIUM-3): persisting only the play
  /// order made a restored shuffled queue unshuffle to
  /// itself. Empty means play order is the source order.
  final List<int> sourceOrder;

  /// Gated explicit tracks preserved for merge/restore.
  final List<EchoQueueHiddenTrack> hiddenTracks;

  /// [hiddenTracks] indices in source order.
  final List<int> hiddenSourceOrder;
}

/// Stable identity of a track across search, favorites,
/// playlists, history and the queue.
String echoTrackIdentity(EchoTrack track) =>
    '${track.extensionKey}\n${track.id}';

String _cap(Object? raw, int max) {
  final s = raw is String ? raw.trim() : '';
  return s.length > max ? s.substring(0, max) : s;
}

/// Sanitisation (R76 fix2 MEDIUM-6, hardened fix3): a
/// key/value pair inside an opaque track payload reaches
/// disk only when, after layered decoding, the key carries
/// no stream, auth, token, manifest, source, download or
/// play semantics in any spelling, and a string value is
/// not a URL or credential in any form. A true key
/// allowlist would break extension re-resolution (the
/// payload is extension-opaque by design), so the
/// allowlist is applied where it can be exact instead:
/// values must be plain data that survives decoding
/// inspection, and cover URLs (below) must match an
/// image-only allowlist. Decoding is layered (fix3):
/// percent-encoding (double/triple included), base64 and
/// base64url (nested included), hex, \uXXXX / HTML-entity
/// escapes, fullwidth and homoglyph folding, leetspeak
/// folding for keys — a probe that hides `token` as
/// `tok%2565n`, a Cyrillic-lookalike spelling, fullwidth
/// letters, or a base64 blob is judged by what it decodes
/// to, not by its surface. Playback re-resolves through
/// the extension from the surviving id/extras, so dropping
/// every URL/credential form loses nothing the library
/// may keep.

/// Folds confusable spellings to plain ASCII for
/// inspection only (the stored value is never rewritten):
/// fullwidth, circled, mathematical (italic, script,
/// fraktur, double-struck and every other style),
/// small-cap and modifier letters, Cyrillic, Greek,
/// Armenian and Cherokee homoglyphs, ligatures, combining
/// marks, zero-width/bidi/control characters (fix4). The
/// [alternate] fold reads ambiguous Armenian/Cherokee
/// glyphs by their other plausible Latin letter (Armenian
/// ս is visually u but phonetically s; ո is visually n but
/// phonetically o), so a probe spelling a credential root
/// either way is judged by that root.
String _foldConfusables(String input, {bool alternate = false}) {
  // Fast path: plain printable ASCII needs no folding (the
  // common case, and long filler strings stay linear). A
  // control character (NUL included) is not plain: it can
  // split a spelling (tok\u0000en) and must be dropped.
  var ascii = true;
  for (final unit in input.codeUnits) {
    if (unit > 0x7E || (unit < 0x20 && unit != 0x09 && unit != 0x0A && unit != 0x0D)) {
      ascii = false;
      break;
    }
  }
  if (ascii) return input;
  const homoglyphs = <int, String>{
    // Cyrillic lookalikes.
    0x0430: 'a', 0x0435: 'e', 0x043E: 'o', 0x0440: 'p',
    0x0441: 'c', 0x0443: 'y', 0x0445: 'x', 0x0456: 'i',
    0x0458: 'j', 0x0455: 's', 0x04BB: 'h', 0x0501: 'd',
    0x0261: 'g', 0x0432: 'b', 0x043A: 'k', 0x043C: 'm',
    0x043D: 'h', 0x0442: 't', 0x0454: 'e', 0x0457: 'i',
    0x0410: 'a', 0x0412: 'b', 0x0415: 'e', 0x041A: 'k',
    0x041C: 'm', 0x041D: 'h', 0x041E: 'o', 0x0420: 'p',
    0x0421: 'c', 0x0422: 't', 0x0425: 'x', 0x0406: 'i',
    0x0408: 'j', 0x0405: 's', 0x04BA: 'h',
    // Greek lookalikes.
    0x03B1: 'a', 0x03B2: 'b', 0x03B5: 'e', 0x03B7: 'n',
    0x03B9: 'i', 0x03BA: 'k', 0x03BC: 'm', 0x03BD: 'v',
    0x03BF: 'o', 0x03C1: 'p', 0x03C4: 't', 0x03C5: 'u',
    0x03C7: 'x', 0x03C9: 'w', 0x0391: 'a', 0x0392: 'b',
    0x0395: 'e', 0x0397: 'h', 0x0399: 'i', 0x039A: 'k',
    0x039C: 'm', 0x039D: 'n', 0x039F: 'o', 0x03A1: 'p',
    0x03A4: 't', 0x03A7: 'x', 0x0396: 'z',
    // Ligatures and miscellany.
    0xFB00: 'ff', 0xFB01: 'fi', 0xFB02: 'fl', 0xFB03: 'ffi',
    0xFB04: 'ffl', 0xFB05: 'st', 0xFB06: 'st', 0x00F8: 'o',
    0x0111: 'd', 0x0142: 'l', 0x0131: 'i', 0x2024: '.',
    0xFF0E: '.', 0x2215: '/', 0x29F5: r'\', 0xFF3C: r'\',
    0x2044: '/', 0x29F8: '/', 0x2571: '/', 0x29F6: '/',
    0x02F8: ':', 0xFF1A: ':', 0xA789: ':', 0x02D0: ':',
    // Latin variants: long s, script/fraktur letterlike
    // symbols (the holes in the mathematical blocks), and
    // other single-letter lookalikes.
    0x017F: 's', 0x0192: 'f', 0x0251: 'a', 0x0269: 'i',
    0x2102: 'c', 0x210A: 'g', 0x210B: 'h', 0x210C: 'h',
    0x210D: 'h', 0x210E: 'h', 0x2110: 'i', 0x2111: 'i',
    0x2112: 'l', 0x2113: 'l', 0x2115: 'n', 0x2118: 'p',
    0x2119: 'p', 0x211A: 'q', 0x211B: 'r', 0x211C: 'r',
    0x211D: 'r', 0x2124: 'z', 0x2126: 'o', 0x2128: 'z',
    0x212A: 'k', 0x212B: 'a', 0x212C: 'b', 0x212D: 'c',
    0x212F: 'e', 0x2130: 'e', 0x2131: 'f', 0x2133: 'm',
    0x2134: 'o', 0x2139: 'i', 0x2145: 'd', 0x2146: 'd',
    0x2147: 'e', 0x2148: 'i', 0x2149: 'j',
    // Small caps (fix4): ᴛᴏᴋᴇɴ reads as token.
    0x1D00: 'a', 0x0299: 'b', 0x1D04: 'c', 0x1D05: 'd',
    0x1D07: 'e', 0xA730: 'f', 0x0262: 'g', 0x029C: 'h',
    0x026A: 'i', 0x1D0A: 'j', 0x1D0B: 'k', 0x029F: 'l',
    0x1D0D: 'm', 0x0274: 'n', 0x1D0F: 'o', 0x1D18: 'p',
    0xA7AF: 'q', 0x0280: 'r', 0xA731: 's', 0x1D1B: 't',
    0x1D1C: 'u', 0x1D20: 'v', 0x1D21: 'w', 0xAB53: 'x',
    0x028F: 'y', 0x1D22: 'z', 0x1D01: 'ae', 0x1D0E: 'n',
    0x1D10: 'o', 0x1D19: 'r', 0x1D1A: 'r',
    // Modifier (superscript) and subscript small letters.
    0x1D43: 'a', 0x1D47: 'b', 0x1D9C: 'c', 0x1D48: 'd',
    0x1D49: 'e', 0x1DA0: 'f', 0x1D4D: 'g', 0x02B0: 'h',
    0x2071: 'i', 0x02B2: 'j', 0x1D4F: 'k', 0x02E1: 'l',
    0x1D50: 'm', 0x207F: 'n', 0x1D52: 'o', 0x1D56: 'p',
    0x02B3: 'r', 0x02E2: 's', 0x1D57: 't', 0x1D58: 'u',
    0x1D5B: 'v', 0x02B7: 'w', 0x02E3: 'x', 0x02B8: 'y',
    0x1DBB: 'z', 0x2090: 'a', 0x2091: 'e', 0x2095: 'h',
    0x1D62: 'i', 0x2C7C: 'j', 0x2096: 'k', 0x2097: 'l',
    0x2098: 'm', 0x2099: 'n', 0x2092: 'o', 0x209A: 'p',
    0x1D63: 'r', 0x209B: 's', 0x209C: 't', 0x1D64: 'u',
    0x1D65: 'v', 0x2093: 'x',
    // Armenian lookalikes (fix4), small then capital:
    // օ=o, ո=n, ս=u, հ=h, տ=t, կ=k, ա=a, ե=e, մ=m …
    0x0560: 'a', 0x0561: 'a', 0x0562: 'b', 0x0563: 'q',
    0x0564: 'd', 0x0565: 'e', 0x0566: 'q', 0x0567: 't',
    0x0568: 'n', 0x0569: 'p', 0x056A: 'd', 0x056B: 'i',
    0x056C: 'l', 0x056D: 'x', 0x056E: 'd', 0x056F: 'k',
    0x0570: 'h', 0x0571: 'd', 0x0572: 'n', 0x0573: 'd',
    0x0574: 'm', 0x0575: 'j', 0x0576: 'n', 0x0577: 's',
    0x0578: 'n', 0x0579: 'z', 0x057A: 'p', 0x057B: 'j',
    0x057C: 'n', 0x057D: 'u', 0x057E: 'v', 0x057F: 't',
    0x0580: 'r', 0x0581: 'g', 0x0582: 'i', 0x0583: 'p',
    0x0584: 'p', 0x0585: 'o', 0x0586: 'f',
    0x0531: 'a', 0x0532: 'b', 0x0533: 'g', 0x0534: 'd',
    0x0535: 'e', 0x0536: 'z', 0x0537: 'e', 0x0538: 'n',
    0x0539: 'p', 0x053A: 'd', 0x053B: 'i', 0x053C: 'l',
    0x053D: 'x', 0x053E: 'd', 0x053F: 'k', 0x0540: 'h',
    0x0541: 'd', 0x0542: 'n', 0x0543: 'd', 0x0544: 'm',
    0x0545: 'y', 0x0546: 'n', 0x0547: 's', 0x0548: 'o',
    0x0549: 'z', 0x054A: 'p', 0x054B: 'j', 0x054C: 'n',
    0x054D: 'u', 0x054E: 'v', 0x054F: 's', 0x0550: 'r',
    0x0551: 'g', 0x0552: 'v', 0x0553: 'p', 0x0554: 'p',
    0x0555: 'o', 0x0556: 'f',
    // Cherokee lookalikes (fix4): Ꭺ=a, Ꮋ=h, Ꮝ=s, Ꮞ=o,
    // Ꭲ=t, Ꮯ=c, Ꮶ=k, Ꮃ=w, Ꮲ=p, Ꮪ=s, Ꭼ=e, Ꭻ=j, Ꮇ=m,
    // Ꮩ=v, Ꮓ=z, Ᏼ=b … (small letters AB70–ABBF fold by
    // their capital counterpart, below).
    0x13A0: 'd', 0x13A1: 'r', 0x13A2: 't', 0x13A3: 'o',
    0x13A4: 'u', 0x13A5: 'v', 0x13A6: 's', 0x13A9: 'y',
    0x13AA: 'a', 0x13AB: 'j', 0x13AC: 'e', 0x13B3: 'w',
    0x13BB: 'h', 0x13BE: 'o', 0x13C3: 'z', 0x13CD: 's',
    0x13CE: 'o', 0x13CF: 'b', 0x13D4: 'w', 0x13D9: 'v',
    0x13DA: 's', 0x13DF: 'c', 0x13E2: 'p', 0x13E6: 'k',
    0x13EA: 'p', 0x13EB: 'b', 0x13EC: 'c', 0x13ED: 'p',
    0x13EE: 'b', 0x13EF: 'y', 0x13F0: 'p', 0x13F1: 'b',
    0x13F2: 'r', 0x13F3: 'g', 0x13F4: 'b',
  };
  // Alternate readings for ambiguous glyphs (see doc).
  const alternateGlyphs = <int, String>{
    0x057D: 's', 0x054D: 's', 0x0578: 'o', 0x0563: 'g',
    0x0566: 'z', 0x0581: 'c', 0x0575: 'y', 0x0584: 'k',
    0x0562: 'p', 0x0569: 'b', 0x057A: 'u', 0x057C: 'r',
    0x0576: 'u', 0x0568: 'e', 0x0567: 'e', 0x0579: 'c',
    0x056B: 'h', 0x0582: 'v', 0x054F: 't', 0x0531: 'u',
    0x13A2: 'i', 0x13A1: 'e', 0x13A0: 'a', 0x13A9: 'g',
    0x13B3: 'l', 0x13D4: 't', 0x13CF: 'i', 0x13F2: 'y',
    0x13F3: 'u',
  };
  // Every mathematical alphanumeric style is a 52-letter
  // block (capitals then smalls): bold, italic (fix4),
  // bold-italic, script, bold-script, fraktur,
  // double-struck, bold-fraktur, sans, sans-bold,
  // sans-italic, sans-bold-italic and monospace. Holes
  // where a letter lives in Letterlike Symbols fold via
  // the table above.
  const mathBlocks = [
    0x1D400, 0x1D434, 0x1D468, 0x1D49C, 0x1D4D0, 0x1D504,
    0x1D538, 0x1D56C, 0x1D5A0, 0x1D5D4, 0x1D608, 0x1D63C,
    0x1D670,
  ];
  const mathDigitBlocks = [0x1D7CE, 0x1D7D8, 0x1D7E2, 0x1D7EC, 0x1D7F6];
  final out = StringBuffer();
  for (final rune in input.runes) {
    if (alternate && alternateGlyphs.containsKey(rune)) {
      out.write(alternateGlyphs[rune]);
    } else if (rune >= 0xFF01 && rune <= 0xFF5E) {
      out.writeCharCode(rune - 0xFEE0);
    } else if (rune == 0x3000 || rune == 0x00A0) {
      out.write(' ');
    } else if (rune >= 0x24B6 && rune <= 0x24CF) {
      out.writeCharCode(0x41 + rune - 0x24B6);
    } else if (rune >= 0x24D0 && rune <= 0x24E9) {
      out.writeCharCode(0x61 + rune - 0x24D0);
    } else if (rune >= 0x249C && rune <= 0x24B5) {
      // Parenthesised small letters ⒜–ⓩ.
      out.writeCharCode(0x61 + rune - 0x249C);
    } else if (rune >= 0x1F130 && rune <= 0x1F149) {
      out.writeCharCode(0x41 + rune - 0x1F130);
    } else if (rune >= 0x1F150 && rune <= 0x1F169) {
      out.writeCharCode(0x41 + rune - 0x1F150);
    } else if (rune >= 0x1F1E6 && rune <= 0x1F1FF) {
      out.writeCharCode(0x41 + rune - 0x1F1E6);
    } else if (mathBlocks.any(
      (start) => rune >= start && rune < start + 52,
    )) {
      final start = mathBlocks.firstWhere(
        (start) => rune >= start && rune < start + 52,
      );
      final at = rune - start;
      out.writeCharCode(at < 26 ? 0x41 + at : 0x61 + at - 26);
    } else if (mathDigitBlocks.any(
      (start) => rune >= start && rune < start + 10,
    )) {
      final start = mathDigitBlocks.firstWhere(
        (start) => rune >= start && rune < start + 10,
      );
      out.writeCharCode(0x30 + rune - start);
    } else if (rune >= 0x2460 && rune <= 0x2468) {
      out.writeCharCode(0x31 + rune - 0x2460);
    } else if (rune == 0x24EA || rune == 0x2070 || rune == 0x2080) {
      out.write('0');
    } else if (rune >= 0x2074 && rune <= 0x2079) {
      out.writeCharCode(0x34 + rune - 0x2074);
    } else if (rune >= 0x2081 && rune <= 0x2089) {
      out.writeCharCode(0x31 + rune - 0x2081);
    } else if ((rune >= 0x0300 && rune <= 0x036F) ||
        (rune >= 0x200B && rune <= 0x200F) ||
        (rune >= 0x202A && rune <= 0x202E) ||
        (rune >= 0x2060 && rune <= 0x2064) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        (rune >= 0xFE00 && rune <= 0xFE0F) ||
        (rune >= 0xE0100 && rune <= 0xE01EF) ||
        rune == 0xFEFF ||
        rune == 0x00AD ||
        rune == 0x061C ||
        rune == 0x034F ||
        rune == 0x180E ||
        rune == 0x7F ||
        (rune < 0x20 && rune != 0x09 && rune != 0x0A && rune != 0x0D)) {
      // Combining mark / zero-width / bidi control / C0
      // control (NUL included): dropped, so a split
      // spelling rejoins (t + combining acute + oken,
      // tok\u0000en).
      continue;
    } else if (rune >= 0xAB70 && rune <= 0xABBF &&
        homoglyphs.containsKey(rune - 0xAB70 + 0x13A0)) {
      // Cherokee small letter: fold as its capital.
      out.write(homoglyphs[rune - 0xAB70 + 0x13A0]);
    } else if (homoglyphs.containsKey(rune)) {
      out.write(homoglyphs[rune]);
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

String? _percentDecodeOnce(String input) {
  if (!input.contains('%')) return null;
  // Legacy IIS %uXXXX encoding (fix4): %u0074oken is
  // "token", %u0068ttps%u003a%u002f%u002f… is a URL.
  // Decoded first; a %u0025 escape leaves a fresh % for
  // the percent pass below / the next variant round.
  var source = input;
  var uChanged = false;
  source = source.replaceAllMapped(
    RegExp(r'%u([0-9a-fA-F]{4})', caseSensitive: false),
    (m) {
      uChanged = true;
      return String.fromCharCode(int.parse(m[1]!, radix: 16));
    },
  );
  input = source;
  final bytes = <int>[];
  var changed = false;
  bool isHexDigit(String ch) {
    final unit = ch.codeUnitAt(0);
    return (unit >= 0x30 && unit <= 0x39) ||
        (unit >= 0x41 && unit <= 0x46) ||
        (unit >= 0x61 && unit <= 0x66);
  }

  for (var i = 0; i < input.length; i++) {
    if (input[i] == '%' && i + 2 < input.length) {
      // Fix11 HIGH: only two hex digits are an escape.
      // int.tryParse alone also accepts a sign, so %-1
      // parsed as byte -1 and String.fromCharCodes threw
      // on the fallback path, crashing sanitisation of an
      // innocent key/value (and of a credential one, which
      // must be dropped, not thrown). A signed, spaced or
      // non-hex pair (%-1, %+1, %-f, %zz) is literal text;
      // a real escape is a byte, 0-255 by construction and
      // checked as such.
      final pair = input.substring(i + 1, i + 3);
      if (isHexDigit(pair[0]) && isHexDigit(pair[1])) {
        final hex = int.parse(pair, radix: 16);
        if (hex >= 0 && hex <= 255) {
          bytes.add(hex);
          i += 2;
          changed = true;
          continue;
        }
      }
    }
    bytes.addAll(utf8.encode(input[i]));
  }
  if (!changed) return uChanged ? input : null;
  try {
    return utf8.decode(bytes);
  } catch (_) {
    return String.fromCharCodes(bytes);
  }
}

String? _unescapeOnce(String input) {
  if (!input.contains(r'\') && !input.contains('&')) return null;
  var out = input;
  out = out.replaceAllMapped(
    RegExp(r'\\u\{([0-9a-fA-F]{1,6})\}|\\u([0-9a-fA-F]{4})|\\x([0-9a-fA-F]{2})'),
    (m) {
      final hex = m[1] ?? m[2] ?? m[3]!;
      final code = int.tryParse(hex, radix: 16);
      return code == null || code > 0x10FFFF
          ? m[0]!
          : String.fromCharCode(code);
    },
  );
  // Numeric entities with or without the semicolon
  // (fix4): browsers parse &#116oken and &#x74oken as
  // "token", so inspection does too.
  out = out.replaceAllMapped(
    RegExp(r'&#[xX]([0-9a-fA-F]{1,6});?|&#(\d{1,7});?'),
    (m) {
      final code = m[1] != null
          ? int.tryParse(m[1]!, radix: 16)
          : int.tryParse(m[2]!);
      return code == null || code > 0x10FFFF
          ? m[0]!
          : String.fromCharCode(code);
    },
  );
  // Named entities, semicolon optional when the next
  // character cannot extend the name (fix4):
  // https&colon&sol&solcdn… is a URL. The lookahead keeps
  // an innocent &ampersand intact.
  const entities = {
    'colon': ':', 'sol': '/', 'bsol': r'\', 'amp': '&',
    'quot': '"', 'apos': "'", 'lt': '<', 'gt': '>',
    'equals': '=', 'quest': '?', 'num': '#', 'percnt': '%',
    'commat': '@', 'period': '.', 'semi': ';', 'lpar': '(',
    'rpar': ')', 'lsqb': '[', 'rsqb': ']', 'lcub': '{',
    'rcub': '}', 'vert': '|', 'hyphen': '-', 'lowbar': '_',
    'plus': '+', 'ast': '*', 'dollar': r'$', 'excl': '!',
    'grave': '`', 'tilde': '~', 'Hat': '^', 'Tab': '\t',
    'AMP': '&', 'LT': '<', 'GT': '>', 'QUOT': '"',
    'NewLine': '\n',
  };
  entities.forEach((name, ch) {
    out = out.replaceAllMapped(
      RegExp('&$name(?:;|(?![a-zA-Z0-9]))'),
      (_) => ch,
    );
  });
  // JSON-style escaped solidus: https:\/\/cdn…
  out = out.replaceAll(r'\/', '/');
  return out == input ? null : out;
}

/// Printable decodings of base64/base64url/hex tokens in
/// [input]. A plain word that happens to decode to binary
/// noise yields nothing; a blob that decodes to readable
/// text is returned so the caller can judge the text.
List<String> _blobDecodings(String input) {
  final out = <String>[];
  void consider(List<int> bytes) {
    if (bytes.length < 4) return;
    String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      return;
    }
    final printable = text.runes
        .where((r) => (r >= 0x20 && r < 0x7F) || r == 0x0A || r == 0x09)
        .length;
    if (printable >= text.length * 0.9) out.add(text);
  }

  for (final match in RegExp(r'[A-Za-z0-9+/=_-]{8,}').allMatches(input)) {
    var token = match[0]!;
    // Hex first: a pure-hex token is also valid base64, and
    // its hex reading is the one a probe would use.
    if (token.length.isEven &&
        token.length >= 16 &&
        RegExp(r'^[0-9a-fA-F]+$').hasMatch(token)) {
      consider([
        for (var i = 0; i < token.length; i += 2)
          int.parse(token.substring(i, i + 2), radix: 16),
      ]);
    }
    if (token.length > 2048) {
      // A blob this long is judged by the long-opaque rule
      // on the surface form; decoding it buys nothing.
      continue;
    }
    token = token.replaceAll(RegExp(r'=+$'), '');
    if (token.length < 4 || token.length % 4 == 1) continue;
    if (token.contains('+') || token.contains('/')) {
      if (token.contains('-') || token.contains('_')) continue;
    }
    final normalized = token.replaceAll('-', '+').replaceAll('_', '/');
    final padded = normalized.padRight(
      normalized.length + (4 - normalized.length % 4) % 4,
      '=',
    );
    try {
      consider(base64Decode(padded));
    } catch (_) {
      // Not base64 after all; a plain id stays a plain id.
    }
  }
  return out;
}

/// Every layered decoding of [raw] worth inspecting: the
/// surface form, its confusable fold, and up to four
/// rounds of percent/escape/blob decoding of each. Bounded
/// so a hostile payload cannot make inspection explode.
List<String> _decodedVariants(String raw) {
  final seen = <String>{};
  var frontier = [raw];
  for (var round = 0; round < 5 && seen.length < 32; round++) {
    final next = <String>[];
    for (final variant in frontier) {
      if (variant.length > 8192 || !seen.add(variant)) continue;
      final folded = _foldConfusables(variant);
      if (folded != variant) next.add(folded);
      final alternate = _foldConfusables(variant, alternate: true);
      if (alternate != variant && alternate != folded) {
        next.add(alternate);
      }
      final percent = _percentDecodeOnce(variant);
      if (percent != null) next.add(percent);
      final unescaped = _unescapeOnce(variant);
      if (unescaped != null) next.add(unescaped);
      if (variant.contains('+') &&
          (variant.contains('%') ||
              variant.contains('=') ||
              variant.contains('&'))) {
        next.add(variant.replaceAll('+', ' '));
      }
      next.addAll(_blobDecodings(variant));
      // MIME-style base64 split by whitespace/newlines.
      if (variant.contains(RegExp(r'\s')) &&
          RegExp(r'^[A-Za-z0-9+/=_\s-]+$').hasMatch(variant.trim())) {
        next.add(variant.replaceAll(RegExp(r'\s+'), ''));
      }
    }
    frontier = next;
  }
  return seen.toList();
}

bool _isSensitiveKeyForm(String key) {
  final folded = _foldConfusables(key);
  final normalized = folded.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (normalized.isEmpty) return true;
  // Roots that poison the key wherever they appear, in any
  // camel/snake/kebab/concatenated spelling (fix3 adds the
  // credential-derivation and redirect family: passkey,
  // hmac, digest, nonce, salt, checksum, embed, redirect,
  // location, magnet and the media extensions).
  const roots = [
    'stream', 'auth', 'token', 'jwt', 'manifest', 'download',
    'upload', 'playback', 'source', 'url', 'uri', 'href',
    'header', 'cookie', 'secret', 'password', 'passwd',
    'passkey', 'passphrase', 'credential', 'session',
    'signature', 'bearer', 'apikey', 'privatekey', 'secretkey',
    'accesskey', 'signingkey', 'sessionkey', 'oauth', 'openid',
    'saml', 'certificate', 'encryption', 'decrypt', 'cipher',
    'useragent', 'referer', 'referrer', 'endpoint', 'hostname',
    'expires', 'expiry', 'hmac', 'digest', 'nonce', 'salt',
    'checksum', 'embed', 'redirect', 'location', 'magnet', 'dlink',
    'phpsessid', 'sessionid', 'hdnea', 'xamz', 'proxy', 'src',
    'mp3', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'wav', 'm3u8',
    'mpd', 'mp4', 'webm', 'mkv',
  ];
  // Leetspeak readings (t0ken, @uth, 5ession): judged too.
  String leet(String s, String one) => s
      .replaceAll('0', 'o')
      .replaceAll('1', one)
      .replaceAll('3', 'e')
      .replaceAll('4', 'a')
      .replaceAll('5', 's')
      .replaceAll('7', 't')
      .replaceAll('8', 'b');
  final readings = {normalized, leet(normalized, 'i'), leet(normalized, 'l')};
  for (final reading in readings) {
    if (roots.any(reading.contains)) return true;
  }
  // Word segments (camelCase and separators split), for
  // roots that are only poisonous as a word of their own:
  // `playUrl`/`playlist`/`player` go, `display` stays;
  // `mediaLink`/`audio`/`file` go, `profile` stays; a bare
  // `dl`/`sid` segment goes, `model` stays.
  final segments = folded
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (m) => '${m[1]} ${m[2]}',
      )
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9@$_!]+'))
      .where((segment) => segment.isNotEmpty);
  const segmentRoots = {
    'play', 'playback', 'player', 'playlist', 'playable',
    'link', 'file', 'media', 'audio', 'video', 'hls', 'dash',
    'm3u8', 'mpd', 'cdn', 'host', 'domain', 'origin', 'server',
    'proxy', 'mirror', 'resolver', 'resolve', 'fetch', 'load',
    'request', 'response', 'network', 'http', 'https', 'www',
    'key', 'sig', 'signed', 'access', 'path', 'filepath',
    'filename', 'directory', 'folder', 'client', 'consumer',
    'refresh', 'login', 'logout', 'account', 'user', 'otp',
    'totp', 'mfa', 'cert', 'pem', 'hash', 'range', 'agent',
    'dl', 'sid', 'auth', 'embed', 'redirect', 'location',
    'magnet', 'nonce', 'salt', 'hmac', 'digest', 'checksum',
    'passkey',
  };
  for (final segment in segments) {
    final clean = segment.replaceAll(RegExp(r'[^a-z0-9]'), '');
    for (final reading in {clean, leet(clean, 'i'), leet(clean, 'l')}) {
      if (segmentRoots.contains(reading)) return true;
      if (reading.startsWith('play') && reading.length > 4) return true;
    }
    if (segment.contains('@') || segment.contains(r'$')) {
      final symbolLeet = segment
          .replaceAll('@', 'a')
          .replaceAll(r'$', 's')
          .replaceAll('!', 'i')
          .replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (roots.any(symbolLeet.contains) ||
          segmentRoots.contains(symbolLeet)) {
        return true;
      }
    }
  }
  return false;
}

bool _isSensitiveTrackKey(String key) {
  for (final variant in _decodedVariants(key)) {
    if (_isSensitiveKeyForm(variant)) return true;
    // A key that is itself a URL/credential (`https://…`
    // used as a map key) is judged as a value too.
    if (_isSensitiveValueForm(variant)) return true;
  }
  return false;
}

const _credentialSegments = {
  'auth', 'authorization', 'authentication', 'authenticator',
  'token', 'secret', 'password', 'passwd', 'passkey',
  'passphrase', 'credential', 'credentials', 'session',
  'cookie', 'signature', 'bearer', 'jwt', 'hmac', 'digest',
  'nonce', 'salt', 'checksum', 'sid', 'hdnea', 'csrf',
  'xsrf', 'oauth', 'saml', 'otp', 'totp', 'mfa', 'apikey',
  'privatekey', 'secretkey', 'accesskey', 'signingkey',
  'sessionkey', 'masterkey', 'encryptionkey', 'phpsessid',
  'sessionid', 'policy', 'expires', 'expiry', 'sig',
  'certificate', 'cert', 'encryption', 'cipher', 'decrypt',
  // Fix11 plural credential segments: tokens=, secrets=
  // and secretarytokens are the same assignment; a bare
  // title word Tokens carries no marker and stays.
  'tokens', 'secrets', 'passwords', 'passwds', 'passkeys',
  'passphrases', 'sessions', 'cookies', 'signatures',
  'bearers', 'jwts', 'auths', 'authorizations',
  'authentications', 'authenticators', 'certificates',
  'certs', 'encryptions', 'ciphers', 'digests', 'nonces',
  'salts', 'checksums', 'sids',
};
const _joinedCredentialRoots = [
  'apikey', 'privatekey', 'secretkey', 'accesskey',
  'signingkey', 'sessionkey', 'masterkey', 'encryptionkey',
  'authkey', 'tokenkey', 'xamz', 'awsaccesskey',
];
const _strongCredentialRoots = [
  'auth', 'token', 'secret', 'password', 'passwd',
  'passkey', 'passphrase', 'credential', 'session',
  'cookie', 'signature', 'bearer', 'jwt',
  'auths', 'tokens', 'secrets', 'passwords', 'passwds',
  'passkeys', 'passphrases', 'credentials', 'sessions',
  'cookies', 'signatures', 'bearers', 'jwts',
];
const _knownCompoundWords = {
  'auth', 'token', 'secret', 'password', 'passwd', 'passkey',
  'passphrase', 'credential', 'session', 'cookie',
  'signature', 'bearer', 'jwt', 'access', 'refresh',
  'client', 'csrf', 'xsrf', 'id', 'api', 'private',
  'signing', 'master', 'user', 'account', 'hash', 'code',
  'value', 'key', 'expiry', 'expires', 'cert', 'otp',
  'totp', 'mfa', 'login', 'proxy', 'aws', 'amz', 'x',
  'header', 'headers', 'data', 'info', 'my',
  // Fix10: author is a compound partner like user or
  // client, so authortoken / auth0rtoken judge as the
  // credential compound they spell; author alone,
  // authorship and authortokenizer carry no credential
  // root-plus-partner shape and stay innocent.
  'author',
  // Fix11: the innocent whole words are compound
  // partners too, so secretarytoken, authorstoken and
  // tokenauthors judge as the credential compounds they
  // spell, while secretary, authors, tokenizer,
  // passwordless, authentic and their innocent compounds
  // (secretarytokenizer, tokenizerauthors) stay innocent.
  'authors', 'authorship', 'tokenizer', 'tokenizers',
  'tokenize', 'secretary', 'secretaries', 'authentic',
  'authorized', 'authorize', 'passwordless', 'width',
  'height',
};
const _innocentCompoundWords = {
  'author', 'authors', 'authorship', 'tokenizer',
  'tokenizers', 'tokenize', 'secretary', 'secretaries',
  'authentic', 'authorized', 'authorize', 'passwordless',
  'width', 'height',
};
// Fix11 compound segmentation vocabulary: a concatenated
// name is a credential compound when it segments whole
// into partner/innocent words plus at least one
// credential word (secretary|token, token|authors,
// secretary|authors|token). An innocent whole word is
// one partner word and never segments into a root plus
// a fragment (secretary is not secret|ary, tokenizer is
// not token|izer, authors is not auth|ors, passwordless
// is not password|less), because no fragment is a word.
final _credentialWords = <String>{
  ..._credentialSegments,
  ..._strongCredentialRoots,
  ..._joinedCredentialRoots,
};
final _partnerWords = <String>{..._knownCompoundWords, ..._innocentCompoundWords}
  ..removeAll(_credentialWords);
final _vocabByFirst = () {
  final vocab = <String, List<(String, bool)>>{};
  for (final word in _partnerWords) {
    vocab.putIfAbsent(word[0], () => []).add((word, false));
  }
  for (final word in _credentialWords) {
    vocab.putIfAbsent(word[0], () => []).add((word, true));
  }
  return vocab;
}();
bool _isCompoundCredential(String joined) {
  if (joined.length < 6 || joined.length > 96) return false;
  // dp[pos] is a bitmask of (hasCredential, multiWord)
  // states reachable by segmenting joined[..pos] whole.
  final dp = List<int>.filled(joined.length + 1, 0);
  dp[0] = 1;
  for (var pos = 0; pos < joined.length; pos++) {
    if (dp[pos] == 0) continue;
    for (final entry in _vocabByFirst[joined[pos]] ??
        const <(String, bool)>[]) {
      final word = entry.$1;
      final end = pos + word.length;
      if (end > joined.length || !joined.startsWith(word, pos)) {
        continue;
      }
      for (var state = 0; state < 4; state++) {
        if (dp[pos] & (1 << state) == 0) continue;
        final next = ((state >= 2 || entry.$2) ? 2 : 0) +
            ((pos > 0 || state.isOdd) ? 1 : 0);
        dp[end] |= 1 << next;
      }
    }
  }
  return dp[joined.length] & (1 << 3) != 0;
}

/// Fix11 pad/leet trie over the segmentation vocabulary,
/// built once on first use and shared by every judging
/// call: history recording re-sanitises the whole library
/// per entry, so rebuilding the vocabulary or trie per
/// value made that quadratic path time out under suite
/// concurrency. The const word sets above are compile-time
/// and free; only these runtime structures needed caching.
final _credentialTrie = () {
  final children = <Map<String, int>>[{}];
  final partnerEnd = <bool>[false];
  final credentialEnd = <bool>[false];
  void addWord(String word, bool isCredential) {
    var node = 0;
    for (var i = 0; i < word.length; i++) {
      final ch = word[i];
      var child = children[node][ch];
      if (child == null) {
        child = children.length;
        children[node][ch] = child;
        children.add({});
        partnerEnd.add(false);
        credentialEnd.add(false);
      }
      node = child;
    }
    if (isCredential) {
      credentialEnd[node] = true;
    } else {
      partnerEnd[node] = true;
    }
  }

  for (final word in _partnerWords) {
    addWord(word, false);
  }
  for (final word in _credentialWords) {
    addWord(word, true);
  }
  return (children, partnerEnd, credentialEnd);
}();

/// Fix11: the judging patterns are compiled once and
/// shared, for the same quadratic-history reason as
/// the cached trie above.
final _camelHump = RegExp(r'([a-z0-9])([A-Z])');
final _camelAcronym = RegExp(r'([A-Z]+)([A-Z][a-z])');
final _nonLetter = RegExp(r'[^a-z]+');
final _credentialAssignmentPattern = RegExp(
  r'''(?:^|[\s?&#;,"'(){}\[\]<>/\\|]|(?=[$@%!~*^`]))'''
  r'''([$@%!~*^`_.\-0-9]*[A-Za-z][A-Za-z0-9]*'''
  r'''(?:[_.\-$@%!~*^`]+[A-Za-z0-9]+)*'''
  r'''[_.\-$@%!~*^`]*)'''
  r'''["']?\s*[)\]}>*`]*\s*["']?\s*(?:=>|->|:=|==|[:=])\s*\S''',
);
final _credentialMarkerPattern = RegExp(r'[_\.\-0-9$@%!~*^`(\[{<)\]}>]');
final _credentialHeaderPattern = RegExp(
  r'(?:^|\n)\s*([\$@%!~*^`(\[{<]*\s*[$@%!~*^`_.\-0-9]*[A-Za-z][A-Za-z0-9]*'
  r'(?:[_.\-$@%!~*^`]+[A-Za-z0-9]+)*'
  r'[_.\-$@%!~*^`]*'
  r'\s*[)\]}>*`]*)[ \t]+\S',
);
final _credentialWrappedPattern = RegExp(
  r'''(\$[\{\[\(]|[#%][\{\[\(]|\{\{|\[\[|[\{\[\(<`*])'''
  r'''(\s*)([$@%!~*^`]*)(\s*)([$@%!~*^`_.\-0-9]*[A-Za-z][A-Za-z0-9]*'''
  r'''(?:[_.\-$@%!~*^`]+[A-Za-z0-9]+)*'''
  r'''[_.\-$@%!~*^`]*)'''
  r'''(\s*)[$@%!~*^`]*(\s*)[)\]}>*`]''',
);
final _credentialPaddedPattern = RegExp(
  r'''([$@%!~*^`][$@%!~*^`_.\-0-9]*[A-Za-z][A-Za-z0-9]*'''
  r'''(?:[_.\-$@%!~*^`]+[A-Za-z0-9]+)*'''
  r'''[_.\-$@%!~*^`]*)(?![A-Za-z0-9])''',
);
final _credentialMidMarkedPattern = RegExp(
  r'''(?:^|[\s?&#;,"'(){}\[\]<>/\\|=:])'''
  r'''([$@%!~*^`_.\-0-9]*[A-Za-z][A-Za-z0-9]*'''
  r'''(?:[_.\-$@%!~*^`]+[A-Za-z0-9]+)*'''
  r'''[_.\-$@%!~*^`]*)(?![A-Za-z0-9])''',
);
final _credentialBarePattern = RegExp(
  r'^\s*([\$@%!~*^`(\[{<]*\s*[$@%!~*^`_.\-0-9]*[A-Za-z][A-Za-z0-9]*'
  r'(?:[_.\-$@%!~*^`]+[A-Za-z0-9]+)*'
  r'[_.\-$@%!~*^`]*'
  r'\s*[)\]}>*`]*)\s*$',
);

/// A credential assignment under a compound name (fix4
/// MEDIUM-6): auth_token=…, x-auth-token: …, client-secret=…,
/// refresh-token=…, csrf_token=…, secret_key=…,
/// "auth_token": "…", auth.token=…, authToken=… and the
/// space-separated header form X-Auth-Token …. The name is
/// split on _/-/dot and camelCase humps; any credential
/// segment poisons it. Innocent compounds survive: author=,
/// author_id=, tokenizer=, secretary=, sort_key=, user_id=
/// and width= carry no credential segment. A concatenated
/// spelling (authtoken=, clientsecret=) is judged by its
/// root+suffix / prefix+root shape, never by a bare prefix,
/// so author/authenticator-shaped words are not collateral.
/// Fix5: separator padding/repeats (_auth_token,
/// auth__token, auth--token), a digit suffix on the
/// credential name (password1, token1, secret123,
/// auth123) and the possessive concatenation mytoken
/// are the same assignment; author1, tokenizer1,
/// mytokenizer and kin stay innocent.
/// Fix6: a digit prefix (1token, 123password,
/// 1auth_token), dollar/at padding on the name, a digit
/// infix (password1a, auth1token, token123auth) and a
/// wrapped name ((auth_token), ${auth_token}) are the
/// same assignment; $author, @author, 1author and
/// $width stay innocent.
/// Fix7: percent/bang/tilde/star/caret/backtick padding
/// (%token, token%, `token`) in assignment, header, bare
/// and trailing (ekor) positions, a spaced wrapper in
/// mid-text (Song ( auth_token ) Live), interpolation
/// glued to a word (Song${token}Live), the residual
/// password$1 suffix, leetspeak names (t0ken, passw0rd)
/// and a mid-text header / arrow form (Song token->…)
/// are the same assignment; the innocent counterparts
/// (%author, author%, Song ( author ) Live,
/// Song${author}Live, author$1, auth0r, t0kenizer,
/// Song author->…) stay innocent.
/// Fix8: the composition of the two — a leetspeak name
/// carrying the residual $1 suffix (passw0rd$1, t0ken$1,
/// s3cret$1, p@ssword$1, pa$$word$1) — is the same
/// assignment in every position above, map key included;
/// the innocent compositions (auth0r$1, t0kenizer$1,
/// s3cretary$1, passw0rdless$1) stay innocent.
/// Fix9: the same composition in uppercase/mixed case
/// (PASSW0RD$1, PaSsW0rD$1, T0KEN$1), with a leading
/// leet symbol as the first letter ($ecret$1, @uth$1,
/// $ession$1) in every position above, and with residual
/// variants beyond the exact $1 (passw0rd$12,
/// passw0rd$$1, passw0rd$1$1, passw0rd$%1,
/// passw0rd$1live, t0ken$2) is the same assignment; the
/// innocent counterparts (AUTH0R$1, @uth0r$1) stay
/// innocent.
/// Fix10: a residual tail led by any leet symbol, with a
/// separator, a letter or a whole tail word in it
/// (passw0rd$-1, passw0rd@1, passw0rd!1, passw0rd$a1,
/// passw0rd$live, repeated $live$live), a separator
/// inside a leading-symbol name ($_ecret, @-uth,
/// $e_cret, and the same separator inside any credential
/// spelling: pass_word, $ec-ret), a residual after a
/// pad-plus-leet name ($5ecret$1, where a greedy residual
/// match used to swallow the whole name) and the
/// concatenated author compound (authortoken,
/// auth0rtoken) are the same assignment in every
/// position above, map key included; the innocent
/// counterparts (auth0r$-1, auth0r@1, auth0r!1,
/// auth0r$a1, auth0r$live, $_ecretary, @-uth0r,
/// $e_cretary, authortokenizer, tokenizer$live) stay
/// innocent. A long pad run is judged in bounded work:
/// runs past sixteen pads collapse to the distinct pads
/// they contain and the leading-pad readings are a
/// constant set, so a pad run cannot make judging
/// quadratic in its length.
/// Fix11: a separator and a pad interleaved before the
/// leet first letter ($_%ecret without the space,
/// @_%uth), a concatenated compound whose partner is an
/// innocent whole word (secretarytoken, authorstoken,
/// tokenauthors, and the same shape with any innocent
/// partner, plural root or third word), and a pad inside
/// a leet spelling (pa%$$word, pa$$$word) are the same
/// assignment in every position above, map key included;
/// the innocent counterparts ($_%ecretary, @_%uth0r,
/// secretarytokenizer, authorstokenizer,
/// tokenizerauthors, pa%$$wordless, pa$$$wordless) stay
/// innocent. The pad/leet reading is judged by a bounded
/// trie walk (each pad symbol read as its leet letter or
/// dropped, separators and numbering dropped, letters
/// consumed whole), so an innocent whole word that merely
/// contains a root (secretary, tokenizer, authors,
/// passwordless, authentic) never segments into one.
bool _hasCredentialAssignment(String rawValue) {
  // Fix10 pad-run bound: a run of more than sixteen pads
  // (or whitespace) carries no more meaning than the
  // distinct pads in it, in first-occurrence order:
  // %%%%...token and %token are the same reference,
  // $$$$...ecret and $ecret the same name, %%%%...author
  // stays innocent. Collapsing the run in the judging
  // copy (the stored value is never rewritten here)
  // keeps every pattern below linear in the run length
  // instead of rescanning it from each pad. Short runs
  // are untouched, so a leet spelling that needs its
  // exact pads (pa$$word, p@ssword) reads as before.
  final value = rawValue.replaceAllMapped(
    RegExp(r'[$@%!~*^`]{17,}|\s{17,}'),
    (match) {
      final run = match[0]!;
      if (run.trim().isEmpty) {
        return run.contains('\n') ? '\n' : ' ';
      }
      final distinct = <String>[];
      for (var i = 0; i < run.length; i++) {
        if (!distinct.contains(run[i])) distinct.add(run[i]);
      }
      return distinct.join();
    },
  );
  const keyPartners = {
    'api', 'access', 'secret', 'private', 'signing', 'session',
    'auth', 'client', 'master', 'encryption', 'bearer',
    'refresh', 'public', 'shared', 'consumer',
  };
  bool judgeName(String name) {
    final parts = name
        .replaceAllMapped(_camelHump, (m) => '${m[1]} ${m[2]}')
        .replaceAllMapped(_camelAcronym, (m) => '${m[1]} ${m[2]}')
        .toLowerCase()
        // Fix5/Fix6: digits are numbering or padding, never
        // letters of the name, wherever they sit: a digit
        // suffix (password1, auth123), prefix (1token,
        // 123password) or infix (password1a, auth1token,
        // token123auth) splits the name on the digit run.
        // author1a and tokenizer1a stay innocent because
        // author/tokenizer survive as whole parts.
        .split(_nonLetter)
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return false;
    if (parts.any(_credentialSegments.contains)) return true;
    if (parts.contains('key') &&
        parts.any((part) => part != 'key' && keyPartners.contains(part))) {
      return true;
    }
    final joined = parts.join();
    if (_joinedCredentialRoots.any(joined.contains)) return true;
    if (parts.length == 1) {
      // Fix11: secretarytoken / tokenauthors / a triple
      // compound segments whole into an innocent partner
      // plus a credential word; secretarytokenizer and
      // kin segment into innocent words only.
      if (_isCompoundCredential(joined)) return true;
      for (final root in _strongCredentialRoots) {
        if (joined.startsWith(root) &&
            _knownCompoundWords.contains(joined.substring(root.length))) {
          return true;
        }
        if (joined.endsWith(root) &&
            _knownCompoundWords.contains(
              joined.substring(0, joined.length - root.length),
            )) {
          return true;
        }
      }
    }
    return false;
  }

  // Fix11 pad/leet reading: a name whose pads sit inside
  // the spelling (pa%$$word, pa$$$word, $_%ecret, @_%uth)
  // is judged by every reading of its pad symbols, in one
  // bounded trie walk over the segmentation vocabulary:
  // $ reads as s or drops, @ as a or drops, ! as i or
  // drops, the other pads and separators drop, a digit
  // reads as its leet letter or drops as numbering, and
  // a letter is consumed whole as itself. The name is a
  // credential when some reading is one credential word
  // (password, secret, auth) or a compound segmentation
  // carrying one (secretary|token, author|password); an
  // innocent whole word (secretary, tokenizer, authors,
  // passwordless) is a single partner word in the trie
  // and no reading of it reaches a credential state,
  // because its root-shaped prefix is not a word boundary
  // the walk can take (secret|ary, token|izer, auth|ors
  // and password|less all die on the fragment). The trie
  // is built once per value, on first use, and the walk
  // is linear in the name length times the live states,
  // which the trie shape keeps small; the trie itself is
  // built once and cached above. A name past 128
  // characters is judged by its peeled effective form and
  // the readings below instead.
  bool dpCredentialReading(String source) {
    if (source.length > 128) return false;
    if (!source.contains(RegExp(r'[$@%!~*^`_\-.0-9]'))) {
      return false;
    }
    final (children, partnerEnd, credentialEnd) = _credentialTrie;
    // State: node * 6 + hasCredential * 3 + wordCountCap,
    // where wordCountCap caps at 2. A word-end node also
    // closes epsilon-style to the root with the word
    // counted, so the next word can start while a longer
    // word through the same node stays live (token beside
    // tokenizer, secret beside secretary).
    Set<int> closure(Set<int> input) {
      final out = {...input};
      final stack = [...input];
      while (stack.isNotEmpty) {
        final state = stack.removeLast();
        final node = state ~/ 6;
        if (node == 0) continue;
        if (!partnerEnd[node] && !credentialEnd[node]) continue;
        final rest = state % 6;
        final hasCredential = rest ~/ 3 == 1 || credentialEnd[node];
        final count = rest % 3;
        final rootState =
            (hasCredential ? 3 : 0) + (count < 2 ? count + 1 : 2);
        if (out.add(rootState)) stack.add(rootState);
      }
      return out;
    }

    var states = closure({0});
    for (var i = 0; i < source.length; i++) {
      final unit = source.codeUnitAt(i);
      final readings = <String>[];
      var droppable = false;
      if ((unit >= 0x41 && unit <= 0x5A) ||
          (unit >= 0x61 && unit <= 0x7A)) {
        readings.add(source[i].toLowerCase());
      } else if (unit >= 0x30 && unit <= 0x39) {
        droppable = true;
        switch (source[i]) {
          case '0':
            readings.add('o');
          case '1':
            readings.addAll(['i', 'l']);
          case '3':
            readings.add('e');
          case '4':
            readings.add('a');
          case '5':
            readings.add('s');
          case '7':
            readings.add('t');
          case '8':
            readings.add('b');
        }
      } else if (source[i] == r'$') {
        droppable = true;
        readings.add('s');
      } else if (source[i] == '@') {
        droppable = true;
        readings.add('a');
      } else if (source[i] == '!') {
        droppable = true;
        readings.add('i');
      } else {
        droppable = true;
      }
      final next = <int>{};
      for (final state in states) {
        if (droppable) next.add(state);
        final node = state ~/ 6;
        final rest = state % 6;
        for (final letter in readings) {
          final child = children[node][letter];
          if (child != null) next.add(child * 6 + rest);
        }
      }
      if (next.isEmpty) return false;
      states = closure(next);
    }
    return states.any(
      (state) => state ~/ 6 == 0 && (state % 6) ~/ 3 == 1 && state % 3 >= 1,
    );
  }

  bool nameIsCredential(String name) {
    // Fix7 leetspeak readings (t0ken, passw0rd, s3cret,
    // auth_t0ken): digits/symbols read as letters, with
    // 1 read as i, as l, or kept as numbering (t0ken1).
    // Innocent leet survives as a whole word: auth0r,
    // t0kenizer, s3cretary and passw0rdless are judged
    // author/tokenizer/secretary/passwordless, never by
    // a bare credential prefix.
    String baseLeet(String reading) => reading
        .replaceAll('0', 'o')
        .replaceAll('3', 'e')
        .replaceAll('4', 'a')
        .replaceAll('5', 's')
        .replaceAll('7', 't')
        .replaceAll('8', 'b')
        .replaceAll('@', 'a')
        .replaceAll(r'$', 's')
        .replaceAll('!', 'i');

    // A leading padding run is judged every way it can
    // be read (fix8/fix9), in a constant number of
    // readings (fix10): raw, with the whole run stripped
    // as padding, and with a single $ or @ kept as the
    // leet first letter while the rest of the run drops.
    // $auth0r reads sauthor and author; $ecret reads
    // secret and ecret; $$ecret and %$ecret still reach
    // $ecret; @uth0r reads author and uthor. Stripping
    // the run one pad at a time (the fix9 form) copied
    // every suffix of the run, which is quadratic work
    // and memory in the run length; no intermediate
    // suffix reads as a credential that the raw, stripped
    // or single-symbol reading does not, because a pad
    // suffix only prefixes s/a/i letters or a split to
    // the same body. No single reading decides
    // innocence: the exemption below requires that no
    // reading at all judges credential.
    // Fix11: separators interleave with the leading pad
    // run ($_%ecret, @_%uth without the space), so the
    // run is pads and separators together and the single
    // kept $/@ reading reaches $ecret / @uth, while the
    // innocent $_%ecretary / @_%uth0r reach secretary /
    // author the same way.
    const padChars = ' \t\r\n\$@%!~*^`([{<_-.';
    List<String> variants(String s) {
      var i = 0;
      while (i < s.length && padChars.contains(s[i])) {
        i++;
      }
      if (i == 0 || i == s.length) return [s];
      final run = s.substring(0, i);
      final body = s.substring(i);
      return {
        s,
        body,
        if (run.contains(r'$')) '\$$body',
        if (run.contains('@')) '@$body',
      }.toList();
    }

    bool isAlnum(String ch) =>
        (ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39) ||
        (ch.codeUnitAt(0) >= 0x41 && ch.codeUnitAt(0) <= 0x5A) ||
        (ch.codeUnitAt(0) >= 0x61 && ch.codeUnitAt(0) <= 0x7A);
    bool isPadSymbol(String ch) => r'$@%!~*^`'.contains(ch);

    // A peeled residual tail that itself spells a
    // credential (author$token, author$t0ken,
    // author$ecret, author$1-token) earns no innocent
    // exemption from the stripped base; a junk tail
    // ($live, $a1, $-1, @1, $auth0r, $tokenizer) does
    // not. The tail is judged whole (symbol as leet
    // letter), by its word groups, and joined, so
    // $pass_word and $1token are caught too. Each tail
    // is a disjoint slice of the name, so judging every
    // peeled tail stays linear in the name length.
    bool tailIsCredential(String tail) {
      final readings = <String>{};
      void addReading(String s) {
        final base = baseLeet(s);
        for (final reading in [
          base.replaceAll('1', 'i'),
          base.replaceAll('1', 'l'),
          base,
        ]) {
          readings.add(reading);
          readings.add(reading.toLowerCase());
          readings.add(reading.replaceAll(RegExp(r'[_\-.]'), ''));
          readings.add(
            reading.toLowerCase().replaceAll(RegExp(r'[_\-.]'), ''),
          );
        }
      }

      addReading(tail);
      final groups = tail
          .split(RegExp(r'[^A-Za-z0-9@$!]+'))
          .where((group) => group.isNotEmpty)
          .toList();
      // A group is judged with its leading symbol as a
      // leet letter ($ecret, @uth) and with the symbol
      // stripped as padding ($token, $session,
      // $password), exactly as a leading-pad name is;
      // judging only the leet reading would let
      // author$token read as the innocent authorstoken.
      String stripPads(String group) =>
          group.replaceAll(RegExp(r'^[$@%!~*^`]+'), '');
      for (final group in groups) {
        addReading(group);
        final stripped = stripPads(group);
        if (stripped.isNotEmpty && stripped != group) {
          addReading(stripped);
          if (group.startsWith(r'$') || group.startsWith('@')) {
            addReading(group[0] + stripped);
          }
        }
      }
      if (groups.length > 1) {
        addReading(groups.join());
        addReading(groups.map(stripPads).join());
      }
      return readings.any(judgeName);
    }

    // Fix8/fix9/fix10 residual: a trailing symbol-led
    // tail is not leetspeak. The exact $1 of fix8 and
    // the $-led digit cluster of fix9 generalize to a
    // tail led by any pad symbol, carrying a separator,
    // a digit, a letter or a whole tail word, repeated:
    // passw0rd$-1, passw0rd@1, passw0rd!1, passw0rd$a1,
    // passw0rd$live, passw0rd$live$live and t0ken$2 all
    // strip to the name they spell. Tails are peeled
    // from the end by index, one symbol-led group at a
    // time, never by a greedy match from the first
    // symbol: $5ecret$1 peels only its final $1 (the
    // fix9 pattern matched $5ecret$1 whole and stripped
    // nothing), and pa$$word$1 keeps pa$$word as a
    // judged intermediate prefix. Peeling is a single
    // backward scan, so a name built from thousands of
    // $1 or $live groups costs linear work; only
    // intermediate prefixes short enough to spell a
    // credential name are judged as readings, because a
    // longer obscured compound still carries its
    // credential segment in the unstripped reading. A
    // tail at the very start ($ecret, $_ecret) strips
    // nothing: there is no name before it, and the
    // leading-symbol readings judge it instead. The
    // unstripped readings stay judged below, so a tail
    // that itself carries a credential segment
    // (auth0r$1token, author$1-token) earns no innocent
    // exemption from the stripped reading.
    var end = name.length;
    const trailingChars = ' \t\r\n\$@%!~*^`)]}>_-.';
    while (end > 0 && trailingChars.contains(name[end - 1])) {
      end--;
    }
    var firstLetter = name.length;
    for (var i = 0; i < name.length; i++) {
      final unit = name.codeUnitAt(i);
      if ((unit >= 0x41 && unit <= 0x5A) ||
          (unit >= 0x61 && unit <= 0x7A)) {
        firstLetter = i;
        break;
      }
    }
    final intermediates = <String>[];
    var peelEnd = end;
    while (peelEnd > 0) {
      var i = peelEnd;
      while (i > 0 && (isAlnum(name[i - 1]) || '_-.'.contains(name[i - 1]))) {
        i--;
      }
      var groupStart = i;
      while (groupStart > 0 && isPadSymbol(name[groupStart - 1])) {
        groupStart--;
      }
      if (groupStart == i || groupStart == 0 || firstLetter >= groupStart) {
        break;
      }
      if (tailIsCredential(name.substring(groupStart, peelEnd))) {
        return true;
      }
      peelEnd = groupStart;
      if (peelEnd <= 96) {
        intermediates.add(name.substring(0, peelEnd));
      }
      // Trailing pads/separators between groups belong
      // to the tail just peeled, not to the base name.
      while (peelEnd > 0 && trailingChars.contains(name[peelEnd - 1])) {
        peelEnd--;
      }
      if (peelEnd <= 96 && peelEnd > 0) {
        intermediates.add(name.substring(0, peelEnd));
      }
    }
    final effective = name.substring(0, peelEnd);
    // Fix11: the pad/leet trie reading of the whole name,
    // its peeled effective form and each intermediate
    // prefix (pa%$$word, pa$$$word, $_%ecret, @_%uth, and
    // the same with a residual tail peeled off).
    for (final source in {name, effective, ...intermediates}) {
      if (dpCredentialReading(source)) return true;
    }

    // Fix9 case: a leet digit reads as a lowercase
    // letter, so an uppercase/mixed name (PASSW0RD,
    // PaSsW0rD, T0KEN) would tear at the false camel
    // hump the substitution creates (PASSWoRD). Every
    // reading is therefore also judged lowercased,
    // where it reads whole (password, token); the
    // original-case reading stays judged too, so a real
    // camel compound (authorToken, auth0rToken) still
    // splits and blocks the innocent exemption.
    // Fix10 separator: a separator inside the spelling
    // ($_ecret, @-uth, $e_cret, pass_word, $ec-ret) is
    // not a word boundary either, so every reading is
    // also judged with separators removed, where it
    // reads whole (secret, auth, password). The
    // separated reading stays judged too, and innocent
    // separated spellings read whole as themselves
    // ($_ecretary, @-uth0r, $e_cretary, token_izer,
    // pass_wordless), so they earn the exemption below.
    final readings = <String>{};
    for (final source in {name, effective, ...intermediates}) {
      for (final variant in variants(source)) {
        final base = baseLeet(variant);
        for (final reading in [
          base.replaceAll('1', 'i'),
          base.replaceAll('1', 'l'),
          base,
        ]) {
          readings.add(reading);
          readings.add(reading.toLowerCase());
          readings.add(reading.replaceAll(RegExp(r'[_\-.]'), ''));
          readings.add(
            reading.toLowerCase().replaceAll(RegExp(r'[_\-.]'), ''),
          );
        }
      }
    }
    // An innocent leet word read whole (auth0r, AUTH0R,
    // @uth0r, auth3ntic, t0kenizer, s3cretary,
    // passw0rdless) is not poisoned by the raw digit
    // split (auth + r); a reading that still carries a
    // credential segment (auth0r_token, authorToken,
    // auth0r$1token) earns no exemption.
    const innocentLeetWords = {
      'author', 'authors', 'authorship', 'tokenizer',
      'tokenize', 'secretary', 'authentic', 'authorized',
      'authorize', 'passwordless', 'width', 'height',
    };
    final anyReadingJudges = readings.any(judgeName);
    if (!anyReadingJudges) {
      for (final reading in readings) {
        final parts = reading.toLowerCase().split(_nonLetter)
            .where((part) => part.isNotEmpty);
        if (parts.any(
          (part) => innocentLeetWords.any(part.startsWith),
        )) {
          return false;
        }
      }
    }
    if (judgeName(effective)) return true;
    return anyReadingJudges;
  }

  // name=value / name: value / "name": "value" / name=>value,
  // at a word boundary that is not a letter or digit (so a
  // longer innocent word ending in a root is not split).
  // Fix6: dollar/at padding is a boundary too, the name may
  // carry a digit prefix, and a closing wrapper bracket may
  // sit between the name and the operator. The name itself
  // is judged by nameIsCredential, so $author, @author,
  // 1author and $width assignments stay innocent.
  // Fix7: %!~*^` padding joins $/@ as boundary, infix and
  // trailing (ekor) padding (token%=, password$1=), and
  // the arrow operator (Song token->…) is an assignment
  // wherever it sits; %author, author%=, author$1= and
  // Song author->… stay innocent.
  // Fix9: the leading pad run is captured into the name
  // (see nameIsCredential variants), not consumed as
  // boundary, and a pad glued to a word starts the match
  // by lookahead, so $ecret=, @uth= and Song$ession=
  // judge the symbol as the leet first letter while
  // $author=, @uth0r$1= and %author= stay innocent.
  for (final match in _credentialAssignmentPattern.allMatches(value)) {
    if (nameIsCredential(match[1]!)) return true;
  }
  // A marker distinguishes a header/reference name from a
  // bare title word: a separator, a digit, padding
  // ($@%!~*^`) or a wrapper bracket.
  // Fix10: a concatenated credential compound is its
  // own marker. authortoken / authtoken / clientsecret
  // in header, bare or mid-text position is a reference
  // name, not a title word, even though it carries no
  // separator, digit or pad. The shape is the same
  // root-plus-known-partner shape judgeName uses, so a
  // bare title word (Token, Author, Tokenizer,
  // Secretary, Passwordless, Authentic) is no compound
  // and keeps the marker protection.
  bool hasCompoundMarker(String name) {
    final joined = name.toLowerCase().replaceAll(_nonLetter, '');
    if (joined.length < 6) return false;
    if (_joinedCredentialRoots.any(joined.contains)) return true;
    // Fix11: the segmentation shape judgeName uses, so
    // secretarytoken / tokenauthors / a triple compound
    // is its own marker in header, bare and mid-text
    // position, while secretarytokenizer, tokenizer and
    // secretary carry no credential segment and keep the
    // marker protection.
    return _isCompoundCredential(joined);
  }

  bool isMarked(String name) =>
      _credentialMarkerPattern.hasMatch(name) || hasCompoundMarker(name);
  // Space-separated header form, marked names only, so a
  // title like "Token Ring" is never an assignment:
  // X-Auth-Token abc…, auth_token abc…, and (fix6) the
  // digit-prefixed, padded, wrapped and digit-infix forms
  // 1auth_token abc…, $auth_token abc…, (auth_token) abc…,
  // auth1token abc… . A bare single word carries no marker
  // and is skipped; $author / 1author headers are judged
  // by name and stay innocent.
  for (final match in _credentialHeaderPattern.allMatches(value)) {
    final name = match[1]!;
    if (isMarked(name) && nameIsCredential(name)) {
      return true;
    }
  }
  // A wrapped credential reference with no operator at all
  // (fix6): (auth_token), ${auth_token} and ${token}
  // anywhere in the value. A plain parenthesised single
  // word mid-text is a title, not a reference; innocent
  // wrapped names ((author), ${author}, ${width}) are
  // judged by name and stay.
  // Fix7: spaces inside the wrapper in mid-text
  // (Song ( auth_token ) Live, Song ${ token } Live) and
  // interpolation glued to a word (Song${token}Live,
  // Song{{token}}Live) are the same reference, so no word
  // boundary is required before the opener; the spaced /
  // glued innocent forms (Song ( author ) Live,
  // Song${author}Live) stay.
  for (final match in _credentialWrappedPattern.allMatches(value)) {
    final opener = match[1]!;
    // Fix9: the inner pad run belongs to the name, so
    // ${$ecret$1} and ( @uth$1 ) judge the leading
    // symbol as the leet first letter.
    final name = match[3]! + match[5]!;
    final strongOpener = opener.startsWith(r'$') ||
        opener.startsWith('#') ||
        opener.startsWith('%') ||
        opener == '{{' ||
        opener == '[[';
    // Spaces inside the wrapper are reference syntax, not
    // a title parenthesis: Song { password } Live and
    // Song ( token ) Live go, Song ( author ) Live stays.
    final spaced = match[2]!.isNotEmpty ||
        match[4]!.isNotEmpty ||
        match[6]!.isNotEmpty ||
        match[7]!.isNotEmpty;
    if ((strongOpener || spaced || isMarked(name)) &&
        nameIsCredential(name)) {
      return true;
    }
  }
  // A padded credential reference with no operator
  // (fix6 $/@, fix7 %!~*^`): $token, @auth_token, %token,
  // `token`, *token* anywhere, even glued to a word
  // (Song%token). $author, %author, `author` and $width
  // references are judged by name and stay.
  // Fix9: the pad run is captured into the name, so a
  // padded leading-symbol name ($ecret, $$ecret,
  // %$ecret, @uth) judges whole in nameIsCredential.
  for (final match in _credentialPaddedPattern.allMatches(value)) {
    if (nameIsCredential(match[1]!)) return true;
  }
  // A marked credential name in mid-text with no operator
  // (fix7 header tengah / ekor / residual): Song
  // auth_token abc…, Song token% live, Song password$1
  // live, Song t0ken live. The marker (separator, digit,
  // padding) distinguishes it from a title word, so
  // Song Token Ring stays, as do marked innocent names
  // (Song author_id …, Song author% live, Song author$1
  // live, Song auth0r live, Song width300 live).
  for (final match in _credentialMidMarkedPattern.allMatches(value)) {
    final name = match[1]!;
    if (isMarked(name) && nameIsCredential(name)) {
      return true;
    }
  }
  // A bare marked name as the whole value (fix6): 1token,
  // 123password, password1a, (auth_token), and (fix7)
  // %token, token%, `token`, password$1, t0ken. A bare single
  // title word carries no marker and stays, as do marked
  // innocent names (1author, (author), width300).
  final bareMatch = _credentialBarePattern.firstMatch(value);
  if (bareMatch != null) {
    final name = bareMatch[1]!;
    if (isMarked(name) && nameIsCredential(name)) {
      return true;
    }
  }
  return false;
}

/// One surface form of a string value that is itself a URL
/// or credential under an innocent key. Every URL form
/// goes — scheme URLs, protocol-relative, bare domains,
/// UNC and backslash forms, magnet/data/blob/file — as do
/// JWTs, bearer/basic credentials, auth header lines
/// (Authorization, Proxy-Authorization, Auth, Proxy-Auth,
/// X-Amz-*, …), cookie/session assignments (sessionid,
/// PHPSESSID, sid, hdnea, …), signed-query strings,
/// media/manifest file names, sensitive path segments and
/// long opaque token-shaped strings. A plain id, title or
/// seed is none of those and survives verbatim.
bool _isSensitiveValueForm(String raw) {
  final value = _foldConfusables(raw.trim());
  if (value.isEmpty) return false;
  final lower = value.toLowerCase();
  if (lower.contains('://') ||
      lower.startsWith('//') ||
      lower.contains('www.') ||
      lower.contains('-----begin') ||
      lower.contains('magnet:') ||
      lower.contains('urn:btih') ||
      lower.contains(r'/\') ||
      lower.contains(r'\/')) {
    return true;
  }
  // UNC share (\\server\share) and backslash scheme forms
  // (https:\\cdn, C:\path).
  if (lower.startsWith(r'\\') ||
      RegExp(r'[a-z][a-z0-9+.-]{0,31}:\\').hasMatch(lower) ||
      RegExp(r'^[a-z]:[\\/]').hasMatch(lower)) {
    return true;
  }
  // Any explicit scheme: https:, magnet:, data:, blob:,
  // file:, ftp:, ws:, rtmp:, ipfs:, intent:, …
  if (RegExp(r'^[a-z][a-z0-9+.-]{1,31}:\S').hasMatch(lower)) return true;
  // Bare domain with a path/query/fragment: cdn.example/x.
  if (RegExp(
    r'^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}([/?#]|$)',
  ).hasMatch(lower)) {
    return true;
  }
  // Bare IP host (with or without port/path).
  if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}([:/]|$)').hasMatch(lower) ||
      lower.startsWith('[')) {
    return true;
  }
  // Media / manifest file names anywhere in the value.
  if (RegExp(
    r'\.(mp3|m4a|aac|ogg|opus|flac|wav|m3u8|mpd|mp4|webm|mkv|ts)([?#\s]|$)',
  ).hasMatch(lower)) {
    return true;
  }
  // Sensitive path segment: /embed/…, redirect?…, dl/… .
  if (RegExp(
    r'(^|[/._-])(embed|redirect|stream|download|proxy|manifest|hls|dash|dl|mp3)([/._?#=-]|$)',
  ).hasMatch(lower)) {
    return true;
  }
  // JWT (header.payload.signature, base64url) anywhere.
  if (RegExp(
    r'eyj[a-z0-9_-]{8,}\.[a-z0-9_-]{8,}\.[a-z0-9_-]{8,}',
  ).hasMatch(lower)) {
    return true;
  }
  // Generic three-part base64url token (JWT-shaped).
  if (RegExp(
    r'^[a-z0-9_-]{10,}\.[a-z0-9_-]{10,}\.[a-z0-9_-]{10,}$',
  ).hasMatch(lower)) {
    return true;
  }
  // Compound credential assignments (fix4): auth_token=…,
  // x-auth-token: …, client-secret=… and kin.
  if (_hasCredentialAssignment(value)) return true;
  // Credential assignments in any wrapper: cookie pairs,
  // query strings, header-style `name: value`, bare
  // `name=value` (fix3: sessionid/PHPSESSID/sid/hdnea/
  // X-Amz-* and the derivation family included).
  if (RegExp(
    r'(^|[?&#;,\s])(authorization|proxy-authorization|auth|proxy-auth|cookie|set-cookie|session|sessionid|phpsessid|sid|token|access_token|refresh_token|jwt|sig|signature|expires|key|api[-_]?key|hdnea|x-amz-[a-z-]+|awsaccesskeyid|policy|credential|hmac|nonce|salt|checksum|digest|passkey|secret|password)\s*[:=]\s*\S',
  ).hasMatch(lower)) {
    return true;
  }
  // Bearer/basic credentials and raw header lines.
  if (RegExp(r'^(bearer|basic)\s+\S+').hasMatch(lower)) return true;
  if (RegExp(
    r'^(authorization|proxy-authorization|auth|proxy-auth|sessionid|phpsessid)\s+\S+',
  ).hasMatch(lower)) {
    return true;
  }
  if (RegExp(
    r'(^|\n)\s*(authorization|proxy-authorization|auth|proxy-auth|cookie|set-cookie|x-[a-z0-9-]+)\s*:',
  ).hasMatch(lower)) {
    return true;
  }
  // Long opaque token-shaped string: no spaces, token
  // charset, mixed letters+digits, many distinct characters.
  // A repeated-character filler or a short id is not this.
  if (value.length >= 40 &&
      !value.contains(RegExp(r'\s')) &&
      RegExp(r'^[a-zA-Z0-9._~+/=-]+$').hasMatch(value) &&
      RegExp(r'[a-zA-Z]').hasMatch(value) &&
      RegExp(r'[0-9]').hasMatch(value) &&
      value.split('').toSet().length >= 12) {
    return true;
  }
  return false;
}

bool _isSensitiveStringValue(String raw) {
  for (final variant in _decodedVariants(raw)) {
    if (_isSensitiveValueForm(variant)) return true;
  }
  return false;
}

/// Cover art is the one URL the library keeps, and only
/// under a true image allowlist (fix3): public https, no
/// userinfo, no fragment, an image file extension on the
/// final path segment, no sensitive path segment in any
/// decoding, and a query made only of image-sizing
/// parameters with plain values. Anything else — a
/// redirect/embed/stream path wearing a `.png`, a token
/// or non-image query, a fragment — is dropped, never
/// stored. A dropped cover degrades to the placeholder;
/// a stored stream/credential URL would not degrade.
/// A path segment (or dotted part of one) that is itself
/// token-shaped (fix4): a long hex blob, a mixed-case
/// opaque string, or a long digit-heavy base36 string. A
/// hyphenated slug with a year is none of those; a CDN
/// hash filename is, and dropping it only degrades the
/// cover to the placeholder.
bool _isTokenShapedSegment(String segment) {
  if (segment.length < 24) return false;
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(segment)) return false;
  final distinct = segment.split('').toSet().length;
  final digits = RegExp(r'[0-9]').allMatches(segment).length;
  if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(segment)) return true;
  if (RegExp(r'[a-z]').hasMatch(segment) &&
      RegExp(r'[A-Z]').hasMatch(segment) &&
      digits > 0 &&
      distinct >= 14) {
    return true;
  }
  return segment.length >= 32 && digits >= 6 && distinct >= 14;
}

/// The library cover allowlist, exported for display
/// surfaces (R79 review HIGH-2): a live track's cover has
/// only passed the loose public-https mapping check, so
/// the player re-validates with exactly this rule before
/// fetching anything — a token/signature/fragment cover
/// degrades to the placeholder, never a request or a
/// cached credential.
bool isSafeEchoCoverUrl(String raw) => _isSafeCoverUrl(raw);

bool _isSafeCoverUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty ||
      trimmed.contains(RegExp(r'[\s\\]')) ||
      trimmed.contains('#')) {
    return false;
  }
  // NUL and other controls, literal or percent-encoded
  // (fix4): c%00.png and c.png%00… are not image paths a
  // downstream decoder may read as c / c.png.
  if (trimmed.codeUnits.any(
        (unit) => unit < 0x20 || unit == 0x7F,
      ) ||
      RegExp(r'%[01][0-9a-fA-F]|%7[fF]').hasMatch(trimmed)) {
    return false;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !isPublicHttpsUrl(uri)) return false;
  if (uri.userInfo.isNotEmpty || uri.hasFragment) return false;
  for (final label in uri.host.toLowerCase().split('.')) {
    if (const {
      'stream', 'download', 'embed', 'redirect', 'proxy',
      'token', 'auth', 'session', 'secret', 'magnet', 'dl',
    }.contains(label)) {
      return false;
    }
  }
  // Encoded separators in the path hide a second URL or a
  // sensitive segment from a surface reading.
  final rawPath = uri.path;
  for (final variant in _decodedVariants(rawPath)) {
    final lower = variant.toLowerCase();
    if (lower.contains('://') ||
        lower.contains('?') ||
        lower.contains('#') ||
        lower.contains(r'\')) {
      return false;
    }
    final rawSegments = variant.split('/');
    final lowerSegments = lower.split('/');
    for (var segAt = 0; segAt < lowerSegments.length; segAt++) {
      final segment = lowerSegments[segAt];
      if (segment.isEmpty) continue;
      // Token shape is judged on the original case too:
      // lowercasing first would hide a mixed-case token.
      final rawSegment =
          segAt < rawSegments.length ? rawSegments[segAt] : segment;
      if (_isTokenShapedSegment(rawSegment) ||
          rawSegment.split('.').any(_isTokenShapedSegment)) {
        return false;
      }
      final stem = segment.split('.').first;
      // A dotted part can carry the poison on its own
      // (c.token.png), and a segment can be token-shaped
      // or a credential assignment (fix4).
      for (final part in segment.split('.')) {
        if (const {
              'stream', 'download', 'embed', 'redirect', 'proxy',
              'manifest', 'hls', 'dash', 'dl', 'magnet', 'token',
              'auth', 'session', 'cookie', 'secret', 'password',
              'signature', 'signed', 'playback', 'play', 'mp3',
              'source', 'src', 'url', 'uri', 'link', 'location',
            }.contains(part) ||
            _isTokenShapedSegment(part)) {
          return false;
        }
      }
      if (_isTokenShapedSegment(segment) ||
          _hasCredentialAssignment(segment)) {
        return false;
      }
      const sensitiveSegments = {
        'stream', 'download', 'embed', 'redirect', 'proxy',
        'manifest', 'hls', 'dash', 'dl', 'magnet', 'token',
        'auth', 'session', 'cookie', 'secret', 'password',
        'signature', 'signed', 'playback', 'play', 'mp3',
        'source', 'src', 'url', 'uri', 'link', 'location',
      };
      if (sensitiveSegments.contains(stem) ||
          const [
            'stream', 'download', 'embed', 'redirect', 'token',
            'auth', 'session', 'secret', 'signature', 'magnet',
            'manifest', 'playback', 'phpsessid', 'hdnea',
          ].any(stem.contains)) {
        return false;
      }
      if (RegExp(
        r'\.(mp3|m4a|aac|ogg|opus|flac|wav|m3u8|mpd|mp4|webm|mkv|ts|svg|html?|php|jsp|aspx?)(\.|$)',
      ).hasMatch(segment)) {
        return false;
      }
    }
  }
  final path = rawPath.toLowerCase();
  const imageExtensions = [
    '.jpg', '.jpeg', '.png', '.webp', '.gif', '.avif', '.bmp',
  ];
  if (!imageExtensions.any(path.endsWith)) return false;
  // Image-sizing parameters only, each with a value shape
  // that cannot carry a token (fix4): ?size=<opaque> and
  // ?w=<jwt> are not sizing. Raw pairs are judged one by
  // one so a duplicate key cannot hide behind the parser's
  // last-value-wins map, and a bare key or a semicolon
  // separator is not a sizing query at all.
  final imageQueryShapes = <String, RegExp>{
    'w': RegExp(r'^\d{1,5}$'),
    'h': RegExp(r'^\d{1,5}$'),
    'width': RegExp(r'^\d{1,5}$'),
    'height': RegExp(r'^\d{1,5}$'),
    'quality': RegExp(r'^\d{1,3}$'),
    'q': RegExp(r'^\d{1,3}$'),
    'blur': RegExp(r'^\d{1,3}$'),
    'dpr': RegExp(r'^\d(\.\d{1,2})?$'),
    'format': RegExp(r'^(jpg|jpeg|png|webp|gif|avif|bmp|auto)$'),
    'fm': RegExp(r'^(jpg|jpeg|png|webp|gif|avif|bmp|auto)$'),
    'fit': RegExp(
      r'^(cover|contain|fill|inside|outside|crop|scale-down|pad|thumb|max|min|clamp)$',
    ),
    'crop': RegExp(
      r'^(top|bottom|left|right|center|entropy|attention|faces|focalpoint|edges|hflip|vflip)(,(top|bottom|left|right|center|entropy|attention|faces|focalpoint|edges|hflip|vflip))*$',
    ),
    'auto': RegExp(
      r'^(format|compress|enhance|redeye|brightness|contrast)(,(format|compress|enhance|redeye|brightness|contrast))*$',
    ),
    'lossless': RegExp(r'^(0|1|true|false)$'),
    'resize': RegExp(
      r'^(\d{1,5}x\d{1,5}|\d{1,5},\d{1,5}|\d{1,5})$',
    ),
    'size': RegExp(
      r'^(\d{1,5}x\d{1,5}|\d{1,5},\d{1,5}|\d{1,5}|tiny|small|medium|large|huge|thumb|thumbnail|original|default)$',
    ),
    'thumb': RegExp(r'^(\d{1,5}x\d{1,5}|\d{1,5}|0|1|true|false)$'),
    'thumbnail': RegExp(
      r'^(\d{1,5}x\d{1,5}|\d{1,5}|tiny|small|medium|large|original|default)$',
    ),
  };
  if (uri.query.contains(';')) return false;
  if (uri.query.isNotEmpty) {
    for (final pair in uri.query.split('&')) {
      final eq = pair.indexOf('=');
      if (eq <= 0 || eq == pair.length - 1) return false;
      String key;
      String value;
      try {
        key = Uri.decodeQueryComponent(pair.substring(0, eq));
        value = Uri.decodeQueryComponent(pair.substring(eq + 1));
      } catch (_) {
        return false;
      }
      final shape = imageQueryShapes[key.toLowerCase()];
      if (shape == null) return false;
      if (!shape.hasMatch(value.toLowerCase())) return false;
      if (_isSensitiveStringValue(value)) return false;
    }
  }
  if (RegExp(r'%2f|%5c|%3f|%23|%26|%3d', caseSensitive: false)
      .hasMatch(uri.query)) {
    return false;
  }
  return true;
}

/// Deep-validates an opaque track payload for persistence.
/// Only JSON-shaped values survive; anything else (a live
/// object, a non-finite number, an over-long string, nesting
/// past the depth cap, a node flood) makes the whole payload
/// unpersistable rather than silently altered. The one
/// deliberate alteration is stripping sensitive keys/values
/// (see [_isSensitiveTrackKey]): stream and credential
/// material is never persisted, even inside an opaque payload.
Map<String, dynamic>? sanitizeEchoTrackJson(Map<String, dynamic> raw) {
  var nodes = 0;
  Object? walk(Object? value, int depth) {
    if (++nodes > 512 || depth > 8) return _invalid;
    if (value == null || value is bool) return value;
    if (value is num) return value.isFinite ? value : _invalid;
    if (value is String) return value.length <= 8192 ? value : _invalid;
    if (value is List) {
      final out = <dynamic>[];
      for (final entry in value) {
        if (entry is String && _isSensitiveStringValue(entry)) continue;
        final walked = walk(entry, depth + 1);
        if (identical(walked, _invalid)) return _invalid;
        out.add(walked);
      }
      return out;
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is! String || key.isEmpty || key.length > 256) {
          return _invalid;
        }
        if (_isSensitiveTrackKey(key)) continue;
        if (entry.value is String &&
            _isSensitiveStringValue(entry.value as String)) {
          continue;
        }
        final walked = walk(entry.value, depth + 1);
        if (identical(walked, _invalid)) return _invalid;
        out[key] = walked;
      }
      return out;
    }
    return _invalid;
  }

  final result = walk(raw, 0);
  if (result is! Map<String, dynamic>) return null;
  if (utf8.encode(jsonEncode(result)).length > echoMaxTrackJsonBytes) {
    return null;
  }
  return result;
}

const Object _invalid = Object();

/// Serializes a track for local persistence, or null when its
/// opaque payload cannot be persisted faithfully. No stream
/// URL, header or token is ever written.
Map<String, dynamic>? echoTrackToStored(EchoTrack track) {
  final trackJson = sanitizeEchoTrackJson(track.trackJson);
  if (trackJson == null) return null;
  if (track.extensionKey.isEmpty ||
      track.extensionKey.length > 512 ||
      track.id.isEmpty ||
      track.id.length > 512 ||
      track.title.trim().isEmpty) {
    return null;
  }
  final coverUrl = track.coverUrl;
  return {
    'extensionKey': track.extensionKey,
    'id': track.id,
    'title': _cap(track.title, 300),
    'artists': [
      for (final artist in track.artists.take(8))
        if (_cap(artist, 200).isNotEmpty) _cap(artist, 200),
    ],
    if (track.album != null && _cap(track.album, 300).isNotEmpty)
      'album': _cap(track.album, 300),
    if (track.durationMs != null &&
        track.durationMs! > 0 &&
        track.durationMs! <= 7 * 24 * 60 * 60 * 1000)
      'durationMs': track.durationMs,
    if (coverUrl != null && _isSafeCoverUrl(coverUrl))
      'coverUrl': coverUrl,
    'isExplicit': track.isExplicit,
    if (echoSanitizeReplayGainDb(track.replayGainDb) != null)
      'replayGainDb': echoSanitizeReplayGainDb(track.replayGainDb),
    if (echoSanitizeIntegratedLufs(track.integratedLufs) != null)
      'integratedLufs': echoSanitizeIntegratedLufs(track.integratedLufs),
    if (echoSanitizeTruePeakDbtp(track.truePeakDbtp) != null)
      'truePeakDbtp': echoSanitizeTruePeakDbtp(track.truePeakDbtp),
    if (echoSanitizeLoudnessRangeLu(track.loudnessRangeLu) != null)
      'loudnessRangeLu':
          echoSanitizeLoudnessRangeLu(track.loudnessRangeLu),
    'trackJson': trackJson,
  };
}

/// Reads one persisted track back, validating every field the
/// same way a fresh search result is validated. A corrupt or
/// foreign entry reads as null and is skipped by callers,
/// never crashing the library.
EchoTrack? echoTrackFromStored(Object? raw) {
  if (raw is! Map) return null;
  final extensionKey = _cap(raw['extensionKey'], 512);
  final id = _cap(raw['id'], 512);
  final title = _cap(raw['title'], 300);
  if (extensionKey.isEmpty || id.isEmpty || title.isEmpty) return null;
  final rawTrackJson = raw['trackJson'];
  if (rawTrackJson is! Map) return null;
  final trackJson = sanitizeEchoTrackJson({
    for (final entry in rawTrackJson.entries)
      if (entry.key is String) entry.key as String: entry.value,
  });
  if (trackJson == null) return null;
  final rawArtists = raw['artists'];
  final duration = raw['durationMs'];
  final coverRaw = _cap(raw['coverUrl'], 2048);
  return EchoTrack(
    extensionKey: extensionKey,
    id: id,
    title: title,
    artists: <String>[
      if (rawArtists is List)
        for (final artist in rawArtists)
          if (_cap(artist, 200).isNotEmpty) _cap(artist, 200),
    ].take(8).toList(),
    album: _cap(raw['album'], 300).isEmpty ? null : _cap(raw['album'], 300),
    durationMs:
        duration is num &&
            duration > 0 &&
            duration.isFinite &&
            duration <= 7 * 24 * 60 * 60 * 1000
        ? duration.toInt()
        : null,
    coverUrl: _isSafeCoverUrl(coverRaw) ? coverRaw : null,
    // Fail closed: anything but an explicit false keeps the
    // adult gate on a restored track.
    isExplicit: raw['isExplicit'] != false,
    replayGainDb: echoSanitizeReplayGainDb(raw['replayGainDb']),
    integratedLufs: echoSanitizeIntegratedLufs(raw['integratedLufs']),
    truePeakDbtp: echoSanitizeTruePeakDbtp(raw['truePeakDbtp']),
    loudnessRangeLu: echoSanitizeLoudnessRangeLu(raw['loudnessRangeLu']),
    trackJson: trackJson,
  );
}

/// Parses a stored track list. Favorites/playlists/history
/// dedupe by identity; the queue must not (the same track can
/// be queued twice, and collapsing it corrupts the saved
/// index). Scanning is bounded even for a corrupt flood list.
List<EchoTrack> _tracksFromStored(
  Object? raw,
  int cap, {
  bool dedupe = true,
}) {
  if (raw is! List) return const [];
  final out = <EchoTrack>[];
  final seen = <String>{};
  var scanned = 0;
  for (final entry in raw) {
    if (out.length >= cap || ++scanned > cap * 8 + 64) break;
    final track = echoTrackFromStored(entry);
    if (track == null) continue;
    if (dedupe && !seen.add(echoTrackIdentity(track))) continue;
    out.add(track);
  }
  return List.unmodifiable(out);
}

List<Map<String, dynamic>>? _tracksToStored(List<EchoTrack> tracks) {
  final out = <Map<String, dynamic>>[];
  for (final track in tracks) {
    final stored = echoTrackToStored(track);
    if (stored == null) return null;
    out.add(stored);
  }
  return out;
}

/// The context a mutation was enqueued under (R76 review
/// HIGH-1). Mutations run on a serial queue, so the profile,
/// incognito switch or adult gate can all change between the
/// tap and the write; capturing them at enqueue and refusing
/// when they no longer match means a queued write can never
/// land under a different profile, slip past incognito that
/// was on at tap time, or save an explicit track whose gate
/// has since closed (or was closed at tap time).
class _LibraryContext {
  const _LibraryContext({
    required this.profileId,
    required this.incognito,
    required this.explicitAllowed,
  });

  final ProfileId profileId;
  final bool incognito;
  final bool explicitAllowed;
}

/// Local music library (ronde 76): favorites, playlists,
/// listening history and the persisted queue, per profile.
///
/// Local only and never backed up: [EchoTrack.trackJson] is
/// extension-opaque, so restoring it onto another device or
/// profile would hand a foreign payload to an extension that
/// never issued it there. The box is classified as excluded
/// in the settings-backup guard test for the same reason.
///
/// Gates, fail-closed:
///  * explicit tracks are hidden (not deleted) while the 18+
///    toggle is off or the active profile is Kids, and cannot
///    be newly saved then either;
///  * incognito refuses every content write here — history is
///    never recorded and explicit saves are discarded,
///    matching the saved-links/share-inbox rule. Deletion-only
///    actions (clear history, delete/remove, un-favorite,
///    clear the saved queue) still work under incognito: an
///    explicit delete is the privacy-preserving action;
///  * every read/write is scoped to the active profile's key,
///    a mutation captures its context at enqueue (see
///    [_LibraryContext]), and a deleted profile's bucket is
///    purged by [forgetProfile].
class EchoLibraryStore extends ChangeNotifier {
  EchoLibraryStore({
    ProfileId Function()? currentProfileId,
    bool Function()? nsfwAllowed,
    bool Function()? isKids,
    bool Function()? incognito,
    int Function()? nowMs,
    String Function()? newId,
  }) : _currentProfileId = currentProfileId,
       _nsfwAllowed = nsfwAllowed,
       _isKids = isKids,
       _incognito = incognito,
       _nowMs = nowMs,
       _newId = newId;

  static const String boxName = 'echo_library';
  static const String payloadKey = '__echo_library__';
  static const int payloadVersion = 1;

  final ProfileId Function()? _currentProfileId;
  final bool Function()? _nsfwAllowed;
  final bool Function()? _isKids;
  final bool Function()? _incognito;
  final int Function()? _nowMs;
  final String Function()? _newId;

  /// Every mutation is a read-modify-write of one payload;
  /// serializing them keeps rapid track changes (history +
  /// queue persistence firing together) from overwriting
  /// each other's updates.
  final SerialQueue _serial = SerialQueue();

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;
  int get _now => _nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;
  bool get incognitoOn => _incognito?.call() ?? false;

  /// Whether an explicit track may be shown/saved right now.
  bool get explicitAllowed =>
      (_nsfwAllowed?.call() ?? false) && !(_isKids?.call() ?? false);

  bool isVisible(EchoTrack track) =>
      (!(track.isExplicit || track.hasAdultSignal) || explicitAllowed) &&
      !(track.explicitUnknown && (_isKids?.call() ?? false));

  bool _visibleUnder(EchoTrack track, bool allowed) =>
      !track.isExplicit || allowed;

  _LibraryContext _capture() => _LibraryContext(
    profileId: _profileId,
    incognito: incognitoOn,
    explicitAllowed: explicitAllowed,
  );

  bool _stillCurrent(_LibraryContext ctx) =>
      ctx.profileId == _profileId &&
      ctx.incognito == incognitoOn &&
      ctx.explicitAllowed == explicitAllowed;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box<dynamic> get _box => Hive.box<dynamic>(boxName);

  String _scopedKey([ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, payloadKey);

  Map<String, dynamic> _read([ProfileId? profileId]) {
    final raw = _box.get(_scopedKey(profileId));
    if (raw is! Map || raw['v'] != payloadVersion) return const {};
    return {for (final e in raw.entries) if (e.key is String) e.key as String: e.value};
  }

  int? _payloadBytes(Object? payload) {
    try {
      return utf8.encode(jsonEncode(payload)).length;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _write(
    Map<String, dynamic> payload,
    _LibraryContext ctx, {
    bool allowIncognito = false,
  }) async {
    // A profile switch, incognito flip or gate change since
    // enqueue must not land this payload under the new context.
    if (!_stillCurrent(ctx)) return false;
    if (ctx.incognito && !allowIncognito) return false;
    final stored = {'v': payloadVersion, ...payload};
    final bytes = _payloadBytes(stored);
    if (bytes == null) return false;
    if (bytes > echoMaxLibraryPayloadBytes) {
      // Refuse growth past the aggregate cap, but always allow
      // a shrinking write so deletions can recover a bucket
      // that is already oversized.
      final existing = _payloadBytes(_box.get(_scopedKey(ctx.profileId)));
      if (existing == null || bytes >= existing) return false;
    }
    await _box.put(_scopedKey(ctx.profileId), stored);
    _invalidateCaches();
    notifyListeners();
    return true;
  }

  Map<String, dynamic> _payloadWith(
    Map<String, dynamic> current, {
    List<Map<String, dynamic>>? favorites,
    List<Map<String, dynamic>>? playlists,
    List<Map<String, dynamic>>? history,
    Map<String, dynamic>? queue,
    bool clearQueue = false,
  }) => {
    'favorites': favorites ?? current['favorites'] ?? const [],
    'playlists': playlists ?? current['playlists'] ?? const [],
    'history': history ?? current['history'] ?? const [],
    if (!clearQueue && (queue ?? current['queue']) != null)
      'queue': queue ?? current['queue'],
  };

  // ---- favorites ----

  // Parsed-library memos (R76 review MEDIUM-7, completed in
  // fix2): the screen rebuilds on every player position
  // tick, so favorites, playlists (100 x 500 tracks) and
  // history must parse once per stored payload, not once
  // per rebuild. Each memo is keyed on the stored list
  // object itself — Hive replaces it wholesale on every
  // put — plus the profile, and the visible views also on
  // the gate, so a tick rebuild reuses the identical list
  // instance and a write/gate/profile change re-parses or
  // re-filters exactly once. Returned lists are
  // unmodifiable so a caller cannot corrupt a memo.
  Object? _favoritesCacheRaw;
  ProfileId? _favoritesCacheProfile;
  List<EchoTrack>? _favoritesCache;
  List<EchoTrack>? _favoritesVisibleCache;
  bool? _favoritesVisibleAllowed;
  Set<String>? _favoriteIdentitiesCache;

  Object? _playlistsCacheRaw;
  ProfileId? _playlistsCacheProfile;
  List<EchoPlaylist>? _playlistsCache;
  List<EchoPlaylist>? _playlistsVisibleCache;
  bool? _playlistsVisibleAllowed;

  Object? _historyCacheRaw;
  ProfileId? _historyCacheProfile;
  List<EchoHistoryEntry>? _historyCache;
  List<EchoHistoryEntry>? _historyVisibleCache;
  bool? _historyVisibleAllowed;

  void _invalidateCaches() {
    _favoritesCacheRaw = null;
    _favoritesCacheProfile = null;
    _favoritesCache = null;
    _favoritesVisibleCache = null;
    _favoritesVisibleAllowed = null;
    _favoriteIdentitiesCache = null;
    _playlistsCacheRaw = null;
    _playlistsCacheProfile = null;
    _playlistsCache = null;
    _playlistsVisibleCache = null;
    _playlistsVisibleAllowed = null;
    _historyCacheRaw = null;
    _historyCacheProfile = null;
    _historyCache = null;
    _historyVisibleCache = null;
    _historyVisibleAllowed = null;
  }

  List<EchoTrack> _storedFavorites(
    ProfileId profileId,
    Map<String, dynamic> current,
  ) {
    final raw = current['favorites'];
    final cached = _favoritesCache;
    if (cached != null &&
        _favoritesCacheProfile == profileId &&
        identical(_favoritesCacheRaw, raw)) {
      return cached;
    }
    final parsed = _tracksFromStored(raw, echoMaxFavorites);
    _favoritesCacheRaw = raw;
    _favoritesCacheProfile = profileId;
    _favoritesCache = parsed;
    _favoritesVisibleCache = null;
    _favoriteIdentitiesCache = null;
    return parsed;
  }

  List<EchoTrack> get favorites {
    final stored = _storedFavorites(_profileId, _read());
    final allowed = explicitAllowed;
    final cached = _favoritesVisibleCache;
    if (cached != null && _favoritesVisibleAllowed == allowed) {
      return cached;
    }
    final visible = List<EchoTrack>.unmodifiable([
      for (final track in stored)
        if (_visibleUnder(track, allowed)) track,
    ]);
    _favoritesVisibleCache = visible;
    _favoritesVisibleAllowed = allowed;
    return visible;
  }

  /// Identities of every stored favorite, computed once so a
  /// screen rendering many rows does one parse, not one per
  /// row (R76 review MEDIUM-7).
  Set<String> get favoriteIdentities {
    final stored = _storedFavorites(_profileId, _read());
    // Unmodifiable (fix3 MEDIUM-7): the memo is shared by
    // every reader, so a caller mutating it would corrupt
    // isFavorite for the whole screen.
    return _favoriteIdentitiesCache ??= Set.unmodifiable({
      for (final track in stored) echoTrackIdentity(track),
    });
  }

  bool isFavorite(EchoTrack track) =>
      favoriteIdentities.contains(echoTrackIdentity(track));

  /// Toggles [track] in favorites. Returns the new state, or
  /// null when the write was refused (incognito add, explicit
  /// while gated, unpersistable payload, cap reached, context
  /// changed since enqueue). Removing an existing favorite is
  /// a deletion and works under incognito.
  Future<bool?> toggleFavorite(EchoTrack track) {
    final ctx = _capture();
    return _serial.run(() => _toggleFavorite(track, ctx));
  }

  Future<bool?> _toggleFavorite(EchoTrack track, _LibraryContext ctx) async {
    if (!_stillCurrent(ctx)) return null;
    final current = _read(ctx.profileId);
    final stored = _storedFavorites(ctx.profileId, current);
    final identity = echoTrackIdentity(track);
    final exists = stored.any((t) => echoTrackIdentity(t) == identity);
    final List<EchoTrack> next;
    if (exists) {
      next = [for (final t in stored) if (echoTrackIdentity(t) != identity) t];
    } else {
      if (ctx.incognito ||
          !_visibleUnder(track, ctx.explicitAllowed) ||
          stored.length >= echoMaxFavorites) {
        return null;
      }
      next = [track, ...stored];
    }
    final encoded = _tracksToStored(next);
    if (encoded == null) return null;
    final ok = await _write(
      _payloadWith(current, favorites: encoded),
      ctx,
      allowIncognito: exists,
    );
    return ok ? !exists : null;
  }

  // ---- playlists ----

  /// Playlists with every stored track, gated or not, in
  /// stored order. Mutations operate on this raw view so a
  /// hidden explicit track keeps its exact position, counts
  /// toward the cap, and can still be removed while gated
  /// (R76 review LOW: hidden remove/cap/order).
  List<EchoPlaylist> _playlistsRaw(
    ProfileId profileId,
    Map<String, dynamic> current,
  ) {
    final raw = current['playlists'];
    final cached = _playlistsCache;
    if (cached != null &&
        _playlistsCacheProfile == profileId &&
        identical(_playlistsCacheRaw, raw)) {
      return cached;
    }
    final parsed = _parsePlaylistsRaw(raw);
    _playlistsCacheRaw = raw;
    _playlistsCacheProfile = profileId;
    _playlistsCache = parsed;
    _playlistsVisibleCache = null;
    return parsed;
  }

  List<EchoPlaylist> _parsePlaylistsRaw(Object? raw) {
    if (raw is! List) return const [];
    final out = <EchoPlaylist>[];
    final seen = <String>{};
    var scanned = 0;
    for (final entry in raw) {
      if (out.length >= echoMaxPlaylists ||
          ++scanned > echoMaxPlaylists * 8 + 64) {
        break;
      }
      if (entry is! Map) continue;
      final id = _cap(entry['id'], 128);
      final name = _cap(entry['name'], echoMaxPlaylistName);
      if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
      out.add(
        EchoPlaylist(
          id: id,
          name: name,
          tracks: _tracksFromStored(entry['tracks'], echoMaxPlaylistTracks),
          createdAtMs: entry['createdAtMs'] is num
              ? (entry['createdAtMs'] as num).toInt()
              : 0,
          updatedAtMs: entry['updatedAtMs'] is num
              ? (entry['updatedAtMs'] as num).toInt()
              : 0,
        ),
      );
    }
    out.sort((a, b) {
      final byUpdated = b.updatedAtMs.compareTo(a.updatedAtMs);
      return byUpdated != 0 ? byUpdated : a.name.compareTo(b.name);
    });
    return List.unmodifiable(out);
  }

  List<EchoPlaylist> get playlists {
    final raw = _playlistsRaw(_profileId, _read());
    final allowed = explicitAllowed;
    final cached = _playlistsVisibleCache;
    if (cached != null && _playlistsVisibleAllowed == allowed) {
      return cached;
    }
    final visible = List<EchoPlaylist>.unmodifiable([
      for (final playlist in raw)
        playlist.copyWith(
          tracks: List<EchoTrack>.unmodifiable([
            for (final track in playlist.tracks)
              if (_visibleUnder(track, allowed)) track,
          ]),
        ),
    ]);
    _playlistsVisibleCache = visible;
    _playlistsVisibleAllowed = allowed;
    return visible;
  }

  /// Encodes raw playlists, or null when any track cannot be
  /// persisted — a mutation must refuse rather than silently
  /// dropping a playlist's tracks.
  List<Map<String, dynamic>>? _playlistsToStored(
    List<EchoPlaylist> playlists,
  ) {
    final out = <Map<String, dynamic>>[];
    for (final playlist in playlists) {
      final tracks = _tracksToStored(playlist.tracks);
      if (tracks == null) return null;
      out.add({
        'id': playlist.id,
        'name': playlist.name,
        'createdAtMs': playlist.createdAtMs,
        'updatedAtMs': playlist.updatedAtMs,
        'tracks': tracks,
      });
    }
    return out;
  }

  String _generateId() {
    final custom = _newId?.call();
    if (custom != null && custom.isNotEmpty) return custom;
    final random = Random.secure();
    return 'pl-${_now.toRadixString(36)}-'
        '${random.nextInt(1 << 32).toRadixString(36)}';
  }

  /// Creates a playlist, optionally seeded with [tracks].
  /// Null when refused (incognito, blank/duplicate name, cap,
  /// unpersistable or gated seed track, context changed).
  Future<EchoPlaylist?> createPlaylist(
    String name, {
    List<EchoTrack> tracks = const [],
  }) {
    final ctx = _capture();
    final seedCopy = List<EchoTrack>.of(tracks);
    return _serial.run(() => _createPlaylist(name, seedCopy, ctx));
  }

  Future<EchoPlaylist?> _createPlaylist(
    String name,
    List<EchoTrack> tracks,
    _LibraryContext ctx,
  ) async {
    if (ctx.incognito || !_stillCurrent(ctx)) return null;
    final trimmed = _cap(name, echoMaxPlaylistName);
    if (trimmed.isEmpty) return null;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.length >= echoMaxPlaylists) return null;
    if (existing.any((p) => p.name.toLowerCase() == trimmed.toLowerCase())) {
      return null;
    }
    final seed = <EchoTrack>[];
    final seen = <String>{};
    for (final track in tracks) {
      if (!_visibleUnder(track, ctx.explicitAllowed)) return null;
      if (seen.add(echoTrackIdentity(track))) seed.add(track);
    }
    if (seed.length > echoMaxPlaylistTracks ||
        _tracksToStored(seed) == null) {
      return null;
    }
    final now = _now;
    final playlist = EchoPlaylist(
      id: _generateId(),
      name: trimmed,
      tracks: seed,
      createdAtMs: now,
      updatedAtMs: now,
    );
    final encoded = _playlistsToStored([playlist, ...existing]);
    if (encoded == null) return null;
    final ok = await _write(
      _payloadWith(current, playlists: encoded),
      ctx,
    );
    return ok ? playlist : null;
  }

  Future<bool> renamePlaylist(String id, String name) {
    final ctx = _capture();
    return _serial.run(() => _renamePlaylist(id, name, ctx));
  }

  Future<bool> _renamePlaylist(
    String id,
    String name,
    _LibraryContext ctx,
  ) async {
    if (ctx.incognito || !_stillCurrent(ctx)) return false;
    final trimmed = _cap(name, echoMaxPlaylistName);
    if (trimmed.isEmpty) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.every((p) => p.id != id)) return false;
    if (existing.any(
      (p) => p.id != id && p.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      return false;
    }
    final encoded = _playlistsToStored([
      for (final p in existing)
        p.id == id ? p.copyWith(name: trimmed, updatedAtMs: _now) : p,
    ]);
    if (encoded == null) return false;
    return _write(_payloadWith(current, playlists: encoded), ctx);
  }

  /// Deleting a playlist is a deletion-only action and works
  /// under incognito.
  Future<bool> deletePlaylist(String id) {
    final ctx = _capture();
    return _serial.run(() => _deletePlaylist(id, ctx));
  }

  Future<bool> _deletePlaylist(String id, _LibraryContext ctx) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.every((p) => p.id != id)) return false;
    final encoded = _playlistsToStored([
      for (final p in existing)
        if (p.id != id) p,
    ]);
    if (encoded == null) return false;
    return _write(
      _payloadWith(current, playlists: encoded),
      ctx,
      allowIncognito: true,
    );
  }

  /// Adds [track] to a playlist (appended; a duplicate —
  /// including a currently hidden gated one — is a no-op
  /// success). The cap counts hidden tracks too. False when
  /// refused.
  Future<bool> addToPlaylist(String playlistId, EchoTrack track) {
    final ctx = _capture();
    return _serial.run(() => _addToPlaylist(playlistId, track, ctx));
  }

  Future<bool> _addToPlaylist(
    String playlistId,
    EchoTrack track,
    _LibraryContext ctx,
  ) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    final target = existing.where((p) => p.id == playlistId).firstOrNull;
    if (target == null) return false;
    // Already there (visible or hidden gated): a no-op
    // success that writes nothing, so gate/incognito do not
    // turn it into a spurious failure.
    if (target.tracks.any(
      (t) => echoTrackIdentity(t) == echoTrackIdentity(track),
    )) {
      return true;
    }
    if (ctx.incognito || !_visibleUnder(track, ctx.explicitAllowed)) {
      return false;
    }
    if (echoTrackToStored(track) == null) return false;
    if (target.tracks.length >= echoMaxPlaylistTracks) return false;
    final encoded = _playlistsToStored([
      for (final p in existing)
        p.id == playlistId
            ? p.copyWith(tracks: [...p.tracks, track], updatedAtMs: _now)
            : p,
    ]);
    if (encoded == null) return false;
    return _write(_payloadWith(current, playlists: encoded), ctx);
  }

  /// Removing a track — including a hidden gated one — is a
  /// deletion-only action and works under incognito.
  Future<bool> removeFromPlaylist(String playlistId, EchoTrack track) {
    final ctx = _capture();
    return _serial.run(() => _removeFromPlaylist(playlistId, track, ctx));
  }

  Future<bool> _removeFromPlaylist(
    String playlistId,
    EchoTrack track,
    _LibraryContext ctx,
  ) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    final existing = _playlistsRaw(ctx.profileId, current);
    if (existing.every((p) => p.id != playlistId)) return false;
    final encoded = _playlistsToStored([
      for (final p in existing)
        p.id == playlistId
            ? p.copyWith(
                tracks: [
                  for (final t in p.tracks)
                    if (echoTrackIdentity(t) != echoTrackIdentity(track)) t,
                ],
                updatedAtMs: _now,
              )
            : p,
    ]);
    if (encoded == null) return false;
    return _write(
      _payloadWith(current, playlists: encoded),
      ctx,
      allowIncognito: true,
    );
  }

  // ---- history ----

  List<EchoHistoryEntry> _historyRaw(
    ProfileId profileId,
    Map<String, dynamic> current,
  ) {
    final raw = current['history'];
    final cached = _historyCache;
    if (cached != null &&
        _historyCacheProfile == profileId &&
        identical(_historyCacheRaw, raw)) {
      return cached;
    }
    final parsed = _parseHistoryRaw(raw);
    _historyCacheRaw = raw;
    _historyCacheProfile = profileId;
    _historyCache = parsed;
    _historyVisibleCache = null;
    return parsed;
  }

  List<EchoHistoryEntry> _parseHistoryRaw(Object? raw) {
    if (raw is! List) return const [];
    final out = <EchoHistoryEntry>[];
    final seen = <String>{};
    var scanned = 0;
    for (final entry in raw) {
      if (out.length >= echoMaxHistory ||
          ++scanned > echoMaxHistory * 8 + 64) {
        break;
      }
      if (entry is! Map) continue;
      final track = echoTrackFromStored(entry['track']);
      if (track == null || !seen.add(echoTrackIdentity(track))) continue;
      out.add(
        EchoHistoryEntry(
          track: track,
          playedAtMs: entry['playedAtMs'] is num
              ? (entry['playedAtMs'] as num).toInt()
              : 0,
          playCount: entry['playCount'] is num
              ? (entry['playCount'] as num).toInt().clamp(1, 1000000)
              : 1,
        ),
      );
    }
    out.sort((a, b) => b.playedAtMs.compareTo(a.playedAtMs));
    return List.unmodifiable(out);
  }

  List<EchoHistoryEntry> get history {
    final raw = _historyRaw(_profileId, _read());
    final allowed = explicitAllowed;
    final cached = _historyVisibleCache;
    if (cached != null && _historyVisibleAllowed == allowed) {
      return cached;
    }
    final visible = List<EchoHistoryEntry>.unmodifiable([
      for (final entry in raw)
        if (_visibleUnder(entry.track, allowed)) entry,
    ]);
    _historyVisibleCache = visible;
    _historyVisibleAllowed = allowed;
    return visible;
  }

  /// Records a track that actually started playing. Incognito
  /// records nothing; a gated explicit track records nothing.
  /// [expectedProfileId] is the profile playback started
  /// under: if it is no longer active at enqueue, the record
  /// is refused instead of landing in the new profile.
  Future<bool> recordHistory(
    EchoTrack track, {
    ProfileId? expectedProfileId,
  }) {
    final ctx = _capture();
    if (expectedProfileId != null && expectedProfileId != ctx.profileId) {
      return Future<bool>.value(false);
    }
    return _serial.run(() => _recordHistory(track, ctx));
  }

  Future<bool> _recordHistory(EchoTrack track, _LibraryContext ctx) async {
    if (ctx.incognito ||
        !_stillCurrent(ctx) ||
        !_visibleUnder(track, ctx.explicitAllowed)) {
      return false;
    }
    final storedTrack = echoTrackToStored(track);
    if (storedTrack == null) return false;
    final current = _read(ctx.profileId);
    final identity = echoTrackIdentity(track);
    var playCount = 1;
    final kept = <Map<String, dynamic>>[];
    final raw = current['history'];
    if (raw is List) {
      var scanned = 0;
      for (final entry in raw) {
        if (++scanned > echoMaxHistory * 8 + 64) break;
        if (entry is! Map) continue;
        final existing = echoTrackFromStored(entry['track']);
        if (existing == null) continue;
        if (echoTrackIdentity(existing) == identity) {
          playCount = min(
            (entry['playCount'] is num
                    ? (entry['playCount'] as num).toInt()
                    : 1) +
                1,
            1000000,
          );
          continue;
        }
        if (kept.length >= echoMaxHistory - 1) continue;
        // Preserve gated rows the visible read hides.
        final encoded = echoTrackToStored(existing);
        if (encoded == null) continue;
        kept.add({
          'track': encoded,
          'playedAtMs': entry['playedAtMs'] is num
              ? (entry['playedAtMs'] as num).toInt()
              : 0,
          'playCount': entry['playCount'] is num
              ? (entry['playCount'] as num).toInt().clamp(1, 1000000)
              : 1,
        });
      }
    }
    final next = [
      {'track': storedTrack, 'playedAtMs': _now, 'playCount': playCount},
      ...kept,
    ];
    return _write(_payloadWith(current, history: next), ctx);
  }

  /// Clearing history is a deletion-only action and works
  /// under incognito.
  Future<bool> clearHistory() {
    final ctx = _capture();
    return _serial.run(() => _clearHistory(ctx));
  }

  Future<bool> _clearHistory(_LibraryContext ctx) async {
    if (!_stillCurrent(ctx)) return false;
    return _write(
      _payloadWith(_read(ctx.profileId), history: const []),
      ctx,
      allowIncognito: true,
    );
  }

  // ---- persisted queue ----

  EchoQueueSnapshot? get savedQueue {
    final raw = _read()['queue'];
    if (raw is! Map) return null;
    final rawTracks = raw['tracks'];
    if (rawTracks is! List) return null;
    // Duplicates are legitimate in a queue: no dedupe, or the
    // saved index points at the wrong entry (MEDIUM-1). Each
    // surviving track keeps its original position, so a
    // corrupt entry before the saved index cannot shift the
    // landing track (fix2 LOW: corrupt index mapping) and
    // the stored source order maps through corrupt and
    // gated entries exactly.
    final stored = <({int at, EchoTrack track})>[];
    var scanned = 0;
    for (var i = 0; i < rawTracks.length; i++) {
      if (stored.length >= echoMaxQueueTracks ||
          ++scanned > echoMaxQueueTracks * 8 + 64) {
        break;
      }
      final track = echoTrackFromStored(rawTracks[i]);
      if (track != null) stored.add((at: i, track: track));
    }
    if (stored.isEmpty) return null;
    final rawIndex = raw['index'] is num
        ? (raw['index'] as num).toInt().clamp(0, rawTracks.length - 1)
        : 0;
    // Stored source order: original positions in handed-over
    // order. Anything but an exact permutation of the
    // surviving positions falls back to play order.
    final validAt = {for (final entry in stored) entry.at};
    var sourceAt = [for (final entry in stored) entry.at];
    final rawSource = raw['sourceOrder'];
    if (rawSource is List) {
      // Positions of corrupt entries are simply skipped;
      // every surviving position must appear exactly once.
      final candidate = <int>[];
      final seen = <int>{};
      var valid = true;
      for (final value in rawSource) {
        if (value is! num) {
          valid = false;
          break;
        }
        final at = value.toInt();
        if (!validAt.contains(at)) continue;
        if (!seen.add(at)) {
          valid = false;
          break;
        }
        candidate.add(at);
      }
      if (valid && candidate.length == stored.length) {
        sourceAt = candidate;
      }
    }
    final sourceRank = <int, int>{
      for (var i = 0; i < sourceAt.length; i++) sourceAt[i]: i,
    };
    final tracks = <EchoTrack>[];
    final visibleAt = <int>[];
    int? index;
    int? firstVisibleAfter;
    var lastVisibleBefore = 0;
    for (final entry in stored) {
      if (!isVisible(entry.track)) continue;
      if (entry.at < rawIndex) lastVisibleBefore = tracks.length;
      if (entry.at == rawIndex) index = tracks.length;
      if (entry.at > rawIndex) firstVisibleAfter ??= tracks.length;
      visibleAt.add(entry.at);
      tracks.add(entry.track);
    }
    final visiblePosition = <int, int>{
      for (var i = 0; i < visibleAt.length; i++) visibleAt[i]: i,
    };
    // Visible source order as indices into [tracks].
    final sourceOrder = <int>[
      for (final at in sourceAt)
        if (visiblePosition.containsKey(at)) visiblePosition[at]!,
    ];
    // Hidden explicit tracks keep their exact anchors so a
    // mutation while gated merges them back (MEDIUM-5) and
    // reopening the gate restores them in place.
    final hidden = <EchoQueueHiddenTrack>[];
    final hiddenAt = <int>[];
    for (final entry in stored) {
      if (isVisible(entry.track)) continue;
      var playAfter = -1;
      var sourceAfter = -1;
      for (var i = 0; i < visibleAt.length; i++) {
        if (visibleAt[i] < entry.at) playAfter = i;
        if ((sourceRank[visibleAt[i]] ?? 0) <
            (sourceRank[entry.at] ?? 0)) {
          sourceAfter = i;
        }
      }
      hiddenAt.add(entry.at);
      hidden.add(
        EchoQueueHiddenTrack(
          track: entry.track,
          playAfterVisible: playAfter,
          sourceAfterVisible: sourceAfter,
        ),
      );
    }
    final hiddenBySource = [...hiddenAt]
      ..sort(
        (a, b) => (sourceRank[a] ?? 0).compareTo(sourceRank[b] ?? 0),
      );
    return EchoQueueSnapshot(
      tracks: List.unmodifiable(tracks),
      // Land on the saved track; when the gate hides it (or
      // it was corrupt), the first visible one after it,
      // else the last before it.
      index: tracks.isEmpty
          ? 0
          : index ?? firstVisibleAfter ?? lastVisibleBefore,
      shuffle: raw['shuffle'] == true,
      repeat: switch (raw['repeat']) {
        'all' => EchoRepeatMode.all,
        'one' => EchoRepeatMode.one,
        _ => EchoRepeatMode.off,
      },
      sourceOrder: List.unmodifiable(sourceOrder),
      hiddenTracks: List.unmodifiable(hidden),
      hiddenSourceOrder: List.unmodifiable([
        for (final at in hiddenBySource) hiddenAt.indexOf(at),
      ]),
    );
  }

  /// Persists the live queue. An empty queue clears the
  /// snapshot (a deletion, allowed under incognito).
  /// [sourceOrder] is the handed-over order as indices into
  /// [tracks], persisted so a restored shuffled queue can
  /// still unshuffle (MEDIUM-3). While the gate is closed a
  /// queue may carry explicit tracks only when every one of
  /// them is already in the saved queue — that is the hidden
  /// snapshot merging back after a purge/filtered restore
  /// (fix2 MEDIUM-5), never a new explicit track being
  /// introduced into storage while gated. [expectedProfileId]
  /// is the profile the queue belongs to.
  Future<bool> saveQueue(
    List<EchoTrack> tracks,
    int index, {
    required bool shuffle,
    required EchoRepeatMode repeat,
    List<int> sourceOrder = const [],
    ProfileId? expectedProfileId,
  }) {
    final ctx = _capture();
    if (expectedProfileId != null && expectedProfileId != ctx.profileId) {
      return Future<bool>.value(false);
    }
    final copy = List<EchoTrack>.of(tracks);
    final sourceCopy = List<int>.of(sourceOrder);
    return _serial.run(
      () => _saveQueue(
        copy,
        index,
        shuffle: shuffle,
        repeat: repeat,
        sourceOrder: sourceCopy,
        ctx: ctx,
      ),
    );
  }

  Future<bool> _saveQueue(
    List<EchoTrack> tracks,
    int index, {
    required bool shuffle,
    required EchoRepeatMode repeat,
    required List<int> sourceOrder,
    required _LibraryContext ctx,
  }) async {
    if (!_stillCurrent(ctx)) return false;
    final current = _read(ctx.profileId);
    if (tracks.isEmpty) {
      return _write(
        _payloadWith(current, clearQueue: true),
        ctx,
        allowIncognito: true,
      );
    }
    if (ctx.incognito) return false;
    if (!ctx.explicitAllowed && tracks.any((t) => t.isExplicit)) {
      // Hidden-snapshot merge only: each explicit occurrence
      // must already be saved, counted with duplicates.
      final savedRaw = current['queue'];
      final savedTracks = savedRaw is Map
          ? _tracksFromStored(
              savedRaw['tracks'],
              echoMaxQueueTracks,
              dedupe: false,
            )
          : const <EchoTrack>[];
      final savedExplicit = <String, int>{};
      for (final track in savedTracks) {
        if (!track.isExplicit) continue;
        final identity = echoTrackIdentity(track);
        savedExplicit[identity] = (savedExplicit[identity] ?? 0) + 1;
      }
      for (final track in tracks) {
        if (!track.isExplicit) continue;
        final identity = echoTrackIdentity(track);
        final left = savedExplicit[identity] ?? 0;
        if (left <= 0) return false;
        savedExplicit[identity] = left - 1;
      }
    }
    // Cap by windowing around the current index, so the saved
    // index always points at the track that was current.
    final clampedIndex = index.clamp(0, tracks.length - 1);
    var start = 0;
    if (tracks.length > echoMaxQueueTracks) {
      start = (clampedIndex - echoMaxQueueTracks ~/ 2).clamp(
        0,
        tracks.length - echoMaxQueueTracks,
      );
    }
    final capped = tracks.sublist(
      start,
      min(tracks.length, start + echoMaxQueueTracks),
    );
    final encoded = _tracksToStored(capped);
    if (encoded == null) return false;
    // Source order, validated as a permutation and remapped
    // into the capped window; anything else is play order.
    var storedSource = [for (var i = 0; i < capped.length; i++) i];
    if (sourceOrder.length == tracks.length &&
        sourceOrder.toSet().length == tracks.length &&
        sourceOrder.every((at) => at >= 0 && at < tracks.length)) {
      storedSource = [
        for (final at in sourceOrder)
          if (at >= start && at < start + capped.length) at - start,
      ];
    }
    return _write(
      _payloadWith(
        current,
        queue: {
          'tracks': encoded,
          'index': clampedIndex - start,
          'shuffle': shuffle,
          'repeat': repeat.name,
          'sourceOrder': storedSource,
        },
      ),
      ctx,
    );
  }

  /// A deleted profile's library must not resurrect under a
  /// later profile reusing the id. The default bucket is the
  /// legacy home and is never purged here.
  Future<void> forgetProfile(ProfileId profileId) =>
      _serial.run(() => _forgetProfile(profileId));

  Future<void> _forgetProfile(ProfileId profileId) async {
    if (profileId == kDefaultProfileId) return;
    await _box.delete(_scopedKey(profileId));
    _invalidateCaches();
    notifyListeners();
  }
}
