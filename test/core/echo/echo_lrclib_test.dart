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
}
