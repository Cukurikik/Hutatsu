// EA4: LRCLIB automatic sync, manual offset, translation
// merge. All fixtures invented; fetcher is faked, no
// network, no real lyrics.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_lrclib.dart';
import 'package:hutatsu/core/echo/echo_lyrics.dart';
import 'package:hutatsu/core/echo/echo_lyrics_cache.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _track({
  String title = 'Fixture Song',
  List<String> artists = const ['Fixture Artist'],
  int? durationMs = 200000,
}) => EchoTrack(
  extensionKey: 'fixture',
  id: 't1',
  title: title,
  artists: artists,
  album: 'Fixture Album',
  durationMs: durationMs,
  isExplicit: false,
  explicitUnknown: false,
  trackJson: const {},
);

Map<String, dynamic> _candidate({
  String title = 'Fixture Song',
  String artist = 'Fixture Artist',
  num duration = 200,
  String? synced = '[00:05.00]first line\n[00:10.00]second line\n',
  String? plain = 'first line\nsecond line\n',
  bool instrumental = false,
}) => {
  'id': 1,
  'trackName': title,
  'artistName': artist,
  'albumName': 'Fixture Album',
  'duration': duration,
  'instrumental': instrumental,
  'plainLyrics': plain,
  'syncedLyrics': synced,
};

void main() {
  group('fetch gate', () {
    test('incognito or closed display gate never fetches', () {
      expect(
        echoLyricsFetchAllowed(incognito: true, displayAllowed: true),
        isFalse,
      );
      expect(
        echoLyricsFetchAllowed(incognito: false, displayAllowed: false),
        isFalse,
      );
      expect(
        echoLyricsFetchAllowed(incognito: false, displayAllowed: true),
        isTrue,
      );
    });
  });

  group('candidate validation', () {
    test('synced preferred, plain fallback, never invented stamps', () {
      final synced = parseEchoLrclibCandidate(
        _candidate(),
        trackTitle: 'Fixture Song',
        trackArtist: 'Fixture Artist',
        trackDurationSec: 200,
      )!;
      expect(synced.isSynced, isTrue);
      expect(synced.lines.first.start, const Duration(seconds: 5));

      final plain = parseEchoLrclibCandidate(
        _candidate(synced: null),
        trackTitle: 'Fixture Song',
        trackArtist: 'Fixture Artist',
        trackDurationSec: 200,
      )!;
      expect(plain.isSynced, isFalse);
      expect(plain.lines.first.start, isNull);
    });

    test('duration mismatch over 2s is a different recording', () {
      expect(
        parseEchoLrclibCandidate(
          _candidate(duration: 210),
          trackTitle: 'Fixture Song',
        trackArtist: 'Fixture Artist',
          trackDurationSec: 200,
        ),
        isNull,
      );
      expect(
        parseEchoLrclibCandidate(
          _candidate(duration: 202),
          trackTitle: 'Fixture Song',
        trackArtist: 'Fixture Artist',
          trackDurationSec: 200,
        ),
        isNotNull,
      );
    });

    test('artist mismatch rejected even when title matches', () {
      expect(
        parseEchoLrclibCandidate(
          _candidate(artist: 'Someone Else'),
          trackTitle: 'Fixture Song',
        trackArtist: 'Fixture Artist',
          trackDurationSec: 200,
        ),
        isNull,
      );
      expect(echoLrclibArtistMatches('Fixture Artist', 'fixture artist'), isTrue);
      expect(
        echoLrclibArtistMatches('Fixture Artist', 'Fixture Artist feat. Guest'),
        isTrue,
      );
      expect(echoLrclibArtistMatches('Fixture Artist', ''), isFalse);
    });

    test('non-Latin artist names match, strangers still rejected', () {
      // Live 2026-12-21: LRCLIB search/get for a Japanese
      // artist returns synced lyrics, but the old [^a-z0-9]
      // normalisation erased the name to empty, so every
      // candidate was rejected and the sheet showed nothing.
      expect(echoLrclibArtistMatches('米津玄師', '米津玄師'), isTrue);
      expect(echoLrclibArtistMatches('宇多田ヒカル', '宇多田ヒカル'), isTrue);
      expect(echoLrclibArtistMatches('米津玄師', '宇多田ヒカル'), isFalse);
      expect(echoLrclibArtistMatches('아이유', '아이유'), isTrue);
      expect(echoLrclibArtistMatches('Земфира', 'земфира'), isTrue);
      expect(
        parseEchoLrclibCandidate(
          _candidate(artist: '米津玄師'),
          trackTitle: 'Fixture Song',
        trackArtist: '米津玄師',
          trackDurationSec: 200,
        ),
        isNotNull,
      );
      expect(
        parseEchoLrclibCandidate(
          _candidate(artist: '宇多田ヒカル'),
          trackTitle: 'Fixture Song',
        trackArtist: '米津玄師',
          trackDurationSec: 200,
        ),
        isNull,
      );
    });

    test('ASCII metadata matches accented LRCLIB artist', () {
      // Live 2026-12-21: search/get with the ASCII spelling
      // returns the accented artist WITH synced lyrics
      // (Halo/Beyonce -> Beyoncé, Hyperballad/Bjork -> Björk,
      // Ace of Spades/Motorhead -> Motörhead), but é/ö stayed
      // distinct from e/o in the comparison, containment
      // failed, and every candidate was rejected.
      expect(echoLrclibArtistMatches('Beyonce', 'Beyoncé'), isTrue);
      expect(echoLrclibArtistMatches('Beyoncé', 'Beyonce'), isTrue);
      expect(echoLrclibArtistMatches('Bjork', 'Björk'), isTrue);
      expect(echoLrclibArtistMatches('Motorhead', 'Motörhead'), isTrue);
      expect(echoLrclibArtistMatches('Sigur Ros', 'Sigur Rós'), isTrue);
      expect(echoLrclibArtistMatches('Cafe Tacvba', 'Café Tacvba'), isTrue);
      // Decomposed (NFD) metadata vs precomposed candidate.
      expect(echoLrclibArtistMatches('Beyonce\u0301', 'Beyoncé'), isTrue);
      // Folding must not merge different artists.
      expect(echoLrclibArtistMatches('Beyonce', 'Björk'), isFalse);
      expect(echoLrclibArtistMatches('Motorhead', 'Motörheadache'),
          isTrue); // containment rule, unchanged
      expect(
        parseEchoLrclibCandidate(
          _candidate(artist: 'Beyoncé'),
          trackTitle: 'Fixture Song',
        trackArtist: 'Beyonce',
          trackDurationSec: 200,
        ),
        isNotNull,
      );
      expect(
        parseEchoLrclibCandidate(
          _candidate(artist: 'Björk'),
          trackTitle: 'Fixture Song',
        trackArtist: 'Beyonce',
          trackDurationSec: 200,
        ),
        isNull,
      );
    });

    test('no artist and no candidate duration: rejected', () {
      final candidate = _candidate()..remove('duration');
      expect(
        parseEchoLrclibCandidate(
          candidate,
          trackTitle: 'Fixture Song',
        trackArtist: null,
          trackDurationSec: 200,
        ),
        isNull,
      );
      expect(echoLrclibArtistMatches('A', 'ABBA'), isFalse);
      expect(echoLrclibArtistMatches('A', 'a'), isTrue);
    });

    test('title mismatch rejected, remaster variants accepted', () {
      // Live 2026-12-21: artist-less search track_name=Stay
      // returns 'Stay Stay Stay' (205 s, synced) first and
      // track_name=Halo returns 'halo-halo' (254 s, synced);
      // duration alone handed over another song's lyrics.
      expect(echoLrclibTitleMatches('Stay', 'Stay Stay Stay'), isFalse);
      expect(echoLrclibTitleMatches('Halo', 'halo-halo'), isFalse);
      expect(echoLrclibTitleMatches('Halo', 'Halo'), isTrue);
      expect(
        echoLrclibTitleMatches(
          'Bohemian Rhapsody (Remastered 2011)',
          'Bohemian Rhapsody - Remastered 2011',
        ),
        isTrue,
      );
      expect(echoLrclibTitleMatches('Hello', 'Hello [Hello, 2015]'), isTrue);
      expect(
        echoLrclibTitleMatches('Love Me Do', 'Love Me Do-(1962-Love Me Do)'),
        isTrue,
      );
      expect(echoLrclibTitleMatches('Halo', 'Beyoncé - Halo'), isTrue);
      expect(echoLrclibTitleMatches('', 'Halo'), isFalse);
      // Generic descriptor segments are shared by different
      // songs and must not make titles match on their own.
      expect(
        echoLrclibTitleMatches('Stay - Live', 'Other Song - Live'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches(
          'Stay - Remastered 2011',
          'Other - Remastered 2011',
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Stay - Live at Wembley', 'Other - Live at Wembley'),
        isFalse,
      );
      expect(echoLrclibTitleMatches('Stay - Live', 'Stay'), isTrue);
      expect(echoLrclibTitleMatches('Live Forever', 'Live Forever'), isTrue);
      expect(echoLrclibTitleMatches('Live', 'Live'), isTrue);
      expect(echoLrclibTitleMatches('Live', 'Stay - Live'), isFalse);
      expect(echoLrclibTitleMatches('Acoustic', 'Acoustic - Live'), isTrue);
      // Version/remixer/part suffixes describe the recording,
      // not the song: they must not be the shared core across
      // different songs (review silang 31 probe), while the
      // same song in either spelling still matches - LRCLIB
      // stores `Love Story (Taylor's Version)` bracketed
      // (live-verified 2026-12-21), metadata uses ` - `.
      expect(
        echoLrclibTitleMatches(
          "Love Story - Taylor's Version",
          "You Belong With Me - Taylor's Version",
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches(
          "Love Story - Taylor's Version",
          "Love Story (Taylor's Version)",
        ),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches("Love Story - Taylor's Version", 'Love Story'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Part 2', 'Beta - Part 2'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Part 2', 'Alpha - Part 3'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha (Part 2)', 'Alpha (Part 3)'),
        isFalse,
      );
      expect(echoLrclibTitleMatches('Alpha - Part 2', 'Alpha'), isTrue);
      expect(
        echoLrclibTitleMatches(
          'Lean On - DJ Snake Remix',
          'Other Song - DJ Snake Remix',
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Lean On - DJ Snake Remix', 'Lean On'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches(
          'Shallow - From The Movie',
          'Other - From The Movie',
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Shallow - From The Movie', 'Shallow'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Creep - Unplugged', 'Other - Unplugged'),
        isFalse,
      );
      expect(echoLrclibTitleMatches('Creep - Unplugged', 'Creep'), isTrue);
      expect(
        echoLrclibTitleMatches('Song A - Re-recorded', 'Song B - Re-recorded'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Song A - Nightcore', 'Song B - Nightcore'),
        isFalse,
      );
      // Review silang 32 probe: descriptor suffixes without a
      // strong marker were still a shared core across songs.
      for (final suffix in [
        'Vol. 2',
        'Episode 2',
        'Disc 2',
        'Act 2',
        'DJ Snake Edit',
        'Kygo Mix',
        'Club Mix',
        'Piano Tribute',
        'From The Vault',
        'feat. Budi',
        'Rework',
        'Bootleg',
      ]) {
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Beta - $suffix'),
          isFalse,
          reason: suffix,
        );
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Alpha'),
          isTrue,
          reason: suffix,
        );
      }
      // Discriminator numbers differ = different recording,
      // including spelled-out part numbers; one-sided and
      // equal numbers keep matching.
      expect(
        echoLrclibTitleMatches('Alpha - Vol. 2', 'Alpha - Vol. 3'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Episode 2', 'Alpha - Episode 3'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Disc 1', 'Alpha - Disc 2'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Act 1', 'Alpha - Act 2'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Part Two', 'Alpha - Part Three'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Part Two', 'Alpha - Part 2'),
        isTrue,
      );
      expect(echoLrclibTitleMatches('Alpha - Vol. 2', 'Alpha'), isTrue);
      // Review silang 33 probe: upload/recording/form
      // descriptor suffixes were still a shared core
      // across different songs. LRCLIB spells them
      // bracketed and after ` - ` (live 2026-12-21:
      // `(8D Audio)`, `[Bass Boosted]`, `(Official
      // Audio)`, `(Alternate Take)`, `Wasteland -
      // Alternate Take`, `(Hidden Track)`, `(Spatial
      // Audio)`, `- Lyrics`); VIP/Freestyle/Cypher/
      // Skit/B-Side are also real whole titles and must
      // still match themselves.
      for (final suffix in [
        '8D Audio',
        'Bass Boosted',
        'Official Audio',
        'Visualizer',
        'Official Visualizer',
        'Lyrics',
        'Mashup',
        'VIP',
        'Dub',
        'Skit',
        'Freestyle',
        'Cypher',
        'Session',
        'Take 2',
        'Alternate Take',
        'B-Side',
        'Hidden Track',
        'Spatial Audio',
      ]) {
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Beta - $suffix'),
          isFalse,
          reason: suffix,
        );
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Alpha'),
          isTrue,
          reason: suffix,
        );
      }
      // Take numbers discriminate like part numbers:
      // different takes are different recordings, the
      // same take spelled out still matches, and a
      // one-sided take matches the plain title.
      expect(
        echoLrclibTitleMatches('Alpha - Take 1', 'Alpha - Take 2'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Take Two', 'Alpha - Take 2'),
        isTrue,
      );
      expect(echoLrclibTitleMatches('Alpha - Take 2', 'Alpha'), isTrue);
      expect(
        echoLrclibTitleMatches(
          'Wasteland - Alternate Take',
          'Wasteland (Alternate Take)',
        ),
        isTrue,
      );
      expect(echoLrclibTitleMatches('VIP', 'VIP'), isTrue);
      expect(echoLrclibTitleMatches('B-Side', 'B-Side'), isTrue);
      expect(echoLrclibTitleMatches('Freestyle', 'Alpha - Freestyle'),
          isFalse);
      // Audit siklus 34, same discriminator family.
      expect(
        echoLrclibTitleMatches('Alpha - A-Side', 'Alpha - B-Side'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Session 1', 'Alpha - Session 2'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Version 2', 'Alpha - Version 3'),
        isFalse,
      );
      // Review silang 34 probe: format/arrangement/anime
      // descriptor suffixes were still a shared core
      // across songs. LRCLIB spells them bracketed and
      // after ` - ` (live 2026-12-21: `(Music Video)`,
      // `(Orchestral)`, `(Outtake)`, `(Dolby Atmos)`,
      // `(Vinyl Rip)`, `- CD Rip`, `(AI Cover)`,
      // `- backing track`, `(Minus One)`, `- TV Size`,
      // `(Full Size)`); Outtake/Lossless/Full Size/
      // Opening/Ending are also real whole titles.
      for (final suffix in [
        'Music Video',
        'Orchestral',
        'Outtake',
        'Dolby Atmos',
        'Hi-Res',
        'Lossless',
        'Vinyl Rip',
        'CD Rip',
        'Web Rip',
        'AI Cover',
        'Backing Track',
        'Minus One',
        'TV Size',
        'Full Size',
        'Opening',
        'Ending',
      ]) {
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Beta - $suffix'),
          isFalse,
          reason: suffix,
        );
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Alpha'),
          isTrue,
          reason: suffix,
        );
        expect(
          echoLrclibTitleMatches('Alpha ($suffix)', 'Alpha'),
          isTrue,
          reason: suffix,
        );
      }
      expect(echoLrclibTitleMatches('Opening', 'Opening'), isTrue);
      expect(echoLrclibTitleMatches('Ending', 'Alpha - Ending'),
          isFalse);
      expect(echoLrclibTitleMatches('Outtake', 'Outtake'), isTrue);
      expect(echoLrclibTitleMatches('Lossless', 'Lossless'), isTrue);
      // Short format words are generic only: a segment
      // merely containing them keeps its title core.
      expect(
        echoLrclibTitleMatches('Alpha - Full Moon', 'Beta - Full Moon'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Say Hi', 'Beta - Say Hi'),
        isTrue,
      );
      // Audit siklus 35: outtake/opening/ending numbers
      // discriminate like take numbers.
      expect(
        echoLrclibTitleMatches('Alpha - Outtake 1', 'Alpha - Outtake 2'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Opening 1', 'Alpha - Opening 2'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Ending Two', 'Alpha - Ending 2'),
        isTrue,
      );
      expect(echoLrclibTitleMatches('Alpha - Opening 1', 'Alpha'),
          isTrue);
      // Review silang 35 jarum prioritas: the
      // discriminator KIND differs = different recording,
      // numbered or not. One-sided kinds still match the
      // plain title, same kind same number still matches,
      // OP/ED are Opening/Ending.
      for (final pair in [
        ('Alpha - Opening', 'Alpha - Ending'),
        ('Alpha (Opening)', 'Alpha (Ending)'),
        ('Alpha - Opening 1', 'Alpha - Ending 1'),
        ('Alpha - Outtake 1', 'Alpha - Take 1'),
        ('Alpha - Session 1', 'Alpha - Take 1'),
        ('Alpha - Version 2', 'Alpha - Take 2'),
        ('Alpha - OP 1', 'Alpha - ED 1'),
        ('Alpha - OP', 'Alpha - Ending'),
        ('Opening - Alpha', 'Ending - Alpha'),
        ('Alpha - Part 2', 'Alpha - Take 2'),
        ('Alpha - Theme Song', 'Alpha - Insert Song'),
        ("Alpha - Taylor's Version", 'Alpha - Take 1'),
      ]) {
        expect(
          echoLrclibTitleMatches(pair.$1, pair.$2),
          isFalse,
          reason: '${pair.$1} vs ${pair.$2}',
        );
      }
      expect(echoLrclibTitleMatches('Alpha - OP 1', 'Alpha - Opening 1'),
          isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ending', 'Alpha'), isTrue);
      expect(
        echoLrclibTitleMatches('Alpha - Part of Your World', 'Alpha'),
        isTrue,
      );
      // Review silang 35 family, probe live LRCLIB
      // 2026-12-21 first (see echo_lrclib.dart): proven
      // descriptor suffixes no longer share a core across
      // songs, still match their own plain title, and
      // whole titles of the same words match themselves.
      for (final suffix in [
        'OP',
        'ED',
        'OP Theme',
        'ED Theme',
        'Theme Song',
        'Insert Song',
        'Main Theme',
        '432Hz',
        'Speed Up',
        'Phonk',
        'LoFi',
        'Lo-Fi',
        'Piano Cover',
        'Guitar Cover',
        'Vocal Cover',
        'String Quartet',
        'Symphonic',
        'Acappella',
        'Off Vocal',
        'Voice Memo',
        'Rehearsal',
        'Tiny Desk',
        'Daycore',
        'Anniversary Edition',
        'Special Edition',
        'Synthwave',
        'Earrape',
        'Muffled',
        'Inst',
        'Piano',
        'Guitar',
      ]) {
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Beta - $suffix'),
          isFalse,
          reason: suffix,
        );
        expect(
          echoLrclibTitleMatches('Alpha - $suffix', 'Alpha'),
          isTrue,
          reason: suffix,
        );
        expect(
          echoLrclibTitleMatches('Alpha ($suffix)', 'Alpha'),
          isTrue,
          reason: suffix,
        );
      }
      for (final whole in [
        'OP',
        'Ed',
        'Theme Song',
        'Tiny Desk',
        'Voice Memo',
        'Speed Up',
        'String Quartet',
        'Symphonic',
        'Acappella',
        'Rehearsal',
        'Daycore',
        'Muffled',
        'Phonk',
      ]) {
        expect(echoLrclibTitleMatches(whole, whole), isTrue,
            reason: whole);
      }
      // Review silang 36 jarum: Character Song exact
      // suffix unproven live 2026-12-22 (only the
      // `... Character Theme Song` family spelling),
      // kept fail-closed; lone OP/Ed/Piano/Guitar/
      // Vocal segments unproven as suffixes, so they
      // keep a core beside the title and never carry
      // a cross-song match alone. Theme/Inst singles
      // are proven suffixes and still drop.
      for (final single in ['OP', 'Ed', 'Piano', 'Guitar', 'Vocal']) {
        expect(
          echoLrclibTitleMatches('Alpha - $single', 'Beta - $single'),
          isFalse,
          reason: single,
        );
        expect(
          echoLrclibTitleMatches('Alpha - $single', single),
          isFalse,
          reason: single,
        );
        expect(
          echoLrclibTitleMatches('Alpha - $single', 'Alpha'),
          isTrue,
          reason: single,
        );
      }
      expect(echoLrclibTitleMatches('Alpha - OP', 'Alpha - ED'), isFalse);
      expect(
        echoLrclibTitleMatches('Alpha - OP', 'Alpha - Opening'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Knight Rider - Theme', 'Knight Rider'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Theme', 'Beta - Theme'),
        isFalse,
      );
      expect(echoLrclibTitleMatches('Alpha - Inst', 'Alpha'), isTrue);
      expect(
        echoLrclibTitleMatches(
          'Alpha - Character Song',
          'Beta - Character Song',
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Character Song', 'Alpha'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Character Song', 'Character Song'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches(
          'Alpha - Character Song',
          'Alpha - Insert Song',
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches(
          'Wish You - Lucia Character Theme Song',
          'Wish You - Theme Song',
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches(
          'Wish You - Lucia Character Theme Song',
          'Wish You',
        ),
        isTrue,
      );
      // Common title words in a segment keep their core:
      // generic-only words are not markers.
      expect(
        echoLrclibTitleMatches('Alpha - Love Song', 'Beta - Love Song'),
        isTrue,
      );
      expect(echoLrclibTitleMatches('Piano Man', 'Piano Man'), isTrue);
      expect(echoLrclibTitleMatches('Love Song', 'Love Song'), isTrue);
      expect(echoLrclibTitleMatches('Live Forever', 'Live Forever'),
          isTrue);
      // Real LRCLIB spellings (live 2026-12-21): the vault
      // suffix is shared by different songs, bracketed
      // club-mix/feat suffixes belong to their own song.
      expect(
        echoLrclibTitleMatches(
          'Teeth - Live From The Vault',
          'Easier - Live From The Vault',
        ),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Teeth - Live From The Vault', 'Teeth'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Sakhiyaan - Club Mix', 'Sakhiyaan (Club Mix)'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Whispers - feat. Avonlea', 'Whispers'),
        isTrue,
      );
      expect(
        parseEchoLrclibCandidate(
          _candidate(title: 'Stay Stay Stay'),
          trackTitle: 'Fixture Song',
          trackArtist: null,
          trackDurationSec: 200,
        ),
        isNull,
      );
      final noTitle = _candidate()..remove('trackName');
      expect(
        parseEchoLrclibCandidate(
          noTitle,
          trackTitle: 'Fixture Song',
          trackArtist: 'Fixture Artist',
          trackDurationSec: 200,
        ),
        isNull,
      );
    });

    test('instrumental returns null, not borrowed words', () {
      expect(
        parseEchoLrclibCandidate(
          _candidate(instrumental: true),
          trackTitle: 'Fixture Song',
        trackArtist: 'Fixture Artist',
          trackDurationSec: 200,
        ),
        isNull,
      );
    });
  });

  group('client', () {
    test('exact get synced wins without search', () async {
      final seen = <Uri>[];
      final client = EchoLrclibClient(
        fetcher: (uri) async {
          seen.add(uri);
          return (status: 200, body: jsonEncode(_candidate()));
        },
      );
      final lyrics = await client.fetch(_track());
      expect(lyrics!.isSynced, isTrue);
      expect(seen, hasLength(1));
      expect(seen.single.path, '/api/get');
      expect(seen.single.queryParameters['duration'], '200');
    });

    test('404 exact falls back to search, wrong artist skipped', () async {
      final client = EchoLrclibClient(
        fetcher: (uri) async {
          if (uri.path == '/api/get') return (status: 404, body: '{}');
          return (
            status: 200,
            body: jsonEncode([
              _candidate(artist: 'Someone Else'),
              _candidate(),
            ]),
          );
        },
      );
      final lyrics = await client.fetch(_track());
      expect(lyrics!.isSynced, isTrue);
      expect(lyrics.lines.first.text, 'first line');
    });

    test('transport failure and junk body are no-lyrics, not throws',
        () async {
      final down = EchoLrclibClient(fetcher: (_) async => null);
      expect(await down.fetch(_track()), isNull);
      final junk = EchoLrclibClient(
        fetcher: (_) async => (status: 200, body: '<html>nope'),
      );
      expect(await junk.fetch(_track()), isNull);
    });

    test('no artist and no duration: refuses to guess', () async {
      var called = false;
      final client = EchoLrclibClient(
        fetcher: (_) async {
          called = true;
          return (status: 200, body: jsonEncode(_candidate()));
        },
      );
      expect(
        await client.fetch(_track(artists: const [], durationMs: null)),
        isNull,
      );
      expect(called, isFalse);
    });
  });

  group('manual offset', () {
    test('positive sooner, negative later, clamped at zero', () {
      final lyrics = parseEchoLyrics(
        '[00:05.00]first line here\n[00:10.00]second line\n',
      )!;
      final sooner = lyrics.shiftedBy(const Duration(seconds: 2));
      expect(sooner.lines.first.start, const Duration(seconds: 3));
      expect(sooner.lineIndexAt(const Duration(seconds: 3)), 0);
      final later = lyrics.shiftedBy(const Duration(seconds: -2));
      expect(later.lines.first.start, const Duration(seconds: 7));
      final clamped = lyrics.shiftedBy(const Duration(minutes: 5));
      expect(clamped.lines.first.start, Duration.zero);
      expect(
        clamped.lines[1].start! >= clamped.lines[0].start!,
        isTrue,
      );
      // Original untouched; plain unchanged.
      expect(lyrics.lines.first.start, const Duration(seconds: 5));
      final plain = parseEchoLyrics('just words\n')!;
      expect(identical(plain.shiftedBy(const Duration(seconds: 1)), plain),
          isTrue);
    });

    test('offset sidecar round-trips clamped, remove cleans it', () async {
      final dir = await Directory.systemTemp.createTemp('ea4_offset');
      addTearDown(() => dir.delete(recursive: true));
      final cache = EchoLyricsSidecarCache(directoryProvider: () async => dir);
      final key = EchoLyricsSidecarCache.keyFor(
        profileId: 'p',
        extensionKey: 'fixture',
        trackId: 't1',
      );
      expect(await cache.readOffsetMs(key), 0);
      await cache.writeOffsetMs(key, 1500);
      expect(await cache.readOffsetMs(key), 1500);
      await cache.writeOffsetMs(key, 999999);
      expect(await cache.readOffsetMs(key), 30000);
      await cache.remove(key);
      expect(await cache.readOffsetMs(key), 0);
      expect(await cache.readOffsetMs('not-a-hash'), 0);
    });
  });

  group('translation', () {
    test('fills missing secondaries, dedupes chorus, keeps bilingual',
        () async {
      final lyrics = parseEchoLyrics(
        '[00:05.00]hello world\n'
        '[00:10.00]already paired\n'
        '[00:10.00]sudah berpasangan\n'
        '[00:15.00]hello world\n',
      )!;
      var calls = 0;
      final translated = await translateEchoLyrics(
        lyrics,
        targetLanguage: 'id',
        translator: (text, lang) async {
          calls++;
          return 'terjemahan: $text';
        },
      );
      expect(calls, 1);
      expect(translated!.lines[0].secondary, 'terjemahan: hello world');
      expect(translated.lines[1].secondary, 'sudah berpasangan');
      expect(translated.lines[2].secondary, 'terjemahan: hello world');
      expect(translated.lines[0].start, const Duration(seconds: 5));
    });

    test('all failures or identical results return null honestly',
        () async {
      final lyrics = parseEchoLyrics('[00:05.00]hello world\n')!;
      expect(
        await translateEchoLyrics(
          lyrics,
          targetLanguage: 'id',
          translator: (_, _) async => throw StateError('down'),
        ),
        isNull,
      );
      expect(
        await translateEchoLyrics(
          lyrics,
          targetLanguage: 'en',
          translator: (text, _) async => text,
        ),
        isNull,
      );
    });
  });

  group('siklus38 alias/kind/multiword/sufiks terprobe', () {
    test('alias judul utuh OP/ED dan kind character segmen murni', () {
      expect(echoLrclibTitleMatches('OP', 'Opening'), isTrue);
      expect(echoLrclibTitleMatches('ED', 'Ending'), isTrue);
      expect(echoLrclibTitleMatches('OP 1', 'Opening 1'), isTrue);
      expect(echoLrclibTitleMatches('ED 1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('OP', 'ED'), isFalse);
      expect(echoLrclibTitleMatches('OP 1', 'Ending 1'), isFalse);
      expect(
        echoLrclibTitleMatches(
            'Alpha - Character Theme Song', 'Alpha - Theme Song'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Character Theme Song', 'Alpha'),
        isTrue,
      );
    });

    test('jarum review38: Ed nama bukan Ending, Character Theme bukan Theme',
        () {
      // Whole-title alias is exact-case OP/ED only: a song or
      // artist actually called Ed must not borrow Ending.
      expect(echoLrclibTitleMatches('Ed', 'Ending'), isFalse);
      expect(echoLrclibTitleMatches('Ed 1', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('Ed', 'Ed'), isTrue);
      expect(echoLrclibTitleMatches('ED', 'Ending'), isTrue);
      expect(echoLrclibTitleMatches('ED 2', 'Ending 2'), isTrue);
      // Character Theme is the character family, not plain Theme.
      expect(
        echoLrclibTitleMatches(
            'Alpha - Character Theme', 'Alpha - Theme'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches(
            'Alpha - Character Theme', 'Alpha - Character Song'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Character Theme', 'Alpha'),
        isTrue,
      );
    });

    test('multiword generik-awal dan Tiny Desk Concert', () {
      // Plain one-sided still matches (as single-word
      // form); cross/whole borrowing is what closes.
      expect(echoLrclibTitleMatches('Alpha - Ed Sheeran', 'Alpha'),
          isTrue);
      expect(
        echoLrclibTitleMatches(
            'Alpha - Ed Sheeran', 'Beta - Ed Sheeran'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches(
            'Alpha - Piano Man', 'Beta - Piano Man'),
        isFalse,
      );
      expect(echoLrclibTitleMatches('Alpha - Piano Man', 'Piano Man'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Piano Cover', 'Alpha'),
          isTrue);
      expect(
        echoLrclibTitleMatches(
            'Alpha - Tiny Desk Concert', 'Beta - Tiny Desk Concert'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Levitating (Tiny Desk Concert)',
            'Levitating'),
        isTrue,
      );
      expect(
        echoLrclibTitleMatches('Tiny Desk Concert', 'Tiny Desk Concert'),
        isTrue,
      );
    });

    test('sufiks terprobe Violin/HQ, tak-terbukti fail-closed', () {
      expect(echoLrclibTitleMatches('Alpha - Violin', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Violin', 'Beta - Violin'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - HQ', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - HQ', 'Beta - HQ'), isFalse);
      for (final w in ['Chipmunk', 'Soundcheck', 'Underwater']) {
        expect(echoLrclibTitleMatches('Alpha - $w', 'Beta - $w'),
            isFalse, reason: w);
        expect(echoLrclibTitleMatches('Alpha - $w', 'Alpha'), isTrue,
            reason: w);
        expect(echoLrclibTitleMatches(w, w), isTrue, reason: w);
        expect(echoLrclibTitleMatches('Alpha - $w', w), isFalse,
            reason: w);
      }
    });

    test('probe review40: Theme cross-artist and alias punctuation', () {
      // Review silang 40 probes, proven here: a kind-only segment
      // never borrows across artists, Theme is not Theme Song,
      // and punctuated/mixed-case aliases stay fail-closed.
      expect(echoLrclibTitleMatches('Alpha - Theme', 'Beta - Theme'),
          isFalse);
      expect(echoLrclibTitleMatches('Theme', 'Theme Song'), isFalse);
      expect(
        echoLrclibTitleMatches(
            'Alpha - Character Theme', 'Beta - Character Theme'),
        isFalse,
      );
      expect(
        echoLrclibTitleMatches('Alpha - Character Theme', 'Theme'),
        isFalse,
      );
      expect(echoLrclibTitleMatches('ED.', 'Ending'), isFalse);
      expect(echoLrclibTitleMatches('Op 1', 'Opening 1'), isFalse);
      expect(echoLrclibTitleMatches('OP Theme', 'Theme'), isFalse);
    });

    test('probe siklus42: fused OP1/ED1 alias fail-closed', () {
      // Fused alias spellings (no space) must behave like
      // their spaced forms: same alias matches itself, a
      // kind-only fused segment never borrows across
      // artists, and OP vs ED kinds stay distinct.
      expect(echoLrclibTitleMatches('OP1', 'OP1'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - OP1', 'Beta - OP1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - ED1', 'Alpha - OP1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP1', 'Alpha - OP2'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP1', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('OP1 - Alpha', 'OP1 - Beta'),
          isFalse);
    });

    test('probe siklus43: fused alias case/zero/multi-segment', () {
      // Review silang 42 jarum 2: lowercase/mixed fused
      // spellings, zero-padded numbers, descriptor
      // multi-segment. `Ed1` (a name) stays not-an-ending.
      expect(echoLrclibTitleMatches('Alpha - op1', 'Beta - op1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Op1', 'Beta - Op1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - ed1', 'Alpha - op1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - op1', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('op1', 'OP1'), isTrue);
      expect(echoLrclibTitleMatches('OP01', 'OP1'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - OP01', 'Alpha - OP1'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - OP1 - Theme', 'Beta - OP1 - Theme'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP1 - Theme', 'Alpha'),
          isTrue);
      expect(echoLrclibTitleMatches('Ed1', 'Ending 1'), isFalse);
      // Audit siklus43: bracketed lowercase fused alias and
      // a fused-alias Theme segment must not borrow either.
      expect(echoLrclibTitleMatches('Alpha (op1)', 'Alpha (ed1)'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Alpha - OP1 Theme', 'Beta - OP1 Theme'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - op1 theme', 'Alpha'),
          isTrue);
    });

    test('probe siklus44: eD1/oP1, Ed01/Op01, OP0/OP001, tails', () {
      // Review silang 43 jarum 2. `eD1` is not the name
      // shape `Ed1` - a weird mixed case is still the
      // ending descriptor; `oP1` already judged.
      expect(echoLrclibTitleMatches('Alpha - eD1', 'Beta - eD1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - eD1', 'Alpha - oP1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - oP1', 'Beta - oP1'),
          isFalse);
      expect(echoLrclibTitleMatches('eD1', 'ED1'), isTrue);
      // The name exception is exactly `Ed` + digits:
      // `Ed01` is still a name, never Ending 1; `Op01`
      // is the descriptor with a zero-padded number.
      expect(echoLrclibTitleMatches('Ed01', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('Op01', 'OP1'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Op01', 'Beta - Op01'),
          isFalse);
      // Zero and zero-padded numbers discriminate like
      // any number; OP001 is OP1.
      expect(echoLrclibTitleMatches('Alpha - OP0', 'Alpha - OP1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP0', 'Beta - OP0'),
          isFalse);
      expect(echoLrclibTitleMatches('OP001', 'OP1'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - OP001', 'Alpha - OP1'),
          isTrue);
      // Fused alias with a letter tail (`OP1a`,
      // `op1remix`) is still the descriptor - it must
      // not borrow across artists on the fused core.
      expect(echoLrclibTitleMatches('Alpha - OP1a', 'Beta - OP1a'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Alpha - op1remix', 'Beta - op1remix'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP1a', 'Alpha - ED1a'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP1a', 'Alpha'), isTrue);
    });

    test('audit siklus44: fused full discriminator words', () {
      // Same fused shape, full kind words: `Opening1` /
      // `Part2` segments borrowed across artists on the
      // fused core like `OP1` did.
      expect(
          echoLrclibTitleMatches(
              'Alpha - Opening1', 'Beta - Opening1'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Alpha - Opening1', 'Alpha - Ending1'),
          isFalse);
      expect(echoLrclibTitleMatches('Opening1', 'Opening 1'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Part2', 'Beta - Part2'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Part2', 'Alpha - Part3'),
          isFalse);
      expect(echoLrclibTitleMatches('Part2', 'Part 2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Opening1', 'Alpha'),
          isTrue);
    });

    test('probe siklus45: ED01/eD01 vs Ed01, Ed1a/Ed0, OP00, Pt2', () {
      // Review silang 44 jarum 2. Uppercase/weird-case
      // zero-padded alias is the descriptor; the name
      // exception is exactly `Ed` + digits, and a lone
      // name segment must not borrow across artists
      // (sisa penulis siklus44: segmen nama tunggal).
      expect(echoLrclibTitleMatches('Alpha - ED01', 'Beta - ED01'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - eD01', 'Beta - eD01'),
          isFalse);
      expect(echoLrclibTitleMatches('ED01', 'ED1'), isTrue);
      expect(echoLrclibTitleMatches('eD01', 'ED1'), isTrue);
      expect(echoLrclibTitleMatches('Ed01', 'ED01'), isFalse);
      expect(echoLrclibTitleMatches('Alpha - Ed01', 'Beta - Ed01'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Ed01', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('Ed01', 'Ed01'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ed01', 'Ed01'), isFalse);
      // Name shape with tail / zero: same lone-segment
      // guard, never an ending.
      expect(echoLrclibTitleMatches('Alpha - Ed1a', 'Beta - Ed1a'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Ed0', 'Beta - Ed0'),
          isFalse);
      expect(echoLrclibTitleMatches('Ed1a', 'Ed1a'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ed1a', 'Alpha'), isTrue);
      // OP00 is OP0; OP0a is the descriptor with a tail.
      expect(echoLrclibTitleMatches('OP00', 'OP0'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - OP00', 'Alpha - OP0'),
          isTrue);
      expect(echoLrclibTitleMatches('Alpha - OP0a', 'Beta - OP0a'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP0a', 'Beta - OP1'),
          isFalse);
      expect(echoLrclibTitleMatches('Opening0', 'OP0'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Part0', 'Alpha - Part1'),
          isFalse);
      // Cross-spelling fused kind words are the same kind.
      expect(echoLrclibTitleMatches('Opening01', 'OP1'), isTrue);
      expect(echoLrclibTitleMatches('Ending01', 'ED1'), isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - Opening1a', 'Beta - Opening1a'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Alpha - Part2remix', 'Beta - Part2remix'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP1a', 'Beta - OP1'),
          isFalse);
      // Sisa penulis siklus44: abbreviated fused kind
      // is the same discriminator as the full word.
      expect(echoLrclibTitleMatches('Pt2', 'Part 2'), isTrue);
      expect(echoLrclibTitleMatches('Pt2', 'Part2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Pt2', 'Beta - Pt2'),
          isFalse);
      // Audit siklus45: same abbreviation family.
      expect(echoLrclibTitleMatches('Vol2', 'Volume 2'), isTrue);
      expect(echoLrclibTitleMatches('Ep2', 'Episode 2'), isTrue);
      expect(echoLrclibTitleMatches('Disk2', 'Disc 2'), isTrue);
      // Siklus46: Chapter dipisah dari Part (review45
      // jarum 2); ekspektasi siklus45 dibalik sadar.
      expect(echoLrclibTitleMatches('Chapter2', 'Chapter 2'),
          isTrue);
      expect(echoLrclibTitleMatches('Alpha (Ed01)', 'Beta (Ed01)'),
          isFalse);
    });

    test('probe siklus46: Chapter bukan Part, Pt0/Ep01/Pt2a/Ed2a', () {
      // Review silang 45 jarum 2: Chapter2 = Part 2 menyamakan
      // semantik beda (chapter != part di sebagian katalog);
      // tanpa bukti data LRCLIB nyata sebaliknya, Chapter
      // dipisah jadi kind sendiri (fail-safe anti pinjam
      // lirik salah). Ch2 adalah singkatan Chapter yang sama.
      expect(echoLrclibTitleMatches('Chapter2', 'Part 2'), isFalse);
      expect(echoLrclibTitleMatches('Chapter2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Ch2', 'Chapter 2'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter2', 'Alpha - Part2'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2', 'Beta - Chapter 2'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2', 'Alpha - Chapter 3'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Ch2', 'Beta - Ch2'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chapter2', 'Alpha'),
          isTrue);
      // Nol / zero-padded pada kind singkatan.
      expect(echoLrclibTitleMatches('Pt0', 'Part 0'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Pt0', 'Alpha - Part1'),
          isFalse);
      expect(echoLrclibTitleMatches('Vol0', 'Volume 0'), isTrue);
      expect(echoLrclibTitleMatches('Ep01', 'Episode 1'), isTrue);
      expect(echoLrclibTitleMatches('Disk01', 'Disc 1'), isTrue);
      // Ekor huruf pada kind singkatan/spasi.
      expect(echoLrclibTitleMatches('Pt2a', 'Part 2a'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Pt2a', 'Beta - Pt2a'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Part 2a', 'Beta - Part 2a'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Pt2a', 'Alpha - Pt2'),
          isFalse);
      // Guard segmen nama Ed+digit+huruf umum, bukan hanya Ed1a.
      expect(echoLrclibTitleMatches('Alpha - Ed2a', 'Beta - Ed2a'),
          isFalse);
      expect(echoLrclibTitleMatches('Ed2a', 'Ed2a'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ed2a', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ed2a', 'Ed2a'), isFalse);
    });

    test('probe siklus47: Chap/Chpt, Op2a/Ed2 segmen, ekor lintas alias', () {
      // Review silang 46 jarum 2: singkatan chapter lain
      // (Chap/Chpt/Chp) adalah kind chapter yang sama -
      // nomornya wajib diskriminasi, bukan pinjam lirik
      // chapter lain lewat core bersama.
      expect(echoLrclibTitleMatches('Chap2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Chpt2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Chp2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap2', 'Alpha - Chapter 3'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chpt2', 'Alpha - Chpt3'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap 2', 'Beta - Chap 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap2', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap2', 'Alpha - Part 2'),
          isFalse);
      // Ch tetap chapter (keputusan siklus46; bacaan channel
      // tanpa bukti data tidak membalik fail-safe ini).
      expect(echoLrclibTitleMatches('Ch2', 'Chapter 2'), isTrue);
      // Segmen Op2a/Ed2 polos: guard nama Ed simetris,
      // alias OP berekor tidak pinjam lintas artis.
      expect(echoLrclibTitleMatches('Alpha - Op2a', 'Beta - Op2a'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Ed2', 'Beta - Ed2'), isFalse);
      expect(echoLrclibTitleMatches('Ed2', 'Ed2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ed2', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ed2', 'Ed2'), isFalse);
      // Ekor huruf lintas alias kind sama tetap diskriminasi.
      expect(echoLrclibTitleMatches('Chapter2a', 'Chapter2'), isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chapter2a', 'Alpha - Chap2'),
          isFalse);
      expect(echoLrclibTitleMatches('Pt2a', 'Part 2b'), isFalse);
      expect(echoLrclibTitleMatches('Chap2a', 'Chapter 2a'), isTrue);
    });

    test('probe siklus48: Chap bertitik/spasi/nol, ekor sesama singkatan',
        () {
      // Review silang 47 jarum 2: singkatan chapter
      // bertitik (Chap.2/Chp.2) adalah kind chapter yang
      // sama - nomornya wajib diskriminasi, bukan pinjam
      // lirik chapter lain lewat core bersama.
      expect(echoLrclibTitleMatches('Chap.2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Chp.2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Chpt.2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap.2', 'Alpha - Chapter 3'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap.2', 'Beta - Chap.2'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap.2', 'Alpha'), isTrue);
      expect(echoLrclibTitleMatches('Chap.2a', 'Chapter 2a'), isTrue);
      expect(echoLrclibTitleMatches('Chap.2a', 'Chapter 2'), isFalse);
      // Spasi vs fused lintas alias kind sama.
      expect(echoLrclibTitleMatches('Chap 2', 'Chapter2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap 2', 'Alpha - Chapter3'),
          isFalse);
      // Nol / leading-zero pada singkatan baru.
      expect(echoLrclibTitleMatches('Chap0', 'Chapter 0'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap0', 'Alpha - Chapter1'),
          isFalse);
      expect(echoLrclibTitleMatches('Chap01', 'Chapter 1'), isTrue);
      expect(echoLrclibTitleMatches('Chp01', 'Chap1'), isTrue);
      // Ekor huruf sesama singkatan baru tetap diskriminasi.
      expect(echoLrclibTitleMatches('Chap2b', 'Chap2a'), isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap2b', 'Alpha - Chap2a'),
          isFalse);
    });

    test('probe siklus49: bertitik kind lain, desimal chapter', () {
      // Review silang 48 jarum 2: titik+spasi, kata penuh
      // bertitik, kind lain bertitik, leading-zero
      // bertitik, ekor sesama singkatan bertitik, desimal
      // chapter jangan sama dengan bilangan bulatnya,
      // titik ganda jangan over-match.
      expect(echoLrclibTitleMatches('Chap. 2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap. 2', 'Alpha - Chapter 3'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter.2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Vol.2', 'Volume 2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Vol.2', 'Alpha - Volume 3'),
          isFalse);
      expect(echoLrclibTitleMatches('Pt.2', 'Part 2'), isTrue);
      expect(echoLrclibTitleMatches('Ep.2', 'Episode 2'), isTrue);
      expect(echoLrclibTitleMatches('Chap.02', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Chap.2a', 'Chap.2b'), isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap.2a', 'Alpha - Chap.2b'),
          isFalse);
      // Desimal: 2.5 bukan 2, ejaan desimal sama cocok.
      expect(echoLrclibTitleMatches('Chap.2.5', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Chap2.5', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2.5', 'Chapter 2'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2.5', 'Alpha - Chapter 2'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chap.2.5', 'Alpha - Chapter 2.5'),
          isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap2.5', 'Alpha - Chapter 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2.50', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2.05', 'Chapter 2.5'), isFalse);
      // Titik ganda: judul utuh tidak over-match, nomor
      // beda segmen tetap diskriminasi.
      expect(echoLrclibTitleMatches('Chap..2', 'Chapter 2'), isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap..2', 'Alpha - Chapter 3'),
          isFalse);
      // Audit siklus49 keluarga sama: desimal alias
      // OP/ED juga sub-nomor, bukan bilangan bulatnya.
      expect(echoLrclibTitleMatches('Alpha - OP1.5', 'Alpha - Opening 1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - OP1.5', 'Alpha - Opening 1.5'),
          isTrue);
    });

    test('probe siklus50: desimal lanjutan, koma, OP/ED bertitik', () {
      // Review silang 49 jarum 2: desimal+ekor huruf,
      // leading-zero+desimal, titik ekor, multi-titik
      // jangan over-match, desimal kind lain, koma
      // desimal locale, Chap.10.5 vs Chapter 1, ED/OP
      // bertitik. Audit Echo keluarga sama.
      expect(echoLrclibTitleMatches('Chap.2.5a', 'Chapter 2.5a'), isTrue);
      expect(echoLrclibTitleMatches('Chap.2.5a', 'Chapter 2.5'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chap.2.5a', 'Alpha - Chapter 2.5b'),
          isFalse);
      expect(echoLrclibTitleMatches('Chap.02.5', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Chap.2.', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Chap.2.', 'Alpha - Chapter 3'),
          isFalse);
      expect(echoLrclibTitleMatches('Chap.2.5.1', 'Chapter 2.5'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chap.2.5.1', 'Alpha - Chapter 2.5'),
          isFalse);
      expect(echoLrclibTitleMatches('Chap.2.5.1', 'Chapter 2.5.1'), isTrue);
      expect(echoLrclibTitleMatches('Vol.2.5', 'Volume 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Vol.2.5', 'Alpha - Volume 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Ep.0.5', 'Episode 0.5'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - Ep.0.5', 'Alpha - Episode 0'),
          isFalse);
      // Koma desimal locale: 2,5 bukan 2, sama dengan 2.5.
      expect(echoLrclibTitleMatches('Chapter 2,5', 'Chapter 2.5'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2,5', 'Alpha - Chapter 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - Chap.10.5', 'Alpha - Chapter 1'),
          isFalse);
      expect(echoLrclibTitleMatches('Alpha - ED1.5', 'Alpha - Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED1.5', 'Ending 1.5'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - OP.1.5', 'Alpha - Opening 1'),
          isFalse);
      expect(echoLrclibTitleMatches('OP.1.5', 'Opening 1.5'), isTrue);
      expect(echoLrclibTitleMatches('Alpha - OP.2', 'Alpha - Opening 3'),
          isFalse);
    });

    test('probe siklus51: rantai campuran, alias koma/titik', () {
      // Review silang 50 jarum 2: rantai+ekor huruf,
      // rantai koma, campuran titik/koma jangan
      // over-match, normalisasi segmen rantai, ED.1.5,
      // OP.1,5, titik/koma ekor.
      expect(echoLrclibTitleMatches('Chap.2.5.1a', 'Chapter 2.5.1a'), isTrue);
      expect(echoLrclibTitleMatches('Chap.2.5.1a', 'Chapter 2.5.1'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chap.2.5.1a', 'Alpha - Chapter 2.5.1b'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2,5,1', 'Chapter 2.5.1'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2,5,1', 'Alpha - Chapter 2.5'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2.5,1', 'Chapter 2.5.1'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2,5.1', 'Chapter 2.5.1'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2.5,1', 'Alpha - Chapter 2.5'),
          isFalse);
      expect(echoLrclibTitleMatches('Chap.2.50.0', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Chap.2.50.0', 'Chapter 2.5.1'), isFalse);
      expect(echoLrclibTitleMatches('ED.1.5', 'Ending 1.5'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - ED.1.5', 'Alpha - Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('OP.1,5', 'Opening 1.5'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - OP.1,5', 'Alpha - Opening 1'), isFalse);
      expect(echoLrclibTitleMatches('Chap.2.5.', 'Chapter 2.5'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chap.2.5.', 'Alpha - Chapter 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2,', 'Chapter 2'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2,', 'Alpha - Chapter 3'),
          isFalse);
      // Audit keluarga sama: campuran+ekor huruf,
      // koma ekor rantai, titik ganda fail-safe.
      expect(echoLrclibTitleMatches('Chap.2,5.1a', 'Chapter 2.5.1a'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chap.2,5.1a', 'Alpha - Chapter 2.5.1'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2.5,', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2..5', 'Chapter 2.5'), isFalse);
      expect(echoLrclibTitleMatches('OP.1,5,', 'Opening 1.5'), isTrue);
      expect(echoLrclibTitleMatches('ED,', 'Ending'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2..5', 'Alpha - Chapter 2'),
          isFalse);
    });

    test('probe siklus52: rantai cacat, ekor campuran, alias koma', () {
      // Review silang 51 jarum 2: titik tripel, koma
      // ganda, campuran kosong, kosong interior rantai
      // panjang, ekor ganda, diskriminasi cacat, ekor
      // campuran, alias koma tanpa titik ED,1/OP,1.
      expect(echoLrclibTitleMatches('Chapter 2...5', 'Chapter 2.5'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2...5', 'Alpha - Chapter 2'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Chapter 2...5', 'Chapter 2..5'), isFalse);
      expect(echoLrclibTitleMatches('Chapter 2...5', 'Chapter 2...5'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2,,5', 'Chapter 2,5'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2,,5', 'Alpha - Chapter 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2,,5', 'Chapter 2..5'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2.,5', 'Chapter 2.5'), isFalse);
      expect(echoLrclibTitleMatches('Chapter 2,.5', 'Chapter 2.5'), isFalse);
      expect(echoLrclibTitleMatches('Chapter 2.,5', 'Chapter 2..5'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2.5..1', 'Chapter 2.5.1'), isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2.5..1', 'Alpha - Chapter 2.5'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2..', 'Chapter 2'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2..', 'Alpha - Chapter 3'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter 2..5', 'Chapter 2..6'), isFalse);
      expect(echoLrclibTitleMatches('Chapter 2..5', 'Chapter 2..5a'), isFalse);
      expect(echoLrclibTitleMatches('Chapter 2.5.,', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('Chapter 2.5,.', 'Chapter 2.5'), isTrue);
      expect(echoLrclibTitleMatches('OP.1,5.', 'Opening 1.5'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chapter 2.5.,', 'Alpha - Chapter 2'),
          isFalse);
      // Alias koma+nomor: sama dengan alias titik,
      // diskriminasi desimal tidak bocor, alias polos
      // tetap fail-closed, nama Ed tidak ikut.
      expect(echoLrclibTitleMatches('ED,1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('OP,1', 'Opening 1'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - ED,1', 'Alpha - Ending 1.5'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - ED,1.5', 'Alpha - Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED,1,5', 'Ending 1.5'), isTrue);
      expect(echoLrclibTitleMatches('OP,1a', 'Opening 1a'), isTrue);
      expect(echoLrclibTitleMatches('ED,', 'Ending'), isFalse);
      expect(echoLrclibTitleMatches('Ed,1', 'Ending 1'), isFalse);
      // Audit keluarga sama: kind penuh koma.
      expect(echoLrclibTitleMatches('Chap,2.5', 'Chapter 2.5'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - Chap,2.5', 'Alpha - Chapter 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter,2', 'Chapter 2'), isTrue);
    });
    test('probe siklus53: alias koma varian, rantai awalan', () {
      // Review silang 52 jarum 2: pin eksplisit ekor
      // campuran (sudah terpin siklus52, varian Alpha
      // di sini), alias koma varian, kind penuh koma,
      // rantai cacat lanjutan, diskriminasi huruf.
      expect(
          echoLrclibTitleMatches(
              'Alpha - Chapter 2.5,.', 'Alpha - Chapter 2.5'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - OP.1,5.', 'Alpha - Opening 1.5'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - OP.1,5.', 'Alpha - Opening 1'),
          isFalse);
      // Alias pemisah ganda = rantai cacat, bukan nomor
      // polos; diskriminasi desimal tidak bocor.
      expect(echoLrclibTitleMatches('ED,,1', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED,,1', 'ED..1'), isTrue);
      expect(echoLrclibTitleMatches('ED,,1', 'ED...1'), isFalse);
      expect(echoLrclibTitleMatches('ED..1', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED...1', 'Ending 1'), isFalse);
      expect(
          echoLrclibTitleMatches(
              'Alpha - ED,,1', 'Alpha - Ending 1.5'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Alpha - ED,,1', 'Alpha - Ending 1'),
          isFalse);
      // Alias koma ber-spasi + nol awalan = nomor sama.
      expect(echoLrclibTitleMatches('ED, 1', 'Ending 1'), isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - ED, 1', 'Alpha - Ending 1.5'),
          isFalse);
      expect(echoLrclibTitleMatches('OP ,1', 'Opening 1'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - OP ,1', 'Alpha - Opening 2'),
          isFalse);
      expect(echoLrclibTitleMatches('ED,01', 'Ending 1'), isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - ED,01', 'Alpha - Ending 1.5'),
          isFalse);
      // Kind penuh koma.
      expect(echoLrclibTitleMatches('Opening,1', 'Opening 1'), isTrue);
      expect(echoLrclibTitleMatches('Ending,1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('Opening, 1', 'Opening 1'), isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - Opening,1', 'Alpha - Opening 1.5'),
          isFalse);
      // Rantai cacat lanjutan + awalan titik.
      expect(
          echoLrclibTitleMatches('Chapter 2....5', 'Chapter 2...5'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Chapter 2....5', 'Chapter 2..5'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Chapter 2....5', 'Chapter 2....5'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'Alpha - Chapter 2....5', 'Alpha - Chapter 2'),
          isFalse);
      expect(echoLrclibTitleMatches('Chapter ..5', 'Chapter 5'), isFalse);
      expect(echoLrclibTitleMatches('Chapter .5', 'Chapter 5'), isFalse);
      expect(
          echoLrclibTitleMatches('Chapter .5', 'Chapter 0.5'), isFalse);
      expect(
          echoLrclibTitleMatches('Chapter ..5', 'Chapter .5'), isFalse);
      expect(
          echoLrclibTitleMatches(
              'Alpha - Chapter .5', 'Alpha - Chapter 5'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Chapter 2..5..1', 'Chapter 2.5.1'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Chapter 2..5..1', 'Chapter 2..5.1'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Chapter 2..5..1', 'Chapter 2.5..1'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Chapter 2..5..1', 'Chapter 2..5..1'),
          isTrue);
      // Diskriminasi huruf pada rantai cacat.
      expect(
          echoLrclibTitleMatches('Chapter 2,,5a', 'Chapter 2,,5b'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Chapter 2,,5a', 'Chapter 2,,5a'),
          isTrue);
      expect(
          echoLrclibTitleMatches('Chapter 2,,5a', 'Chapter 2,,5'),
          isFalse);
    });
    test('probe siklus54: spasi/pemisah/fullwidth berikutnya', () {
      // Review silang 53 jarum 2: spasi dua sisi, tab,
      // desimal ber-spasi, ganda+leading-zero, kind
      // ganda, awalan+huruf, rantai campuran, fullwidth.
      expect(echoLrclibTitleMatches('ED , 1', 'Ending 1'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - ED , 1', 'Alpha - Ending 1.5'),
          isFalse);
      expect(echoLrclibTitleMatches('OP\t,1', 'Opening 1'), isTrue);
      expect(echoLrclibTitleMatches('ED, 1.5', 'Ending 1.5'), isTrue);
      expect(echoLrclibTitleMatches('ED, 1.5', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED,,01', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED,,01', 'ED..01'), isTrue);
      expect(echoLrclibTitleMatches('ED,,01', 'ED...01'), isFalse);
      expect(echoLrclibTitleMatches('ED...01', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('Ending..1', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('Ending..1', 'Ending..1'), isTrue);
      expect(echoLrclibTitleMatches('Opening , 1', 'Opening 1'), isTrue);
      expect(echoLrclibTitleMatches('Chap..2', 'Chap.2'), isFalse);
      expect(echoLrclibTitleMatches('Chap..2', 'Chapter 2'), isFalse);
      expect(echoLrclibTitleMatches('Chap.2', 'Chapter 2'), isTrue);
      expect(echoLrclibTitleMatches('Chapter .5a', 'Chapter 5'), isFalse);
      expect(echoLrclibTitleMatches('Chapter .5a', 'Chapter 5a'), isFalse);
      expect(echoLrclibTitleMatches('Chapter .5a', 'Chapter .5'), isFalse);
      expect(
          echoLrclibTitleMatches('Chapter 2,,5.1', 'Chapter 2.5.1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Chapter 2,,5.1', 'Chapter 2..5.1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('Chapter 2.5,,1', 'Chapter 2.5.1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Chapter 2.5,,1', 'Chapter 2.5..1'),
          isTrue);
      // Fullwidth = ejaan sama (NFKC): koma/digit/titik
      // fullwidth cocok, diskriminasi desimal tidak
      // bocor, alias polos fullwidth tetap fail-closed,
      // nama Ed fullwidth tidak ikut.
      expect(echoLrclibTitleMatches('ED\uFF0C1', 'Ending 1'), isTrue);
      expect(
          echoLrclibTitleMatches('Alpha - ED\uFF0C1', 'Alpha - Ending 1.5'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Chapter \uFF12\uFF0E\uFF15', 'Chapter 2.5'),
          isTrue);
      expect(
          echoLrclibTitleMatches('Chapter \uFF12\uFF0E\uFF15', 'Chapter 2'),
          isFalse);
      expect(echoLrclibTitleMatches('ED\uFF0C', 'Ending'), isFalse);
      expect(echoLrclibTitleMatches('Ed\uFF0C1', 'Ending 1'), isFalse);
    });

    test('probe siklus55: fullwidth penuh unicode pemisah', () {
      // Review silang 54 jarum 2: huruf fullwidth penuh,
      // digit non-ASCII, spasi NBSP/U+3000 di tengah,
      // zero-width/combining, pemisah dash/slash/
      // underscore/kolon + kurung, campuran. Ejaan sama
      // (NFKC/nilai digit sama) cocok, diskriminasi
      // nomor/desimal/alias polos/nama Ed tidak bocor.
      expect(
          echoLrclibTitleMatches(
              '\uFF25\uFF24\uFF0C\uFF11', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              '\uFF25\uFF4E\uFF44\uFF49\uFF4E\uFF47\u3000\uFF11',
              'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED\uFF0C\uFF11.\uFF15', 'Ending 1.5'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED\uFF0C\uFF11.\uFF15', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('Chapter \uFF12\uFF0E5a', 'Chapter 2.5'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'Chapter \uFF12\uFF0E5a', 'Chapter 2.5a'),
          isTrue);
      // Digit non-ASCII bernilai sama: Arabic-Indic,
      // Devanagari, superscript, circled, roman.
      expect(echoLrclibTitleMatches('ED \u0661', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u0662', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED \u0967', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u0968', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED \u00B9', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u00B2', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED \u2460', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2461', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED \u2161', 'Ending 2'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2161', 'Ending 1'), isFalse);
      // Spasi NBSP/U+3000 di tengah, zero-width/combining.
      expect(echoLrclibTitleMatches('ED\u00A01', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED\u30001', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('E\u200BD 1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED\u200B1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED\u0301 1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED\u0301 2', 'Ending 1'), isFalse);
      // Pemisah dash/slash/underscore/kolon + kurung:
      // diskriminasi nomor tetap, bukan pelonggaran.
      expect(echoLrclibTitleMatches('ED\u20131', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED\u20132', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED/1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED/2', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED_1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED_2', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED:1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED:2', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('[ED 1]', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('[ED 2]', 'Ending 1'), isFalse);
      // Alias polos + nama Ed tetap fail-closed/tidak ikut.
      expect(
          echoLrclibTitleMatches('\uFF25\uFF24\uFF0C', 'Ending'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              '\uFF25\uFF44\uFF0C\uFF11', 'Ending 1'),
          isFalse);
    });

    test('probe siklus56: digit Nd enumerasi pemisah kurung', () {
      // Review silang 55 jarum 2: fold digit generik-Nd
      // vs enumerasi skrip - probe skrip tak disebut,
      // spasi lain, pemisah lain, kurung lain,
      // format/bidi/tag di judul.
      // Sudah hijau dipin: Nd terdaftar + spasi unicode
      // + kolon fullwidth (fold ke kolon sempit).
      expect(echoLrclibTitleMatches('ED \u06F1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u06F2', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u09E7', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u0E51', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u{1D7CF}', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\u20071', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\u202F1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\u205F1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\u16801', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\uFF1A1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('(ED 1)', 'Ending 1'),
          isTrue);
      // Nd tak terdaftar di enumerasi siklus55.
      expect(
          echoLrclibTitleMatches('ED \u{104A1}', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u{104A2}', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u{1E951}', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u{11067}', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2474', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2475', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2469', 'Ending 10'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2469', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED 1\uFE0F\u20E3', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u4E00', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u4E8C', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u4E8C', 'Ending 2'),
          isTrue);
      // Pemisah lain antara alias dan digit.
      for (final sep in ['\u00B7', '\u2022', '~', '|', ';',
          '\u3001']) {
        expect(echoLrclibTitleMatches('ED${sep}1', 'Ending 1'),
            isTrue, reason: sep);
        expect(echoLrclibTitleMatches('ED${sep}2', 'Ending 1'),
            isFalse, reason: sep);
      }
      // Kurung lain utuh.
      expect(echoLrclibTitleMatches('\u3010ED 1\u3011',
          'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('\u3010ED 2\u3011',
          'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('\u300CED 1\u300D',
          'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('\u300CED 2\u300D',
          'Ending 1'), isFalse);
      // Format/bidi/tag/VS supplement di judul.
      expect(echoLrclibTitleMatches('E\u202ED 1', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED\u{E0100} 1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\u180B 1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\uFFF9 1', 'Ending 1'),
          isTrue);
      // Alias polos + nama Ed tetap fail-closed.
      expect(echoLrclibTitleMatches('ED\u00B7', 'Ending'),
          isFalse);
      expect(echoLrclibTitleMatches('Ed\u00B71', 'Ending 1'),
          isFalse);
    });

    test('probe siklus57: numeral non-Nd pemisah BOM', () {
      // Review silang 56 jarum 2: numeral non-Nd,
      // pemisah lain, kurung lain, BOM/soft hyphen/
      // tab/newline, alias tanpa pemisah, nol depan,
      // ED 1.0 diskriminasi. Keputusan tertulis:
      // huruf numeral polos (alpha/alef/ayb) tidak
      // di-fold (huruf biasa); dengan tanda numeral
      // Greek/Hebrew di-fold. ED 1.0 = Ending 1
      // (fraksi nol keputusan lama), != 10 / 1.5.
      // Kaktovik + counting rod + Aegean + Tamil ten.
      expect(echoLrclibTitleMatches('ED \u{1D2C1}', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D2C2}', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u{1D360}', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D361}', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u{10107}', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{10108}', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u0BF0', 'Ending 10'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u0BF0', 'Ending 1'),
          isFalse);
      // Greek/Hebrew dengan tanda numeral.
      expect(
          echoLrclibTitleMatches('ED \u03B1\u0374', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u03B2\u0374', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u05D0\u05F3', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u05D1\u05F3', 'Ending 1'),
          isFalse);
      // Pecahan diskriminasi, bukan nomor 1.
      expect(echoLrclibTitleMatches('ED \u00BD', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u00BD', 'Ending \u00BD'),
          isTrue);
      // Pemisah lain antara alias dan digit.
      for (final sep in ['\\', '+', '=', '>', "'", '"']) {
        expect(echoLrclibTitleMatches('ED${sep}1', 'Ending 1'),
            isTrue, reason: sep);
        expect(echoLrclibTitleMatches('ED${sep}2', 'Ending 1'),
            isFalse, reason: sep);
      }
      // Kurung lain utuh.
      for (final pair in [
        ['\u300A', '\u300B'],
        ['\u3008', '\u3009'],
        ['\u300E', '\u300F'],
        ['\u00AB', '\u00BB'],
        ['\u3014', '\u3015'],
        ['\uFF62', '\uFF63'],
      ]) {
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 1${pair[1]}', 'Ending 1'),
            isTrue,
            reason: pair[0]);
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 2${pair[1]}', 'Ending 1'),
            isFalse,
            reason: pair[0]);
      }
      // BOM + soft hyphen + tab/newline judul.
      expect(echoLrclibTitleMatches('\uFEFFED 1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('E\u00ADD 1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\t1', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\n1', 'Ending 1'),
          isTrue);
      // Alias tanpa pemisah + nol depan + 1.0.
      expect(echoLrclibTitleMatches('ED1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED2', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('End1', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED 01', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED 01', 'Ending 10'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 1.0', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED 1.0', 'Ending 10'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 1.0', 'Ending 1.5'),
          isFalse);
      // Alias polos + nama tetap fail-closed.
      expect(echoLrclibTitleMatches('ED\\', 'Ending'), isFalse);
      expect(echoLrclibTitleMatches('Ed\\1', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('Ed1', 'Ending 1'), isFalse);
    });

    test('probe siklus58: Armenian Roman pemisah kurung', () {
      // Review silang 57 jarum 2: Armenian numeral
      // bertanda (overline U+0305), Roman numeral,
      // superscript/subscript diskriminasi, pemisah
      // @/#/%/&/*, kurung ⦗⦘/⟨⟩, diskriminasi arah
      // balik Ending 01, ED 1.00, koma desimal
      // ED 1,0, sufiks ED 1a. Keputusan tertulis:
      // huruf Armenian polos tidak di-fold (huruf
      // biasa), bertanda overline membawa nilai.
      expect(
          echoLrclibTitleMatches('ED \u0561\u0305', 'Ending 1'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u0562\u0305', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u056A\u0305', 'Ending 10'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u056A\u0305', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u0531\u0305', 'Ending 1'),
          isTrue);
      // Roman numeral + superscript/subscript.
      expect(echoLrclibTitleMatches('ED \u2160', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2170', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2161', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u00B9', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2081', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u00B2', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2082', 'Ending 1'),
          isFalse);
      // Pemisah lain antara alias dan digit.
      for (final sep in ['@', '#', '%', '&', '*']) {
        expect(echoLrclibTitleMatches('ED${sep}1', 'Ending 1'),
            isTrue, reason: sep);
        expect(echoLrclibTitleMatches('ED${sep}2', 'Ending 1'),
            isFalse, reason: sep);
      }
      // Kurung lain utuh.
      for (final pair in [
        ['\u2997', '\u2998'],
        ['\u27E8', '\u27E9'],
      ]) {
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 1${pair[1]}', 'Ending 1'),
            isTrue,
            reason: pair[0]);
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 2${pair[1]}', 'Ending 1'),
            isFalse,
            reason: pair[0]);
      }
      // Diskriminasi arah balik + desimal + sufiks.
      expect(echoLrclibTitleMatches('Ending 01', 'ED 1'),
          isTrue);
      expect(echoLrclibTitleMatches('Ending 01', 'ED 10'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 1.00', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED 1.00', 'Ending 1.5'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 1,0', 'Ending 1'),
          isTrue);
      expect(echoLrclibTitleMatches('ED 1,0', 'Ending 10'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 1,5', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 1a', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 1a', 'Ending 1a'),
          isTrue);
      // Alias polos + nama tetap fail-closed.
      expect(echoLrclibTitleMatches('ED@', 'Ending'), isFalse);
      expect(echoLrclibTitleMatches('Ed@1', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED \u0561', 'Ending 1'),
          isFalse);
    });

    test('probe siklus58b: jarum59 Armenian majemuk Roman besar', () {
      // Sub-kasus jarum59 belum terprobe siklus58:
      // Armenian majemuk bertanda tiap huruf dijumlah
      // (10+1=11, bukan 101), nilai 9/20, Roman
      // besar L/C/D/M, pemisah ASCII sisa, kurung
      // sudut ganda/kurawal ganda utuh.
      expect(echoLrclibTitleMatches('ED \u0569\u0305', 'Ending 9'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u056B\u0305', 'Ending 20'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED \u056A\u0305\u0561\u0305', 'Ending 11'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED \u056A\u0305\u0561\u0305', 'Ending 101'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u216C', 'Ending 50'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u216D', 'Ending 100'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u216E', 'Ending 500'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u216F', 'Ending 1000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u217C', 'Ending 50'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u216C', 'Ending 1'),
          isFalse);
      for (final sep in ['\$', '^', '`', '?', '!', '<']) {
        expect(echoLrclibTitleMatches('ED${sep}1', 'Ending 1'),
            isTrue, reason: sep);
        expect(echoLrclibTitleMatches('ED${sep}2', 'Ending 1'),
            isFalse, reason: sep);
      }
      for (final pair in [
        ['\u27E6', '\u27E7'],
        ['\u2983', '\u2984'],
      ]) {
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 1${pair[1]}', 'Ending 1'),
            isTrue,
            reason: pair[0]);
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 2${pair[1]}', 'Ending 1'),
            isFalse,
            reason: pair[0]);
      }
      expect(echoLrclibTitleMatches('Ed\$1', 'Ending 1'), isFalse);
    });

    test('probe siklus66: Roman 2185-2188 kurung ED{1}', () {
      expect(echoLrclibTitleMatches('ED \u2185', 'Ending 6'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2185', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED \u2186', 'Ending 50'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2187', 'Ending 50000'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2188', 'Ending 100000'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2188', 'Ending 10000'), isFalse);
      for (final pair in [
        ['\u276C', '\u276D'],
        ['\u276E', '\u276F'],
        ['\u27EA', '\u27EB'],
        ['\u2987', '\u2988'],
      ]) {
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 1${pair[1]}', 'Ending 1'),
            isTrue,
            reason: pair[0]);
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 2${pair[1]}', 'Ending 1'),
            isFalse,
            reason: pair[0]);
      }
      expect(echoLrclibTitleMatches('ED{1}', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED{2}', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('Ending {1}', 'ED 1'), isTrue);
      expect(echoLrclibTitleMatches('Ed{1}', 'Ending 1'), isFalse);
    });

    test('probe siklus66 jarum66: Roman majemuk ED(01)', () {
      expect(echoLrclibTitleMatches('ED \u2180\u2180', 'Ending 2000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\u2180', 'Ending 1000'), isTrue);
      expect(echoLrclibTitleMatches('ED(01)', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED(1a)', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('((ED 1))', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('(ED 1', 'Ending 1'), isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u0561\u056A\u0305\u0561', 'Ending 111'),
          isFalse);
    });

    test('probe siklus65: Armenian parsial Roman arkais kurung ED(1)', () {
      // Sisa jujur siklus58: Armenian overline huruf
      // terakhir/pertama saja (parsial = fail-closed,
      // bukan nilai majemuk), Roman arkais
      // 1000/5000/10000 + reversed-C 100, kurung
      // superscript/subscript/ornamen utuh, nomor
      // berkurung ED(1)/ED[1]/Ending (1).
      expect(
          echoLrclibTitleMatches(
              'ED \u056A\u0561\u0305', 'Ending 11'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u056A\u0561\u0305', 'Ending 1'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u056A\u0305\u0561', 'Ending 11'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u056A\u0305\u0561', 'Ending 10'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2180', 'Ending 1000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2181', 'Ending 5000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2182', 'Ending 10000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2183', 'Ending 100'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2184', 'Ending 100'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2180', 'Ending 1'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2181', 'Ending 1000'),
          isFalse);
      for (final pair in [
        ['\u207D', '\u207E'],
        ['\u208D', '\u208E'],
        ['\u2768', '\u2769'],
        ['\u276A', '\u276B'],
        ['\u2985', '\u2986'],
      ]) {
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 1${pair[1]}', 'Ending 1'),
            isTrue,
            reason: pair[0]);
        expect(
            echoLrclibTitleMatches(
                '${pair[0]}ED 2${pair[1]}', 'Ending 1'),
            isFalse,
            reason: pair[0]);
      }
      expect(echoLrclibTitleMatches('ED(1)', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED(2)', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED[1]', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED[2]', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('Ending (1)', 'ED 1'), isTrue);
      expect(echoLrclibTitleMatches('Ending (2)', 'ED 1'), isFalse);
      expect(echoLrclibTitleMatches('Ed(1)', 'Ending 1'), isFalse);
    });

    test('probe siklus67 jarum67: campuran ASCII arkais', () {
      expect(echoLrclibTitleMatches('ED \u21801', 'Ending 10001'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u21801', 'Ending 1001'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u21801', 'Ending 1'), isFalse);
      expect(
          echoLrclibTitleMatches('ED \u21801', 'Ending 1000'), isFalse);
      expect(echoLrclibTitleMatches('ED 1\u2180', 'Ending 11000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED 1\u2180', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED\u21801', 'Ending 10001'),
          isTrue);
      expect(echoLrclibTitleMatches('ED\u21801', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED \u2160\u2180', 'Ending 1001'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2180\u2160', 'Ending 1001'),
          isTrue);
    });

    test('probe siklus67 jarum67: majemuk subtraktif tak valid', () {
      expect(echoLrclibTitleMatches('ED \u2160\u2164', 'Ending 4'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2160\u2164', 'Ending 6'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2160\u2169', 'Ending 9'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2160\u2169', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2169\u216C', 'Ending 40'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2169\u216D', 'Ending 90'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u216D\u216E', 'Ending 400'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u216D\u216F', 'Ending 900'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED \u2169\u2160\u2164', 'Ending 14'),
          isTrue);
      // Tak valid: fail-closed, bukan jumlah/subtraksi liar.
      expect(echoLrclibTitleMatches('ED \u2164\u2164', 'Ending 10'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2164\u2164', 'Ending 5'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u2160\u2160\u2160\u2160', 'Ending 4'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u216C\u216C', 'Ending 100'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2160\u216C', 'Ending 49'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2160\u216C', 'Ending 51'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2169\u216E', 'Ending 490'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2164\u2160\u2164', 'Ending 9'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2164\u2164', 'ED \u2164\u2164'),
          isTrue);
    });

    test('probe siklus67 jarum67: nilai besar kurung ED{01} ED{1a}', () {
      expect(
          echoLrclibTitleMatches('ED \u2187', 'Ending 5'), isFalse);
      expect(echoLrclibTitleMatches('ED \u2187', 'Ending'), isFalse);
      expect(echoLrclibTitleMatches('ED \u2188\u2188', 'Ending 200000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2187\u2188', 'Ending 150000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u21881', 'Ending 1000001'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u21881', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('((ED 1)', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('(ED 1))', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('([ED 1)]', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('((ED 1))', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED{01}', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED{01}', 'Ending 01'), isTrue);
      expect(echoLrclibTitleMatches('Ending {01}', 'ED 1'), isTrue);
      expect(echoLrclibTitleMatches('Ed{01}', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED{1a}', 'Ending 1'), isFalse);
      expect(echoLrclibTitleMatches('ED{1a}', 'ED 1a'), isTrue);
      expect(echoLrclibTitleMatches('ED{2a}', 'Ending 1'), isFalse);
    });
    test('probe siklus69 jarum69: vinculum Roman overline', () {
      // Vinculum (U+0305) mengalikan numeral Roman x1000:
      // V-overline = 5000, bukan 5; M-overline = 1000000.
      expect(echoLrclibTitleMatches('ED \u2164\u0305', 'Ending 5000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2164\u0305', 'Ending 5'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u216F\u0305', 'Ending 1000000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u216F\u0305', 'Ending 1000'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u2160\u0305\u2164\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2160\u2164\u0305', 'Ending 4'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u2160\u2164\u0305', 'Ending 4000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2164', 'Ending 5'), isTrue);
    });

    test('probe siklus70 jarum70: vinculum ganda U+033F', () {
      // Double overline (U+033F) = vinculum ganda x1000000:
      // V-double = 5000000, bukan 5 bukan 5000.
      expect(echoLrclibTitleMatches('ED \u2164\u033F', 'Ending 5000000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2164\u033F', 'Ending 5'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2164\u033F', 'Ending 5000'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u2160\u033F\u2164\u033F', 'Ending 4000000'),
          isTrue);
      // Campuran jenis overline fail-closed token khas.
      expect(
          echoLrclibTitleMatches(
              'ED \u2160\u0305\u2164\u033F', 'Ending 4000'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u2160\u0305\u2164\u033F', 'Ending 4000000'),
          isFalse);
      // Tumpuk dua U+0305 satu numeral bukan 5000 senyap.
      expect(echoLrclibTitleMatches('ED \u2164\u0305\u0305', 'Ending 5000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2164\u0305\u0305', 'Ending 5'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2164\u0305', 'Ending 5000'),
          isTrue);
    });

    test('probe siklus71 jarum71: vinculum Roman ASCII', () {
      // Notasi vinculum baku di huruf ASCII: V+U+0305=5000,
      // bukan 5 (mark dibuang); V+U+033F=5000000.
      expect(echoLrclibTitleMatches('ED V\u0305', 'Ending 5000'), isTrue);
      expect(echoLrclibTitleMatches('ED V\u0305', 'Ending 5'), isFalse);
      expect(echoLrclibTitleMatches('ED V\u033F', 'Ending 5000000'), isTrue);
      expect(echoLrclibTitleMatches('ED V\u033F', 'Ending 5000'), isFalse);
      expect(echoLrclibTitleMatches('ED I\u0305V\u0305', 'Ending 4000'),
          isTrue);
      // Campuran sebagian/jenis fail-closed, polos utuh.
      expect(echoLrclibTitleMatches('ED IV\u0305', 'Ending 4'), isFalse);
      expect(echoLrclibTitleMatches('ED IV\u0305', 'Ending 4000'), isFalse);
      expect(echoLrclibTitleMatches('ED I\u0305V\u033F', 'Ending 4000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED V', 'ED V'), isTrue);
    });

    test('probe siklus72 jarum72: vinculum Roman fullwidth', () {
      expect(echoLrclibTitleMatches('ED \uFF36\u0305', 'Ending 5000'), isTrue);
      expect(echoLrclibTitleMatches('ED \uFF36\u0305', 'Ending 5'), isFalse);
      expect(echoLrclibTitleMatches('ED \uFF36\u033F', 'Ending 5000000'), isTrue);
      expect(echoLrclibTitleMatches('ED \uFF29\u0305\uFF36\u0305', 'Ending 4000'), isTrue);
      expect(echoLrclibTitleMatches('ED \uFF29\uFF36\u0305', 'Ending 4000'), isFalse);
      expect(echoLrclibTitleMatches('ED \uFF29\uFF36\u0305', 'Ending 4'), isFalse);
    });

    test('probe siklus72-plum residual: vinculum bentuk huruf lain', () {
      // Pin jujur residual yang sudah tertutup: huruf kecil
      // ASCII bertanda, digit subscript/superscript polos.
      expect(echoLrclibTitleMatches('ED v\u0305', 'Ending 5000'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2085\u2080\u2080\u2080', 'Ending 5000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2075\u2070\u2070\u2070', 'Ending 5000'),
          isTrue);
      // Bentuk huruf Roman yang dilipat fold di bawah
      // (circled/mathematical) + vinculum: mark jangan
      // dibuang lalu huruf meminjam nilai polos 5.
      expect(echoLrclibTitleMatches('ED \u24CB\u0305', 'Ending 5000'), isTrue);
      expect(echoLrclibTitleMatches('ED \u24CB\u0305', 'Ending 5'), isFalse);
      expect(echoLrclibTitleMatches('ED \u24E5\u033F', 'Ending 5000000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D415}\u0305', 'Ending 5000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D415}\u0305', 'Ending 5'), isFalse);
      expect(echoLrclibTitleMatches('ED \u{1D685}\u033F', 'Ending 5000000'),
          isTrue);
      // Campuran skrip seragam dinilai satu run; sebagian
      // dan tak-kanonis tetap fail-closed.
      expect(echoLrclibTitleMatches('ED I\u0305\u24CB\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D408}\u0305V\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED I\u24CB\u0305', 'Ending 4000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED I\u24CB\u0305', 'Ending 4'), isFalse);
      expect(echoLrclibTitleMatches('ED \u24CB\u0305\u24CB\u0305', 'Ending 10000'),
          isFalse);
    });

    test('probe siklus74 jarum73: vinculum campuran ASCII+numeral Unicode', () {
      // Run bertanda campuran skrip dinilai satu run:
      // I+mark + numeral-V+mark = IV x1000, bukan konkatenasi.
      expect(echoLrclibTitleMatches('ED I\u0305\u2164\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2160\u0305V\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED I\u2164\u0305', 'Ending 4000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED I\u2164\u0305', 'Ending 4'),
          isFalse);
      // Joiner tak-terlihat di numeral Unicode sama akar
      // siklus73 huruf ASCII: mark jangan dibuang.
      expect(echoLrclibTitleMatches('ED \u2164\u200D\u0305', 'Ending 5000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2164\u200D\u0305', 'Ending 5'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u2160\u200D\u0305\u2164\u200C\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2164\uFEFF\u033F', 'Ending 5000000'),
          isTrue);
      // Pin: campuran polos tanpa mark tetap konkatenasi
      // fold siklus67, bukan dinilai kanonis diam-diam.
      expect(echoLrclibTitleMatches('ED I\u2164', 'Ending 4'), isFalse);
    });

    test('probe siklus76 jarum75: campuran skrip numeral+Roman bertanda', () {
      // Armenian/Greek/Hebrew/circled numeral bertanda
      // berdampingan Roman vinculum: jangan konkatenasi
      // digit fold (1 + 1000 jadi 11000) meminjam nomor.
      expect(echoLrclibTitleMatches('ED \u0531\u0305I\u0305', 'Ending 11000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED I\u0305\u0531\u0305', 'Ending 10001'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03B1\u0374I\u0305', 'Ending 11000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u05D0\u05F3I\u0305', 'Ending 11000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2460I\u0305', 'Ending 11000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u0531\u0305\u2160\u0305', 'Ending 11000'),
          isFalse);
      // Pin murni tetap: Armenian/Greek/Hebrew/circled
      // sendiri dan Roman vinculum sendiri tidak berubah.
      expect(echoLrclibTitleMatches('ED \u0531\u0305', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03B1\u0374', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u05D0\u05F3', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED I\u0305', 'Ending 1000'), isTrue);
    });

    test('probe siklus77 jarum76: parenthesized+Roman Unicode polos', () {
      // Parenthesized numeral (U+2474) keluarga sendiri:
      // berdampingan skrip/Roman lain jangan konkatenasi
      // digit fold meminjam nomor (1 + 1000 jadi 11000).
      expect(echoLrclibTitleMatches('ED \u2474I\u0305', 'Ending 11000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2474\u0531\u0305', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2474\u2460', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2474\u2160', 'Ending 11'),
          isFalse);
      // Roman Unicode polos tanpa mark berdampingan
      // numeral skrip lain juga campuran dua sistem.
      expect(echoLrclibTitleMatches('ED \u2460\u2160', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03B1\u0374\u2160', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u0531\u0305\u2160', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2460\u2164', 'Ending 15'),
          isFalse);
      // Pin murni tetap: parenthesized/circled/Roman
      // Unicode sendiri dan Roman ASCII polos campuran
      // lama tidak berubah.
      expect(echoLrclibTitleMatches('ED \u2474', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2460', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2160', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2474I', 'Ending 11'), isFalse);
    });

    test('probe siklus78 jarum77: dotted+double-circled numeral', () {
      // Dotted circled U+2488 (1) / double-circled U+24F5 (1)
      // membawa nilainya seperti circled/parenthesized; campuran
      // keluarga lain jangan konkatenasi digit meminjam nomor.
      expect(echoLrclibTitleMatches('ED \u2488', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u24F5', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2488\u2460', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u24F5\u2160', 'Ending 11'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2488\u24F5', 'Ending 11'),
          isFalse);
    });

    test('probe siklus79 jarum78: Greek/Hebrew rentang luar fold', () {
      // Greek kappa+U+0374 = 20, lambda = 30, iota = 10
      // (nilai numeral benar, bukan posisi alfabet);
      // majemuk tanda akhir ka+0374 = 21. Hebrew
      // kaf+U+05F3 = 20, majemuk kaf-alef = 21.
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03BB\u0374', 'Ending 30'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03B9\u0374', 'Ending 10'), isTrue);
      expect(
          echoLrclibTitleMatches('ED \u03BA\u03B1\u0374', 'Ending 21'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u05DB\u05F3', 'Ending 20'), isTrue);
      expect(
          echoLrclibTitleMatches('ED \u05DB\u05D0\u05F3', 'Ending 21'),
          isTrue);
      // Campuran keluarga lain fail-closed, jangan
      // konkatenasi digit meminjam nomor.
      expect(
          echoLrclibTitleMatches('ED \u03BA\u0374\u2460', 'Ending 201'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u05DB\u05F3\u2160', 'Ending 201'),
          isFalse);
      // Pin murni lama utuh.
      expect(echoLrclibTitleMatches('ED \u03B1\u0374', 'Ending 1'), isTrue);
      expect(echoLrclibTitleMatches('ED \u05D0\u05F3', 'Ending 1'), isTrue);
    });

    test('probe siklus80 jarum79: Greek kapital+digit ASCII campuran', () {
      // Greek kapital bertanda numeral membawa nilai sama
      // huruf kecil: Kappa=20, Lambda=30, majemuk KA=21,
      // stigma kapital=6, koppa kapital=90, sampi=900.
      expect(echoLrclibTitleMatches('ED \u039A\u0374', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED \u039B\u0374', 'Ending 30'), isTrue);
      expect(
          echoLrclibTitleMatches('ED \u039A\u0391\u0374', 'Ending 21'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u03DA\u0374', 'Ending 6'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03D8\u0374', 'Ending 90'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03E0\u0374', 'Ending 900'), isTrue);
      // Digit ASCII berdampingan numeral skrip jangan
      // konkatenasi digit fold meminjam nomor (20+2=202).
      expect(
          echoLrclibTitleMatches('ED \u03BA\u03742', 'Ending 202'), isFalse);
      expect(
          echoLrclibTitleMatches('ED 2\u03BA\u0374', 'Ending 220'), isFalse);
      expect(
          echoLrclibTitleMatches('ED \u05DB\u05F32', 'Ending 202'), isFalse);
      expect(echoLrclibTitleMatches('ED \u24602', 'Ending 12'), isFalse);
      // Pin murni lama utuh.
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED 20', 'Ending 20'), isTrue);
    });

    test('probe siklus81 jarum80: digit non-ASCII campuran skrip', () {
      // Digit fullwidth/Arabic-Indic berdampingan numeral
      // skrip jangan konkatenasi fold meminjam nomor.
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\uFF12', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \uFF12\u03BA\u0374', 'Ending 220'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u0662', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2460\uFF12', 'Ending 12'), isFalse);
      // Pin murni utuh.
      expect(echoLrclibTitleMatches('ED \uFF12\uFF10', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'), isTrue);
    });

    test('probe siklus82 jarum81: digit Devanagari/superscript campuran',
        () {
      // Digit Devanagari/superscript/subscript berdampingan
      // numeral skrip jangan konkatenasi fold meminjam nomor
      // (kappa=20 + 2 jadi 202), sama akar siklus81.
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u0968', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u0968\u03BA\u0374', 'Ending 220'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u00B2', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u2082', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2460\u0968', 'Ending 12'), isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u2461', 'Ending 202'),
          isFalse);
      // Pin murni utuh.
      expect(echoLrclibTitleMatches('ED \u0968\u0966', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED \u00B2\u2070', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'), isTrue);
    });

    test('probe siklus83 jarum82: digit Nd lain campuran skrip', () {
      // Blok Nd lain yang di-fold belakangan (Osmanya/Brahmi/
      // Adlam astral + Nko/Limbu/Vai BMP) berdampingan numeral
      // skrip jangan konkatenasi meminjam nomor (kappa=20 + 2
      // jadi 202), sama akar siklus80-82.
      expect(
          echoLrclibTitleMatches('ED \u03BA\u0374\u{104A2}', 'Ending 202'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u{104A2}\u03BA\u0374', 'Ending 220'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u03BA\u0374\u{11068}', 'Ending 202'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u03BA\u0374\u{1E952}', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u07C2', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u1948', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\uA622', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2460\u{104A2}', 'Ending 12'),
          isFalse);
      // Pin murni utuh: digit Nd lain murni tetap fold biasa.
      expect(echoLrclibTitleMatches('ED \u{104A2}\u{104A0}', 'Ending 20'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{11068}\u{11066}', 'Ending 20'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{1E952}\u{1E950}', 'Ending 20'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u07C2\u07C0', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED \u0DE8\u0DE6', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374\u0DE8', 'Ending 202'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'), isTrue);
    });

    test('probe siklus84 jarum83: Greek lower numeral sign U+0375', () {
      // U+0375 (aristera keraia) di depan huruf numeral
      // Greek = ribuan: 0375+alpha=1000, 0375+kappa=20000.
      // Belum di-fold: bentuk murni tidak dikenali, dan
      // campuran digit jangan konkatenasi meminjam nomor.
      expect(echoLrclibTitleMatches('ED \u0375\u03B1', 'Ending 1000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u0375\u03BA', 'Ending 20000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u0375\u03B12', 'Ending 10002'),
          isFalse);
      expect(echoLrclibTitleMatches('ED 2\u0375\u03B1', 'Ending 21000'),
          isFalse);
      // Roman ASCII polos berdampingan numeral skrip
      // jangan konkatenasi (I + kappa0374=20 jadi 120).
      expect(echoLrclibTitleMatches('ED I\u03BA\u0374', 'Ending 120'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374I', 'Ending 201'),
          isFalse);
      // Pin murni utuh.
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'), isTrue);
      expect(echoLrclibTitleMatches('ED 1', 'Ending 1'), isTrue);
      // Majemuk ribuan+ekor dijumlah satu fold; tanda
      // ganda rusak fail-closed.
      expect(
          echoLrclibTitleMatches(
              'ED \u0375\u03B1\u03B2\u0374', 'Ending 1002'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED \u0375\u03B1\u0374', 'Ending 1000'),
          isFalse);
    });

    test('probe siklus85 jarum84: Roman fullwidth polos berdampingan skrip',
        () {
      // Roman ASCII polos berdampingan numeral skrip
      // fail-closed siklus84 (I+kappa0374 bukan I20),
      // tapi ejaan fullwidth-nya lolos: fold fullwidth
      // belakangan mengubah Ｉ jadi I sesudah scan
      // campuran, jadi Ｉ+kappa0374 meminjam I20.
      // Samakan akar: fullwidth Roman polos = Roman
      // polos di scan campuran; murni fullwidth tetap
      // fold biasa (pin Ｉ2 == I2).
      expect(
          echoLrclibTitleMatches(
              'ED Ｉκʹ', 'ED Ｉ20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED κʹＩ', 'ED 20Ｉ'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED Ｉ͵α', 'ED Ｉ1000'),
          isFalse);
      // Pin murni utuh.
      expect(echoLrclibTitleMatches('ED Ｉ2', 'ED I2'),
          isTrue);
      expect(echoLrclibTitleMatches('ED κʹ', 'Ending 20'),
          isTrue);
      expect(echoLrclibTitleMatches('ED ͵α', 'Ending 1000'),
          isTrue);
    });

    test('probe siklus86 jarum85: Roman mathematical polos '
        'berdampingan skrip', () {
      // Roman fullwidth polos fail-closed siklus85, tapi
      // ejaan mathematical-nya lolos: fold mathematical
      // belakangan mengubah \u{1D408} jadi I sesudah scan
      // campuran, jadi \u{1D408}+kappa0374 meminjam
      // \u{1D408}20. Samakan akar: mathematical Roman
      // polos = Roman polos di scan campuran; murni
      // mathematical tetap fold biasa (pin \u{1D408}2).
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D408}\u03BA\u0374', 'ED \u{1D408}20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1D408}', 'ED 20\u{1D408}'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D408}\u0375\u03B1', 'ED \u{1D408}1000'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D422}\u03BA\u0374', 'ED \u{1D422}20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D5A8}\u03BA\u0374', 'ED \u{1D5A8}20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D678}\u03BA\u0374', 'ED \u{1D678}20'),
          isFalse);
      // Pin murni utuh.
      expect(echoLrclibTitleMatches('ED \u{1D408}2', 'ED I2'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D408}', 'ED I'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u0375\u03B1', 'Ending 1000'),
          isTrue);
    });

    test('probe siklus87 jarum86: Roman circled polos '
        'berdampingan skrip', () {
      // Roman mathematical polos fail-closed siklus86,
      // tapi ejaan circled-nya lolos: scan campuran
      // menilai circled-I sebagai numeral circled
      // (skrip), lalu normalisasi circled mengubahnya
      // jadi I sesudah scan, jadi circled-I+kappa0374
      // meminjam I20 (ASCII/mathematical/fullwidth
      // false). Samakan akar: circled Roman polos =
      // Roman polos di scan campuran; murni circled
      // tetap fold biasa (pin circled-I == I utuh).
      expect(
          echoLrclibTitleMatches(
              'ED \u24BE\u03BA\u0374', 'ED I20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u24BE', 'ED 20I'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u24BE\u0375\u03B1', 'ED I1000'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u24D8\u03BA\u0374', 'ED i20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u24CB\u03BA\u0374', 'ED V20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u24C2\u03BA\u0374', 'ED M20'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u24BE\u2461', 'ED I2'),
          isFalse);
      expect(echoLrclibTitleMatches('ED \u2461\u24BE', 'ED 2I'),
          isFalse);
      // Pin murni utuh.
      expect(echoLrclibTitleMatches('ED \u24BE', 'ED I'), isTrue);
      expect(
          echoLrclibTitleMatches('ED \u24BE\u24CB', 'ED IV'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'),
          isTrue);
    });

    test('probe siklus88 jarum87: digit mathematical '
        'berdampingan skrip', () {
      // Digit ASCII/fullwidth/Indic berdampingan numeral
      // skrip fail-closed siklus80-83, tapi digit
      // mathematical (bold/double/sans/mono) lolos:
      // fold mathematical mengubahnya jadi digit ASCII
      // sesudah scan campuran, jadi kappa0374+math-2
      // meminjam 202. Samakan akar: digit mathematical
      // = digit polos di scan campuran; murni tetap
      // fold biasa (pin math-2 == 2 utuh). Kandidat
      // circled non-Roman probe jujur konsisten ASCII
      // (A+kappa0374 == A20 true dua-duanya), bukan gap.
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1D7D0}', 'ED 202'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D7D0}\u03BA\u0374', 'ED 220'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1D7DA}', 'ED 202'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1D7E4}', 'ED 202'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1D7EE}', 'ED 202'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1D7F8}', 'ED 202'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u{1D7D0}\u2461', 'ED 22'),
          isFalse);
      // Pin murni utuh.
      expect(echoLrclibTitleMatches('ED \u{1D7D0}', 'ED 2'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D408}\u{1D7D0}', 'ED I2'),
          isTrue);
      expect(
          echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'),
          isTrue);
    });

    test('probe siklus89 jarum88: letterlike/parenthesized/'
        'squared murni fold', () {
      // Bentuk murni letterlike (ℂ/ℒ/ℳ/ℓ), parenthesized
      // (⒜/⒤) dan squared (🄰/🄸) belum fold: receiver
      // NFKC membacanya huruf ASCII yang sama seperti
      // circled/mathematical yang sudah fold, tapi judul
      // murninya false lawan ejaan ASCII. Fold murni
      // ketiganya; Roman dari keluarga ini (ℒ/ℳ/⒤/🄸)
      // berdampingan numeral skrip tetap fail-closed
      // seperti Roman circled/mathematical siklus86-87,
      // jangan meminjam I20/L20 sesudah fold.
      expect(echoLrclibTitleMatches('ED \u2102', 'ED C'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2112', 'ED L'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2133', 'ED M'), isTrue);
      expect(echoLrclibTitleMatches('ED \u2113', 'ED l'), isTrue);
      expect(echoLrclibTitleMatches('ED \u249C', 'ED a'), isTrue);
      expect(echoLrclibTitleMatches('ED \u24A4', 'ED i'), isTrue);
      expect(
          echoLrclibTitleMatches('ED \u{1F130}', 'ED A'), isTrue);
      expect(
          echoLrclibTitleMatches('ED \u{1F138}2', 'ED I2'), isTrue);
      // Campuran Roman keluarga ini + numeral skrip
      // fail-closed, bukan konkatenasi sesudah fold.
      expect(
          echoLrclibTitleMatches(
              'ED \u2112\u03BA\u0374', 'ED L20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u24A4\u03BA\u0374', 'ED i20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1F138}\u03BA\u0374', 'ED I20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1F138}', 'ED 20I'),
          isFalse);
      // Pin murni lama utuh.
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'),
          isTrue);
    });

    test('probe siklus90 jarum89: modifier/smallcap murni fold, '
        'negative-circled/squared-word tidak', () {
      // Modifier/smallcap yang NFKC-nya huruf ASCII tunggal
      // (ᴬ U+1D2C, ʰ U+02B0, ˣ U+02E3, ᵛ U+1D5B, ꟲ U+A7F2)
      // belum fold: receiver NFKC membacanya sama seperti
      // letterlike/circled siklus89, judul murninya false.
      // Roman keluarga ini (ᴰ/ᴵ/ᴸ/ᴹ/ˣ/ˡ/ᵛ/ꟲ) berdampingan
      // numeral skrip fail-closed, jangan meminjam I20.
      // Negative-circled (U+1F150) dan squared-word
      // (U+1F191 CL) NFKC tidak terurai huruf ASCII:
      // tetap false, jangan dipinjamkan.
      expect(echoLrclibTitleMatches('ED \u{1D2C}', 'ED A'), isTrue);
      expect(echoLrclibTitleMatches('ED \u02B0', 'ED h'), isTrue);
      expect(echoLrclibTitleMatches('ED \u02E3', 'ED x'), isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D5B}2', 'ED v2'), isTrue);
      expect(echoLrclibTitleMatches('ED \u{1D35}2', 'ED I2'), isTrue);
      expect(echoLrclibTitleMatches('ED \uA7F2', 'ED C'), isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D35}\u03BA\u0374', 'ED I20'),
          isFalse);
      expect(
          echoLrclibTitleMatches(
              'ED \u03BA\u0374\u{1D35}', 'ED 20I'),
          isFalse);
      expect(
          echoLrclibTitleMatches('ED \u{1F150}', 'ED A'), isFalse);
      expect(
          echoLrclibTitleMatches('ED \u{1F191}', 'ED CL'), isFalse);
      expect(echoLrclibTitleMatches('ED \u03BA\u0374', 'Ending 20'),
          isTrue);
    });

    test('probe siklus75 jarum74: vinculum campuran skrip+arkais', () {
      // Fullwidth/circled/mathematical + numeral Unicode
      // bertanda dinilai satu run IV x1000, bukan konkatenasi.
      expect(echoLrclibTitleMatches('ED \uFF29\u0305\u2164\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2160\u0305\uFF36\u0305', 'Ending 4000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u24BE\u0305\u2164\u0305', 'Ending 4000'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED \u{1D408}\u0305\u2164\u0305', 'Ending 4000'),
          isTrue);
      // Arkais campuran ASCII bertanda aditif satu run:
      // I + 2180(1000) = 1001 x1000; V + 2181(5000) x1000.
      expect(echoLrclibTitleMatches('ED I\u0305\u2180\u0305', 'Ending 1001000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED V\u0305\u2181\u0305', 'Ending 5005000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED \u2180\u200D\u0305', 'Ending 1000000'),
          isTrue);
      // Sebagian bertanda fail-closed, bukan pinjam polos.
      expect(echoLrclibTitleMatches('ED \uFF29\u2164\u0305', 'Ending 4000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED I\u2180\u0305', 'Ending 1001000'),
          isFalse);
      // Pin polos tanpa mark tetap konkatenasi siklus67.
      expect(echoLrclibTitleMatches('ED I\u2180', 'Ending 1001'), isFalse);
    });

    test('probe siklus73 jarum72: vinculum joiner tak-terlihat', () {
      // ZWJ/ZWNJ/ZWSP antara huruf dan mark vinculum:
      // mark jangan dibuang lalu huruf meminjam nilai polos.
      expect(echoLrclibTitleMatches('ED V\u200D\u0305', 'Ending 5000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED V\u200D\u0305', 'Ending 5'),
          isFalse);
      expect(echoLrclibTitleMatches('ED V\u200C\u033F', 'Ending 5000000'),
          isTrue);
      expect(echoLrclibTitleMatches('ED V\u200B\u0305', 'Ending 5000'),
          isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED I\u200D\u0305V\u200D\u0305', 'Ending 4000'),
          isTrue);
      // Sebagian tetap fail-closed walau ada joiner.
      expect(echoLrclibTitleMatches('ED I\u200DV\u0305', 'Ending 4000'),
          isFalse);
      expect(echoLrclibTitleMatches('ED I\u200DV\u0305', 'Ending 4'),
          isFalse);
      // Pin: joiner tanpa mark polos utuh; batas kanonis
      // MMM ganda tidak overflow int64.
      expect(echoLrclibTitleMatches('ED V\u200D', 'ED V'), isTrue);
      expect(
          echoLrclibTitleMatches(
              'ED M\u033FM\u033FM\u033F', 'Ending 3000000000'),
          isTrue);
    });

  });
}
