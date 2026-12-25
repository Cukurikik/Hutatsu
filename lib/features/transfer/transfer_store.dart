import 'dart:async';
import 'dart:convert';

import 'package:hive/hive.dart';

import '../../core/hive/hive_key.dart';
import '../../core/network/public_https_url.dart';
import '../../core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'transfer_payload.dart';
import 'transfer_protocol.dart';

/// Hive adapter for transfer: profile-filtered snapshots out, atomic
/// plan commits in.
///
/// Commit protocol (stage → snapshot → writes → mark applied):
/// 1. If the transfer id is already marked applied, return without
///    touching anything (ack-lost retries are idempotent).
/// 2. Snapshot the previous value (or absence) of every key the plan
///    will write into a journal box. If the snapshot cannot be
///    written, the commit does not start.
/// 3. Apply writes one by one. Any failure rolls every touched key
///    back to the snapshot, so the store is wholly before or wholly
///    after — never a mixture.
/// 4. Mark the transfer id applied and clear the journal entry.
/// A crash between 2 and 4 leaves the journal entry behind;
/// [recoverPending] at next use rolls it back to the snapshot and
/// reports the recovered id, so the user can simply run the transfer
/// again with a fresh QR code.
class TransferHiveStore {
  TransferHiveStore({
    this.journalBoxName = 'transfer_journal',
    void Function(int step)? faultInjector,
  }) : _faultInjector = faultInjector;

  final String journalBoxName;

  /// Test seam: throws at a chosen write step to prove rollback.
  final void Function(int step)? _faultInjector;

  static const List<String> _libraryBoxes = [
    'my_list',
    'watch_history',
    'read_history',
    'read_positions',
    'list_status',
  ];

  /// The already-open box for [name] whatever type it was opened
  /// with (same problem SettingsBackup solves), or null if closed.
  dynamic _openBox(String name) {
    if (!Hive.isBoxOpen(name)) return null;
    try {
      return Hive.box<Map>(name);
    } catch (_) {
      // Not a Box<Map>; try the other shapes below.
    }
    try {
      return Hive.box<String>(name);
    } catch (_) {
      // Not a Box<String> either.
    }
    try {
      return Hive.box<Object?>(name);
    } catch (_) {
      // Not a Box<Object?> either.
    }
    try {
      return Hive.box<Object>(name);
    } catch (_) {
      // Not a Box<Object> either.
    }
    try {
      return Hive.box(name);
    } catch (_) {
      // Foreign-typed box: fail closed, never reopen or mutate it.
      return null;
    }
  }

  // Siklus246: box target hanya sah sebagai Box<Map>/
  // Box<dynamic>/Box<Object?>/Box<Object> (nilai Map/List).
  // Box asing (int/bool/List) dulu bocor HiveError mentah
  // dari openBox ulang di snapshot commit/rollback, dan
  // Box<String> lolos _openBox lalu put throw tipe mentah.
  // Asing/bertipelain fail-closed TransferException
  // commit_failed zero-write box utuh tanpa reopen.
  Future<dynamic> _boxForWrite(String name) async {
    if (!Hive.isBoxOpen(name)) return Hive.openBox(name);
    for (final open in <dynamic Function()>[
      () => Hive.box<Map>(name),
      () => Hive.box<dynamic>(name),
      () => Hive.box<Object?>(name),
      () => Hive.box<Object>(name),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    throw const TransferException(
      'commit_failed',
      'The transfer could not be saved. Nothing was changed.',
    );
  }

  /// True only when [name] is open exactly as a `Box<String>`.
  bool _isStringBox(String name) {
    if (!Hive.isBoxOpen(name)) return false;
    try {
      Hive.box<String>(name);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// True only when [name] is open exactly as a `Box<Map>`.
  bool _isMapBox(String name) {
    if (!Hive.isBoxOpen(name)) return false;
    try {
      Hive.box<Map>(name);
      return true;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> _rowMap(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  /// A bucket id that may own scoped keys: the default profile,
  /// the guest bucket, or a strictly valid profile id. Anything
  /// else (e.g. containing `::`) prefix-collides with another
  /// profile's bucket and owns nothing.
  bool _validBucket(String profileId) =>
      profileId == kDefaultProfileId ||
      profileId == kGuestProfileId ||
      isValidProfileId(profileId);

  /// Rows of [box] owned by [profileId], identity-bearing only.
  /// Metadata rows (pending-sync markers, seed flags) have no
  /// source/id identity and never travel.
  List<Map<String, dynamic>> _ownedRows(
    String boxName,
    String profileId,
    String idField,
  ) {
    if (!_validBucket(profileId)) return const [];
    final box = _openBox(boxName);
    if (box == null) return const [];
    final out = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      if (key is! String ||
          !profileOwnsKey(key, ProfileId(profileId))) {
        continue;
      }
      // Siklus257: baris non-Map di box dynamic bawah
      // kunci identitas persis source::id dulu terlewat
      // per baris diam-diam (junk-row) sehingga ekspor
      // tampak lengkap padahal baris rusak hilang.
      // Fail-closed yang sama seperti box String248;
      // kunci metadata tanpa :: dan baris Map sah
      // tidak disentuh.
      final rawValue = box.get(key);
      if (rawValue is! Map) {
        final scopePrefix = profileId == kDefaultProfileId
            ? ''
            : profileScopePrefix(ProfileId(profileId));
        final remainder = key.substring(scopePrefix.length);
        final segments = remainder.split('::');
        // Siklus260: baris non-Map bawah kunci hashed
        // h:<md5> (hiveKey identitas panjang) juga
        // junk-row yang dulu terlewat karena tanpa ::;
        // metadata tanpa :: tetap tidak disentuh.
        // Siklus261: excess-segmen s::a::b (id mengandung
        // ::, bentuk Map sah tereksport) juga junk-row;
        // syarat segments>=2 semua non-empty.
        // Siklus264: segmen-kosong s:: / ::1 / s::::b
        // juga kunci identitas rusak (segmen kosong tak
        // pernah source/id sah), syarat non-empty
        // dicabut hanya dua cabang junk _ownedRows;
        // metadata tanpa :: tetap tidak disentuh.
        // Siklus274: junk _ownedRows bawah namespace
        // identitas h: bentuk non-md5 (h:xyz) dan
        // bookmark: juga junk-row yang dulu terlewat
        // karena regex md5 persis; produsen library
        // hanya source::id + h:<md5>, bookmark:
        // hanya produsen read_positions, metadata
        // tanpa prefix utuh.
        if (segments.length >= 2 ||
            remainder.startsWith('h:') ||
            remainder.startsWith('bookmark:')) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        continue;
      }
      final row = _rowMap(rawValue);
      final source = row['sourceId'];
      final id = row[idField];
      if (source is! String || source.isEmpty || id is! String || id.isEmpty) {
        // Siklus262: baris Map bawah kunci identitas
        // persis source::id / hashed h:<md5> dengan
        // sourceId/id hilang/non-String/kosong dulu
        // terlewat diam-diam sehingga ekspor tampak
        // lengkap padahal baris rusak hilang.
        // Fail-closed yang sama seperti junk-row261;
        // metadata Map tanpa :: tidak disentuh.
        // Siklus263: excess-segmen s::a::b juga
        // identitas (Map sah id mengandung ::),
        // syarat segments>=2 semua non-empty.
        final scopePrefix = profileId == kDefaultProfileId
            ? ''
            : profileScopePrefix(ProfileId(profileId));
        final remainder = key.substring(scopePrefix.length);
        final segments = remainder.split('::');
        // Siklus264: segmen-kosong s:: / ::1 / s::::b
        // juga kunci identitas rusak (segmen kosong tak
        // pernah source/id sah), syarat non-empty
        // dicabut hanya dua cabang junk _ownedRows;
        // metadata tanpa :: tetap tidak disentuh.
        // Siklus274: junk _ownedRows bawah namespace
        // identitas h: bentuk non-md5 (h:xyz) dan
        // bookmark: juga junk-row yang dulu terlewat
        // karena regex md5 persis; produsen library
        // hanya source::id + h:<md5>, bookmark:
        // hanya produsen read_positions, metadata
        // tanpa prefix utuh.
        if (segments.length >= 2 ||
            remainder.startsWith('h:') ||
            remainder.startsWith('bookmark:')) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        continue;
      }
      // Prefix ownership alone collides: `p:a::` is a prefix of
      // profile `a::b`'s keys. A row belongs to this bucket only
      // when its key remainder is exactly its own identity key
      // (or a legacy remainder without the `::` separator).
      final prefix = profileId == kDefaultProfileId
          ? ''
          : profileScopePrefix(ProfileId(profileId));
      final remainder = key.substring(prefix.length);
      final identity = '$source::$id';
      if (remainder != identity &&
          remainder != hiveKey(identity) &&
          remainder.contains('::')) {
        // Siklus268: baris Map identitas sah bawah
        // kunci bucket default segmen-kosong
        // (s::::b / s::c::) juga kunci identitas
        // rusak dan dulu terlewat diam-diam di
        // continue mismatch ini; bucket default
        // tak ambigu (orphan bucket berawalan p:),
        // fail-closed yang sama. Mismatch semua
        // non-kosong + non-default orphan tidak
        // disentuh.
        if (profileId == kDefaultProfileId &&
            remainder.split('::').any((segment) => segment.isEmpty)) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        continue;
      }
      // Siklus276: Map identitas sah bucket
      // non-default bawah remainder namespace
      // profil p: tanpa :: (p:a::p:xyz) dulu ikut
      // tereksport, padahal p: namespace scope
      // profil lain/orphan: bucket default
      // menahannya lewat profileOwnsKey dan
      // _ownedKeyed menahan legacyKey p: persis
      // sama. Tahan tanpa throw (orphan ambigu),
      // legacy tanpa prefix + baris sah utuh.
      if (remainder.startsWith('p:')) continue;
      // Siklus275: Map identitas sah bawah namespace
      // h: non-md5 / bookmark: dulu ikut tereksport
      // (remainder tanpa :: lolos mismatch di atas),
      // padahal produsen library hanya source::id +
      // h:<md5> dan bookmark: hanya read_positions;
      // junk bentuk sama fail-closed274. Legacy tanpa
      // prefix + h:<md5> sah tidak disentuh.
      if (remainder.startsWith('bookmark:') ||
          (remainder.startsWith('h:') &&
              !RegExp(r'^h:[0-9a-f]{32}$').hasMatch(remainder))) {
        throw const TransferException(
          'damaged',
          'Some data on this device could not be read. '
          'Nothing was changed; start the transfer again.',
        );
      }
      // Siklus278: baris identitas watch_history/
      // read_history dengan field numerik hadir
      // tapi junk (positionMs/durationMs/
      // updatedAt + pos/total/updatedMs
      // non-int/negatif/pecahan, episodeNumber/
      // chapterNumber non-num/negatif) dulu
      // tereksport lalu dibersihkan diam-diam
      // di payload (field dibuang/di-clamp 0)
      // sehingga riwayat rusak berpindah tampak
      // sah; produsen watch_history/read_history
      // hanya menulis int >= 0 + num >= 0.
      // Fail-closed yang sama seperti
      // read_positions siklus277; baris sah +
      // metadata tanpa field numerik utuh.
      // Siklus279: my_list count/stamp/tracker-id/
      // bool hadir non-null tapi junk juga fail-
      // closed yang sama (produsen MediaItem.toJson
      // hanya int/bool/null; payload clean clamp/
      // drop diam-diam). score/releaseYear merge
      // cloud ambigu tidak dinilai; null/absen utuh.
      // Siklus285: my_list count/tracker id di atas
      // max spec payload (subCount/dubCount 100000,
      // malId/anilistId/tmdbId 2147483647) dulu
      // tereksport lalu di-clamp diam-diam di
      // payload; fail-closed yang sama, nilai persis
      // max/null/absen utuh. score/releaseYear
      // ambigu tidak dinilai.
      bool junkMyIntMax(String field, int min, int max) =>
          row.containsKey(field) &&
          row[field] != null &&
          !(row[field] is int &&
              (row[field] as int) >= min &&
              (row[field] as int) <= max);
      bool junkMyBool(String field) =>
          row.containsKey(field) &&
          row[field] != null &&
          row[field] is! bool;
      // Siklus280: my_list field String/List hadir
      // non-null tapi junk juga fail-closed yang
      // sama (produsen MediaItem.toJson hanya
      // String/null + genres List<String>; payload
      // clean drop diam-diam). score/releaseYear
      // merge cloud ambigu tidak dinilai;
      // null/absen utuh.
      // Siklus288: genres item di atas maxLength
      // spec payload stringList 64 juga fail-closed
      // yang sama (payload clean buang item
      // diam-diam); persis 64/null/absen utuh.
      // Siklus296: genres di atas 32 item juga
      // fail-closed yang sama (payload clean
      // stringList take(32) potong diam-diam);
      // persis 32/null/absen utuh.
      bool junkMyGenres() =>
          row.containsKey('genres') &&
          row['genres'] != null &&
          !(row['genres'] is List &&
              (row['genres'] as List).length <= 32 &&
              (row['genres'] as List)
                  .every((e) => e is String && e.length <= 64));
      // Siklus288: field shortStr spec payload
      // maxLength 64 over-length dulu tereksport
      // lalu dibuang diam-diam payload clean;
      // fail-closed yang sama, persis 64/null/
      // absen utuh. savedFrom ambigu tidak dinilai.
      bool junkShort(String field) =>
          row.containsKey(field) &&
          row[field] != null &&
          !(row[field] is String &&
              (row[field] as String).length <= 64);
      // Siklus295: my_list savedFrom String di
      // atas 100 char juga fail-closed yang sama
      // (produsen share_link maxSavedFromLength
      // 100, payload _shortStr max64 buang
      // diam-diam); 65-100 ambigu bertahan
      // residual, persis 100/null/absen utuh.
      bool junkSavedFrom() =>
          row.containsKey('savedFrom') &&
          row['savedFrom'] != null &&
          !(row['savedFrom'] is String &&
              (row['savedFrom'] as String).length <= 100);
      // Siklus289: field titleStr spec payload
      // maxLength 512 over-length dulu tereksport
      // lalu dibuang diam-diam payload clean;
      // fail-closed yang sama, persis 512/null/
      // absen utuh. savedFrom/score/releaseYear
      // ambigu + id/url tidak dinilai.
      bool junkTitle(String field) =>
          row.containsKey(field) &&
          row[field] != null &&
          !(row[field] is String &&
              (row[field] as String).length <= 512);
      // Siklus290: field url/imageUrl spec payload
      // maxLength 4096 over-length dulu tereksport
      // lalu dibuang diam-diam payload clean;
      // fail-closed yang sama, persis 4096/null/
      // absen utuh. Format URL tidak dinilai.
      bool junkUrl(String field) =>
          row.containsKey(field) &&
          row[field] != null &&
          !(row[field] is String &&
              (row[field] as String).length <= 4096);
      // Siklus309: field url non-gambar (url/showUrl/
      // episodeUrl/chapterUrl) berskema eksplisit bukan
      // http/https/zm + protocol-relative dulu tereksport
      // lalu dibuang diam-diam payload clean _safeUrl;
      // fail-closed yang sama. http/https/zm/relatif/
      // null/absen utuh, host/port/userinfo residual.
      bool junkPlainUrl(String field) {
        if (junkUrl(field)) return true;
        final v = row[field];
        if (v is! String) return false;
        // Siklus315: url kosong juga dibuang diam-diam
        // _safeUrl isEmpty; fail-closed yang sama.
        if (v.isEmpty) return true;
        // Siklus314: whitespace/control di mana pun +
        // awalan backslash ganda juga dibuang diam-diam
        // _safeUrl; fail-closed yang sama, cermin
        // junkHttpImage. Publik/zm/relatif polos utuh.
        if (v.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) {
          return true;
        }
        // Siklus320: backslash tunggal/campuran
        // (https:\\host, https:/\host, \/host,
        // \host, path \) dulu tereksport snapshot
        // tanpa penolakan; otoritas ambigu antar-
        // stack, fail-closed yang sama cermin
        // junkHttpImage. https/zm/relatif polos utuh.
        if (v.contains(r'\')) return true;
        if (v.startsWith('//')) return true;
        final scheme =
            RegExp(r'^([a-z][a-z0-9+.-]*):').firstMatch(v.toLowerCase());
        if (scheme == null) return false;
        final name = scheme.group(1);
        if (name != 'http' && name != 'https' && name != 'zm') {
          return true;
        }
        // Siklus310: http/https ber-userinfo + port
        // nonstandar juga dibuang diam-diam _safeUrl;
        // fail-closed yang sama. https:443/http:80/
        // polos/zm/relatif utuh, host internal residual.
        // Siklus315: zm ber-userinfo + skema eksplisit
        // uri tak terparse juga dibuang diam-diam
        // _safeUrl (userInfo dicek sebelum skema, uri
        // null ditolak); fail-closed yang sama.
        // zm polos/publik/relatif utuh.
        if (name == 'zm') {
          final zmUri = Uri.tryParse(v);
          if (zmUri == null || zmUri.userInfo.isNotEmpty) {
            return true;
          }
          // Siklus325: zm otoritas kosong/userinfo
          // kosong (zm:// zm:///x zm://@title/3)
          // plain dulu tereksport tanpa penolakan
          // (probe basis324 threw=false); otoritas
          // non-kanonis ambigu antar-stack,
          // fail-closed sama. zm://title/3 utuh.
          // Siklus326: zm tanpa // (zm:title/3
          // zm:/title/3) plain dulu tereksport tanpa
          // penolakan (probe basis325 threw=false);
          // otoritas absen non-kanonis ambigu
          // antar-stack, url zm sah hanya
          // zm://title/N, fail-closed sama.
          // Siklus327: zm otoritas non-kanonis
          // (title:443 title: 127.0.0.1 localhost
          // .title ti_tle %74itle [::1] title.
          // ti.tle) plain dulu tereksport tanpa
          // penolakan (probe basis326 threw=false);
          // otoritas zm sah hanya label kind
          // tunggal, fail-closed sama.
          // zm://title/3+zm://anime/mal:1 utuh.
          final zmAuthority = RegExp(r'^zm://([^/?#]*)',
                  caseSensitive: false)
              .firstMatch(v)
              ?.group(1);
          if (zmAuthority == null ||
              !RegExp(r'^[a-z][a-z0-9-]*$',
                      caseSensitive: false)
                  .hasMatch(zmAuthority) ||
              zmAuthority.toLowerCase() == 'localhost') {
            return true;
          }
          // Siklus328: zm path/id non-kanonis (id
          // absen/kosong, segmen kosong/dot,
          // query/fragment, persen, trailing slash)
          // plain dulu tereksport tanpa penolakan
          // (probe basis327 threw=false); zm sah
          // hanya zm://<kind>/<id>[/segmen...] tanpa
          // bentuk ambigu antar-stack, fail-closed
          // sama. zm://title/3+zm://anime/mal:1+
          // zm://anime/mal:1/ep/2 utuh.
          final zmRest = v.substring(
              v.toLowerCase().indexOf('://') + 3 + zmAuthority.length);
          if (!RegExp(r'^/[^/?#%]+(/[^/?#%]+)*$')
              .hasMatch(zmRest)) {
            return true;
          }
          if (zmRest
              .split('/')
              .any((seg) => seg == '.' || seg == '..')) {
            return true;
          }
          // Siklus329: zm kind ZKind (anime/movie/tv/
          // manga/novel) ep non-kanonis (ep/abc ep/0
          // ep/-1 ep/01 ep/+1 ep/1.5 ep tanpa n
          // ep/2/extra segmen bukan ep) plain dulu
          // tereksport tanpa penolakan (probe basis328
          // threw=false); zm ZKind sah hanya /<id>
          // atau /<id>/ep/<n positif kanonis> cermin
          // ZmodeIds.parseEpisode, fail-closed sama.
          // zm://anime/mal:1+zm://anime/mal:1/ep/2+
          // zm://title/3 generik utuh.
          // Siklus330: zm kind generik segmen
          // non-kanonis (title/3/ep/abc ep/0 ep/01
          // ep tanpa n ep/2/extra xyz/2 foo/bar/baz
          // title/3/extra) plain dulu tereksport
          // tanpa penolakan (probe basis329
          // threw=false); aturan bentuk yang sama
          // semua kind zm, hanya /<id> atau
          // /<id>/ep/<n positif kanonis>, fail-closed
          // sama. zm://title/3+zm://title/3/ep/2+
          // zm://anime/mal:1/ep/2 utuh; whitelist
          // kind penuh residual.
          final zmSegs = zmRest.split('/').sublist(1);
          if (zmSegs.length > 1 &&
              !(zmSegs.length == 3 &&
                  zmSegs[1] == 'ep' &&
                  RegExp(r'^[1-9][0-9]*$').hasMatch(zmSegs[2]))) {
            return true;
          }
          // Siklus331: zm skema/kind case non-kanonis
          // (ZM:// zm://ANIME zm://Anime) + id kind
          // ZKind bukan (mal|al|tmdb):<positif kanonis>
          // (MAL:1 mal:abc mal:0 mal:01 mal:-1
          // al:xyz tmdb:0 anime/123 anime/foo:1)
          // plain dulu tereksport tanpa penolakan
          // (probe basis330 threw=false); parseShow
          // ZmodeIds case-sensitive, showUrl hanya
          // zm://<kind lowercase>/<mal|al|tmdb:n>,
          // fail-closed sama. zm://title/3 generik +
          // zm://anime/mal:1/ep/2 utuh; whitelist
          // kind penuh residual.
          if (!v.startsWith('zm://') ||
              zmAuthority != zmAuthority.toLowerCase()) {
            return true;
          }
          if (const {'anime', 'movie', 'tv', 'manga', 'novel'}
                  .contains(zmAuthority) &&
              !RegExp(r'^(mal|al|tmdb):[1-9][0-9]*$')
                  .hasMatch(zmSegs[0])) {
            return true;
          }
          // Siklus332: zm kind generik ber-id tracker
          // (title/mal:1 foo/al:2 bar/tmdb:3
          // title/MAL:1 mal:abc mal:0 mal:01
          // al:xyz tmdb:0 mal:) plain dulu
          // tereksport tanpa penolakan (probe
          // basis331 threw=false); id
          // (mal|al|tmdb): namespace identitas
          // ZCanonical hanya sah kind ZKind,
          // parseShow kind generik null dan
          // showUrl tak pernah generik,
          // fail-closed sama. zm://title/3 +
          // title/mal1 + title/xmal:1 generik +
          // zm://anime/mal:1 utuh; whitelist
          // kind penuh residual.
          if (!const {'anime', 'movie', 'tv', 'manga', 'novel'}
                  .contains(zmAuthority) &&
              RegExp(r'^(mal|al|tmdb):', caseSensitive: false)
                  .hasMatch(zmSegs[0])) {
            return true;
          }
          // Siklus333: zm ZKind id tracker di atas
          // 2147483647 (mal:2147483648
          // mal:9223372036854775808 al:9999999999
          // tmdb:2147483648) + ep overflow int64
          // (ep/9223372036854775808) plain dulu
          // tereksport tanpa penolakan (probe
          // basis332 threw=false); spec payload
          // trackerId maks 2147483647 siklus285/286,
          // parseEpisode int.tryParse ep overflow
          // null, fail-closed sama.
          // zm://anime/mal:2147483647 +
          // ep/9223372036854775807 + title/3 utuh;
          // whitelist kind penuh residual.
          if (const {'anime', 'movie', 'tv', 'manga', 'novel'}
              .contains(zmAuthority)) {
            final zmTrackerN =
                int.tryParse(zmSegs[0].split(':').last);
            if (zmTrackerN == null || zmTrackerN > 2147483647) {
              return true;
            }
          }
          if (zmSegs.length == 3 &&
              int.tryParse(zmSegs[2]) == null) {
            return true;
          }
          // Siklus334: zm kind generik id numerik
          // non-kanonis (title/0 title/00 title/01
          // title/-1 title/+1 title/1.5
          // title/9223372036854775808 foo/0/ep/2)
          // plain dulu tereksport tanpa penolakan
          // (probe basis333 threw=false); id
          // numerik sah hanya positif kanonis
          // int64 cermin ep/tracker, fail-closed
          // sama. title/3 + title/9223372036854775807
          // + title/abc + title/xmal:1 generik +
          // anime/mal:1/ep/2 utuh; whitelist kind
          // penuh residual.
          if (!const {'anime', 'movie', 'tv', 'manga', 'novel'}
                  .contains(zmAuthority) &&
              RegExp(r'^[+-]?[0-9]+(\.[0-9]+)?$')
                  .hasMatch(zmSegs[0]) &&
              !(RegExp(r'^[1-9][0-9]*$').hasMatch(zmSegs[0]) &&
                  int.tryParse(zmSegs[0]) != null)) {
            return true;
          }
          // Siklus335: zm kind label hyphen tepi/
          // ganda non-kanonis (title- title--x a-
          // xn--title my--title/ep/2) plain dulu
          // tereksport tanpa penolakan (probe
          // basis334 threw=false 5/5); label kind
          // sah hyphen tunggal di tengah saja,
          // fail-closed sama. title/3 + my-title/3
          // + title-2/3 + anime/mal:1/ep/2 utuh;
          // whitelist kind penuh residual.
          if (zmAuthority.endsWith('-') ||
              zmAuthority.contains('--')) {
            return true;
          }
          // Siklus336: zm kind label >63 oktet
          // non-kanonis (a*64 a*100
          // title-+x*60/ep/2) plain dulu
          // tereksport tanpa penolakan (probe
          // basis335 threw=false 3/3); label
          // kind sah maks 63 oktet, fail-closed
          // sama. a*63 + title/3 + my-title/3
          // + anime/mal:1/ep/2 utuh; whitelist
          // kind penuh + kind nama skema
          // residual.
          if (zmAuthority.length > 63) {
            return true;
          }
          return false;
        }
        final uri = Uri.tryParse(v);
        if (uri == null) return true;
        // Siklus311: host internal/kosong juga dibuang
        // diam-diam _safeUrl isPublicHost; fail-closed
        // yang sama (subset _safeUrl). Publik/zm/relatif
        // utuh, bentuk internal lain residual.
        if (uri.userInfo.isNotEmpty ||
            (uri.hasPort && uri.port != (name == 'https' ? 443 : 80)) ||
            !isPublicHost(uri.host)) {
          return true;
        }
        // Siklus322: otoritas non-kanonis persen-host
        // (%65xample.com) + port-plus (:+443/:+80) +
        // port nol-depan (:0443/:080) plain+image
        // dulu tereksport snapshot tanpa penolakan;
        // Uri menormalkan diam-diam, otoritas ambigu
        // antar-stack, fail-closed yang sama cermin
        // junkHttpImage. https:443/http:80/polos/
        // zm/relatif utuh.
        final authority322 = RegExp(r'^[a-z][a-z0-9+.-]*://([^/?#]*)',
                caseSensitive: false)
            .firstMatch(v)
            ?.group(1);
        if (authority322 != null) {
          if (authority322.contains('%')) return true;
          // Siklus323: userinfo kosong (@host)
          // plain+image dulu tereksport tanpa
          // penolakan (probe basis322 threw=false);
          // userinfo non-kosong sudah ditolak di
          // atas, @ tersisa = otoritas non-kanonis
          // ambigu antar-stack, fail-closed sama.
          if (authority322.contains('@')) return true;
          // Siklus324: host double-trailing-dot
          // (example.com../example.com... plain+
          // image) dulu tereksport tanpa penolakan
          // (probe basis323 threw=false); label
          // kosong otoritas non-kanonis ambigu
          // antar-stack, fail-closed sama. Single
          // trailing-dot example.com. utuh.
          final host324 = authority322.startsWith('[')
              ? null
              : authority322.split(':').first;
          if (host324 != null && host324.endsWith('..')) {
            return true;
          }
          final port322 = authority322.startsWith('[')
              ? (authority322.contains(']:')
                  ? authority322.split(']:').last
                  : null)
              : (authority322.contains(':')
                  ? authority322.split(':').last
                  : null);
          if (port322 != null &&
              !RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(port322)) {
            return true;
          }
        }
        // Siklus312: wildcard DNS + dashed-quad internal
        // tertanam juga dibuang diam-diam _safeUrl
        // _isInternalHost; fail-closed yang sama, cermin
        // suffix + regex dashed itu. Publik/zm/relatif utuh,
        // bentuk internal lain residual.
        var host = uri.host.toLowerCase();
        while (host.endsWith('.')) {
          host = host.substring(0, host.length - 1);
        }
        // Siklus314: host non-label (underscore/dll)
        // juga dibuang diam-diam _safeUrl regex
        // [^A-Za-z0-9.-]; fail-closed yang sama.
        // IPv6 literal/publik ber-hyphen utuh.
        if (!host.contains(':') &&
            host.contains(RegExp(r'[^a-z0-9.\-]'))) {
          return true;
        }
        // Siklus317: label host invalid LDH (kosong/
        // hyphen-edge/panjang>63) plain dulu tereksport
        // snapshot tanpa penolakan; fail-closed yang
        // sama. Trailing-dot/hyphen-tengah/punycode/
        // IPv6/publik utuh.
        if (!host.contains(':') &&
            host.split('.').any((label) =>
                label.isEmpty ||
                label.length > 63 ||
                label.startsWith('-') ||
                label.endsWith('-'))) {
          return true;
        }
        // Siklus318: TLD all-numeric berlabel huruf
        // (example.123) dulu tereksport snapshot
        // tanpa penolakan; fail-closed yang sama.
        // IPv4 publik/123.example.com/
        // example.123abc/punycode/IPv6 utuh.
        if (!host.contains(':') &&
            RegExp(r'^\d+$').hasMatch(host.split('.').last) &&
            host.contains(RegExp(r'[a-z\-]'))) {
          return true;
        }
        // Siklus319: TLD satu karakter berlabel huruf
        // (example.x) dulu tereksport snapshot tanpa
        // penolakan; fail-closed yang sama. IPv4
        // publik/example.co/a.bc/punycode/IPv6 utuh.
        if (!host.contains(':') &&
            host.split('.').last.length == 1 &&
            host.contains(RegExp(r'[a-z\-]'))) {
          return true;
        }
        // Siklus321: A-label satu-karakter (xn--a/
        // xn--1) plain+image dulu tereksport
        // snapshot tanpa penolakan; sisa 1 karakter
        // tak pernah A-label IDNA valid, fail-closed
        // yang sama. xn--7a/xn--bcher-kva/publik/
        // IPv6 utuh.
        if (!host.contains(':') &&
            host.split('.').any((label) =>
                label.length == 5 && label.startsWith('xn--'))) {
          return true;
        }
        const wildcardSuffixes = [
          'nip.io', 'sslip.io', 'xip.io', 'traefik.me',
          'localtest.me', 'lvh.me', 'vcap.me',
        ];
        if (wildcardSuffixes.any(
            (suffix) => host == suffix || host.endsWith('.$suffix'))) {
          return true;
        }
        for (final label in host.split('.')) {
          for (final dashed in RegExp(
            r'(\d{1,3})-(\d{1,3})-(\d{1,3})-(\d{1,3})',
          ).allMatches(label)) {
            final octets = [
              for (var i = 1; i <= 4; i++) int.parse(dashed.group(i)!),
            ];
            if (octets.any((o) => o > 255)) return true;
            final a = octets[0];
            final b = octets[1];
            if (a == 0 ||
                a == 10 ||
                a == 127 ||
                (a == 100 && b >= 64 && b <= 127) ||
                (a == 169 && b == 254) ||
                (a == 172 && b >= 16 && b <= 31) ||
                (a == 192 && b == 0) ||
                (a == 192 && b == 168) ||
                (a == 198 && (b == 18 || b == 19)) ||
                (a == 198 && b == 51) ||
                (a == 203 && b == 0) ||
                a >= 224) {
              return true;
            }
          }
        }

        // Siklus313: aton internal tertanam (jendela
        // segmen 2-4 dotted/pendek/hex/octal + label
        // integer tunggal) juga dibuang diam-diam
        // _safeUrl _isInternalHost; fail-closed yang
        // sama, cermin junkHttpImage. Publik tertanam
        // 8.8.8.8.example.com/2024.12.example.com utuh.
        int? atonPart(String part) {
          if (part.isEmpty) return null;
          if (part.startsWith('0x')) {
            final d = part.substring(2);
            if (d.isEmpty || d.contains(RegExp(r'[^0-9a-f]'))) {
              return null;
            }
            return int.tryParse(d, radix: 16);
          }
          if (part.contains(RegExp(r'[^0-9]'))) return null;
          if (part.length > 1 && part.startsWith('0')) {
            if (part.contains(RegExp(r'[89]'))) return null;
            return int.tryParse(part, radix: 8);
          }
          return int.tryParse(part);
        }

        bool internalAddr(int addr) {
          final a = (addr >> 24) & 0xff;
          final b = (addr >> 16) & 0xff;
          return a == 0 ||
              a == 10 ||
              a == 127 ||
              (a == 100 && b >= 64 && b <= 127) ||
              (a == 169 && b == 254) ||
              (a == 172 && b >= 16 && b <= 31) ||
              (a == 192 && b == 0) ||
              (a == 192 && b == 168) ||
              (a == 198 && (b == 18 || b == 19)) ||
              (a == 198 && b == 51) ||
              (a == 203 && b == 0) ||
              a >= 224;
        }

        int? numericIpv4(String text) {
          final parts = text.split('.');
          if (parts.length > 4) return null;
          final values = <int>[];
          for (final part in parts) {
            final v = atonPart(part);
            if (v == null) {
              final numericish = parts.every((x) =>
                  x.isNotEmpty &&
                  !x.contains(RegExp(r'[^0-9a-fx]')));
              return numericish ? -1 : null;
            }
            values.add(v);
          }
          for (var i = 0; i < values.length - 1; i++) {
            if (values[i] > 255) return -1;
          }
          final lastBits = 8 * (5 - values.length);
          if (values.last >= (1 << lastBits)) return -1;
          var addr = values.last;
          for (var i = 0; i < values.length - 1; i++) {
            addr |= values[i] << (24 - 8 * i);
          }
          return addr;
        }

        // Siklus316: IPv6 plain translator/Teredo/
        // 6to4-privat/SIIT juga dibuang diam-diam
        // _safeUrl _isInternalHost; fail-closed yang
        // sama, cermin subset itu (isPublicHost saja
        // meloloskan bentuk publik-tertanamnya).
        // IPv6 publik/publik/zm/relatif utuh.
        if (host.contains(':')) {
          final halves = host.split('::');
          if (halves.length > 2) return true;
          List<int>? parseSide(String side) {
            if (side.isEmpty) return <int>[];
            final groups = <int>[];
            final parts = side.split(':');
            for (var i = 0; i < parts.length; i++) {
              final part = parts[i];
              if (part.contains('.')) {
                if (i != parts.length - 1) return null;
                final octets = part.split('.');
                if (octets.length != 4) return null;
                final nums = <int>[];
                for (final o in octets) {
                  final n = int.tryParse(o);
                  if (n == null || n < 0 || n > 255) {
                    return null;
                  }
                  nums.add(n);
                }
                groups.add((nums[0] << 8) | nums[1]);
                groups.add((nums[2] << 8) | nums[3]);
              } else {
                final n = int.tryParse(part, radix: 16);
                if (n == null || n < 0 || n > 0xffff) {
                  return null;
                }
                groups.add(n);
              }
            }
            return groups;
          }

          final head = parseSide(halves[0]);
          final tail =
              halves.length == 2 ? parseSide(halves[1]) : <int>[];
          if (head == null || tail == null) return true;
          final List<int> g;
          if (halves.length == 2) {
            final fill = 8 - head.length - tail.length;
            if (fill < 1) return true;
            g = [...head, ...List.filled(fill, 0), ...tail];
          } else {
            if (head.length != 8) return true;
            g = head;
          }
          if ((g[0] == 0x2001 && g[1] == 0) ||
              (g[0] == 0x0064 && g[1] == 0xff9b) ||
              (g[0] == 0 &&
                  g[1] == 0 &&
                  g[2] == 0 &&
                  g[3] == 0 &&
                  g[4] == 0xffff &&
                  g[5] == 0) ||
              (g[0] == 0x2002 &&
                  internalAddr((g[1] << 16) | g[2]))) {
            return true;
          }
        }
        final segments = host
            .split(RegExp(r'[-.]'))
            .where((s) => s.isNotEmpty)
            .toList();
        for (var size = 2; size <= 4; size++) {
          for (var i = 0; i + size <= segments.length; i++) {
            final window = segments.sublist(i, i + size);
            final addr = numericIpv4(window.join('.'));
            if (addr == null) continue;
            if (addr >= 0 && internalAddr(addr)) return true;
            if (addr < 0) {
              final first = atonPart(window.first);
              if (size == 4 || (first != null && first <= 255)) {
                return true;
              }
            }
          }
        }
        for (final label in host.split('.')) {
          final single = atonPart(label);
          if (single != null &&
              single >= 0x0a000000 &&
              single < 0xe0000000 &&
              internalAddr(single)) {
            return true;
          }
        }
        return false;
      }
      // Siklus297: field gambar spec payload
      // _imageUrl httpsOnly (cover/banner/
      // thumbnail) berskema http eksplisit dulu
      // tereksport lalu dibuang diam-diam payload
      // clean _safeUrl httpsOnly; fail-closed yang
      // sama. https/null/absen/relatif utuh,
      // format URL lain residual tidak dinilai.
      // Siklus298: skema eksplisit non-https
      // (ftp/data/file/zm) + protocol-relative
      // //host juga dibuang diam-diam _safeUrl
      // httpsOnly; fail-closed yang sama.
      // https/null/absen/relatif utuh.
      // Siklus299: https ber-userinfo + port
      // nonstandar (!=443) juga dibuang diam-diam
      // _safeUrl; fail-closed yang sama.
      // https polos/:443/null/absen/relatif utuh.
      // Siklus300: https host kosong (https:///c.jpg,
      // https:c.jpg) juga dibuang diam-diam _safeUrl;
      // fail-closed yang sama.
      // Siklus301: whitespace/control di mana pun +
      // awalan backslash ganda juga dibuang diam-diam
      // _safeUrl; fail-closed yang sama. https polos/
      // :443/null/absen/relatif polos utuh.
      // Siklus302: host https underscore/non-label +
      // internal (localhost/suffix internal/single-
      // label/IP privat-reserved literal) juga
      // dibuang diam-diam _safeUrl; fail-closed yang
      // sama. https publik/:443/IP publik/null/
      // absen/relatif polos utuh. Bentuk internal
      // lain residual tidak dinilai.
      // Siklus303: host https IPv6 literal internal/
      // translator ([::1]/link-local/ULA/mapped-
      // privat/NAT64/multicast/documentation/Teredo)
      // juga dibuang diam-diam _safeUrl; fail-closed
      // yang sama. IPv6 publik utuh. Bentuk internal
      // lain residual tidak dinilai.
      // Siklus304: host https aton pendek (127.1/
      // 0x7f.1), wildcard DNS (nip.io/sslip.io) dan
      // alamat internal tertanam di hostname juga
      // dibuang diam-diam _safeUrl _isInternalHost;
      // fail-closed yang sama, cermin payload clean.
      // https publik/8.8.8.8/2024.12.example.com utuh.
      // Siklus305: host internal trailing-dot
      // (localhost./nas.local./svc.internal./router.)
      // juga dibuang diam-diam _isInternalHost yang
      // strip trailing-dot; fail-closed yang sama,
      // cermin payload clean. example.com. publik utuh.
      // Siklus306: host TEST-NET-2 198.51.100.x
      // (polos/dashed tertanam/IPv6-mapped) + mapped
      // TEST-NET-3 203.0.113.x juga dibuang diam-diam
      // payload clean _safeUrl isPublicHost;
      // fail-closed yang sama, cermin isPublicHost.
      // 198.52/example.com/8.8.8.8 publik utuh.
      // Siklus308: host numericish aton bukan
      // dotted-quad bersih (pendek publik
      // 8.8.8/8.1/8.8, hex 0x8.8.8.8, lima
      // label/oktet>255) juga dibuang diam-diam
      // payload clean isPublicHost; fail-closed
      // yang sama, cermin isPublicHost.
      // 8.8.8.8/example.com publik utuh.
      // Siklus307: dashed-quad internal tertanam di
      // dalam label berprefix/sufiks huruf
      // (x192-168-1-9y.example.com) juga dibuang
      // diam-diam payload clean regex dashed
      // _isInternalHost; fail-closed yang sama,
      // cermin regex itu. x8-8-8-8y publik utuh.
      bool junkHttpImage(String field) {
        if (junkUrl(field)) return true;
        final v = row[field];
        if (v is! String) return false;
        // Siklus315: gambar kosong juga dibuang
        // diam-diam _safeUrl isEmpty; fail-closed sama.
        if (v.isEmpty) return true;
        if (v.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) {
          return true;
        }
        // Siklus320: backslash tunggal/campuran
        // gambar dulu tereksport snapshot tanpa
        // penolakan; fail-closed yang sama cermin
        // junkPlainUrl. https polos utuh.
        if (v.contains(r'\')) return true;
        final lower = v.toLowerCase();
        if (lower.startsWith('//')) return true;
        final scheme =
            RegExp(r'^([a-z][a-z0-9+.-]*):')
                .firstMatch(lower);
        if (scheme == null) return false;
        if (scheme.group(1) != 'https') return true;
        final uri = Uri.tryParse(v);
        // Siklus315: https uri tak terparse juga
        // dibuang diam-diam _safeUrl uri null.
        if (uri == null) return true;
        if (uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            (uri.hasPort && uri.port != 443)) {
          return true;
        }
        // Siklus322: otoritas non-kanonis persen-host
        // (%65xample.com) + port-plus (:+443/:+80) +
        // port nol-depan (:0443/:080) plain+image
        // dulu tereksport snapshot tanpa penolakan;
        // Uri menormalkan diam-diam, otoritas ambigu
        // antar-stack, fail-closed yang sama cermin
        // junkPlainUrl. https:443/http:80/polos/
        // zm/relatif utuh.
        final authority322 = RegExp(r'^[a-z][a-z0-9+.-]*://([^/?#]*)',
                caseSensitive: false)
            .firstMatch(v)
            ?.group(1);
        if (authority322 != null) {
          if (authority322.contains('%')) return true;
          // Siklus323: userinfo kosong (@host)
          // plain+image dulu tereksport tanpa
          // penolakan (probe basis322 threw=false);
          // userinfo non-kosong sudah ditolak di
          // atas, @ tersisa = otoritas non-kanonis
          // ambigu antar-stack, fail-closed sama.
          if (authority322.contains('@')) return true;
          // Siklus324: host double-trailing-dot
          // (example.com../example.com... plain+
          // image) dulu tereksport tanpa penolakan
          // (probe basis323 threw=false); label
          // kosong otoritas non-kanonis ambigu
          // antar-stack, fail-closed sama. Single
          // trailing-dot example.com. utuh.
          final host324 = authority322.startsWith('[')
              ? null
              : authority322.split(':').first;
          if (host324 != null && host324.endsWith('..')) {
            return true;
          }
          final port322 = authority322.startsWith('[')
              ? (authority322.contains(']:')
                  ? authority322.split(']:').last
                  : null)
              : (authority322.contains(':')
                  ? authority322.split(':').last
                  : null);
          if (port322 != null &&
              !RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(port322)) {
            return true;
          }
        }
        var host = uri.host.toLowerCase();
        while (host.endsWith('.')) {
          host = host.substring(0, host.length - 1);
        }
        // Siklus317: label host invalid LDH (kosong/
        // hyphen-edge/panjang>63) gambar dulu tereksport
        // snapshot tanpa penolakan; fail-closed yang
        // sama cermin junkPlainUrl. Trailing-dot/
        // hyphen-tengah/punycode/IPv6/publik utuh.
        if (!host.contains(':') &&
            host.split('.').any((label) =>
                label.isEmpty ||
                label.length > 63 ||
                label.startsWith('-') ||
                label.endsWith('-'))) {
          return true;
        }
        // Siklus318: TLD all-numeric berlabel huruf
        // (example.123) dulu tereksport snapshot
        // tanpa penolakan; fail-closed yang sama.
        // IPv4 publik/123.example.com/
        // example.123abc/punycode/IPv6 utuh.
        if (!host.contains(':') &&
            RegExp(r'^\d+$').hasMatch(host.split('.').last) &&
            host.contains(RegExp(r'[a-z\-]'))) {
          return true;
        }
        // Siklus319: TLD satu karakter berlabel huruf
        // (example.x) dulu tereksport snapshot tanpa
        // penolakan; fail-closed yang sama. IPv4
        // publik/example.co/a.bc/punycode/IPv6 utuh.
        if (!host.contains(':') &&
            host.split('.').last.length == 1 &&
            host.contains(RegExp(r'[a-z\-]'))) {
          return true;
        }
        // Siklus321: A-label satu-karakter (xn--a/
        // xn--1) plain+image dulu tereksport
        // snapshot tanpa penolakan; sisa 1 karakter
        // tak pernah A-label IDNA valid, fail-closed
        // yang sama. xn--7a/xn--bcher-kva/publik/
        // IPv6 utuh.
        if (!host.contains(':') &&
            host.split('.').any((label) =>
                label.length == 5 && label.startsWith('xn--'))) {
          return true;
        }
        if (!host.contains(':')) {
          // Cermin _isInternalHost payload clean:
          // wildcard DNS suffix, jendela segmen aton
          // 2-4 (dotted/dashed/pendek/hex/octal) dan
          // label integer tunggal internal.
          const wildcardSuffixes = [
            'nip.io', 'sslip.io', 'xip.io', 'traefik.me',
            'localtest.me', 'lvh.me', 'vcap.me',
          ];
          if (wildcardSuffixes.any(
              (s) => host == s || host.endsWith('.$s'))) {
            return true;
          }
          int? atonPart(String part) {
            if (part.isEmpty) return null;
            if (part.startsWith('0x')) {
              final d = part.substring(2);
              if (d.isEmpty || d.contains(RegExp(r'[^0-9a-f]'))) {
                return null;
              }
              return int.tryParse(d, radix: 16);
            }
            if (part.contains(RegExp(r'[^0-9]'))) return null;
            if (part.length > 1 && part.startsWith('0')) {
              if (part.contains(RegExp(r'[89]'))) return null;
              return int.tryParse(part, radix: 8);
            }
            return int.tryParse(part);
          }

          bool internalAddr(int addr) {
            final a = (addr >> 24) & 0xff;
            final b = (addr >> 16) & 0xff;
            return a == 0 ||
                a == 10 ||
                a == 127 ||
                (a == 100 && b >= 64 && b <= 127) ||
                (a == 169 && b == 254) ||
                (a == 172 && b >= 16 && b <= 31) ||
                (a == 192 && b == 0) ||
                (a == 192 && b == 168) ||
                (a == 198 && (b == 18 || b == 19)) ||
                (a == 198 && b == 51) ||
                (a == 203 && b == 0) ||
                a >= 224;
          }

          int? numericIpv4(String text) {
            final parts = text.split('.');
            if (parts.length > 4) return null;
            final values = <int>[];
            for (final part in parts) {
              final v = atonPart(part);
              if (v == null) {
                final numericish = parts.every((x) =>
                    x.isNotEmpty &&
                    !x.contains(RegExp(r'[^0-9a-fx]')));
                return numericish ? -1 : null;
              }
              values.add(v);
            }
            for (var i = 0; i < values.length - 1; i++) {
              if (values[i] > 255) return -1;
            }
            final lastBits = 8 * (5 - values.length);
            if (values.last >= (1 << lastBits)) return -1;
            var addr = values.last;
            for (var i = 0; i < values.length - 1; i++) {
              addr |= values[i] << (24 - 8 * i);
            }
            return addr;
          }

          final segments = host
              .split(RegExp(r'[-.]'))
              .where((s) => s.isNotEmpty)
              .toList();
          for (var size = 2; size <= 4; size++) {
            for (var i = 0; i + size <= segments.length; i++) {
              final window = segments.sublist(i, i + size);
              final addr = numericIpv4(window.join('.'));
              if (addr == null) continue;
              if (addr >= 0 && internalAddr(addr)) return true;
              if (addr < 0) {
                final first = atonPart(window.first);
                if (size == 4 || (first != null && first <= 255)) {
                  return true;
                }
              }
            }
          }
          for (final label in host.split('.')) {
            final single = atonPart(label);
            if (single != null &&
                single >= 0x0a000000 &&
                single < 0xe0000000 &&
                internalAddr(single)) {
              return true;
            }
          }
          // Cermin regex dashed payload clean:
          // dashed-quad di dalam label mana pun,
          // termasuk berprefix/sufiks huruf.
          for (final label in host.split('.')) {
            for (final dashed in RegExp(
              r'(\d{1,3})-(\d{1,3})-(\d{1,3})-(\d{1,3})',
            ).allMatches(label)) {
              final octets = [
                for (var i = 1; i <= 4; i++)
                  int.parse(dashed.group(i)!),
              ];
              if (octets.any((o) => o > 255)) return true;
              final addr = (octets[0] << 24) |
                  (octets[1] << 16) |
                  (octets[2] << 8) |
                  octets[3];
              if (internalAddr(addr)) return true;
            }
          }
        }
        if (!host.contains(':')) {
          // Cermin isPublicHost payload clean: host
          // yang semua labelnya numericish (desimal
          // atau 0x-hex) hanya sah sebagai
          // dotted-quad bersih; bentuk aton lain
          // dibuang diam-diam di sana.
          final labels = host.split('.');
          final numericish = labels.every((label) =>
              RegExp(r'^(0x[0-9a-f]+|[0-9]+)$').hasMatch(label));
          if (numericish) {
            final cleanQuad = labels.length == 4 &&
                labels.every((label) =>
                    !label.startsWith('0x') &&
                    label.length <= 3 &&
                    !(label.length > 1 && label.startsWith('0')) &&
                    int.parse(label) <= 255);
            if (!cleanQuad) return true;
          }
        }
        if (host.contains(':')) {
          // IPv6 literal: cermin _isInternalHost
          // payload clean (loopback/unspecified/
          // mapped+compatible privat/6to4 privat/
          // link+site-local/ULA/multicast/NAT64/
          // SIIT/Teredo/documentation).
          final halves = host.split('::');
          if (halves.length > 2) return true;
          List<int>? parseSide(String side) {
            if (side.isEmpty) return <int>[];
            final groups = <int>[];
            final parts = side.split(':');
            for (var i = 0; i < parts.length; i++) {
              final part = parts[i];
              if (part.contains('.')) {
                if (i != parts.length - 1) return null;
                final octets = part.split('.');
                if (octets.length != 4) return null;
                final nums = <int>[];
                for (final o in octets) {
                  final n = int.tryParse(o);
                  if (n == null || n < 0 || n > 255) {
                    return null;
                  }
                  nums.add(n);
                }
                groups.add((nums[0] << 8) | nums[1]);
                groups.add((nums[2] << 8) | nums[3]);
              } else {
                final n = int.tryParse(part, radix: 16);
                if (n == null || n < 0 || n > 0xffff) {
                  return null;
                }
                groups.add(n);
              }
            }
            return groups;
          }

          final head = parseSide(halves[0]);
          final tail =
              halves.length == 2 ? parseSide(halves[1]) : <int>[];
          if (head == null || tail == null) return true;
          final List<int> g;
          if (halves.length == 2) {
            final fill = 8 - head.length - tail.length;
            if (fill < 1) return true;
            g = [...head, ...List.filled(fill, 0), ...tail];
          } else {
            if (head.length != 8) return true;
            g = head;
          }
          bool prefix(List<int> p) {
            for (var i = 0; i < p.length; i++) {
              if (g[i] != p[i]) return false;
            }
            return true;
          }

          bool internalV4(int addr) {
            final a = addr >> 24;
            final b = (addr >> 16) & 0xff;
            return a == 0 ||
                a == 10 ||
                a == 127 ||
                (a == 100 && b >= 64 && b <= 127) ||
                (a == 169 && b == 254) ||
                (a == 172 && b >= 16 && b <= 31) ||
                (a == 192 && b == 0) ||
                (a == 192 && b == 168) ||
                (a == 198 && (b == 18 || b == 19)) ||
                (a == 198 && b == 51) ||
                (a == 203 && b == 0) ||
                a >= 224;
          }

          final embedded = (g[6] << 16) | g[7];
          return prefix(const [0, 0, 0, 0, 0, 0, 0, 0]) ||
              prefix(const [0, 0, 0, 0, 0, 0, 0, 1]) ||
              (prefix(const [0, 0, 0, 0, 0, 0xffff]) &&
                  internalV4(embedded)) ||
              (prefix(const [0, 0, 0, 0, 0, 0]) &&
                  internalV4(embedded)) ||
              (g[0] == 0x2002 &&
                  internalV4((g[1] << 16) | g[2])) ||
              (g[0] & 0xffc0) == 0xfe80 ||
              (g[0] & 0xffc0) == 0xfec0 ||
              (g[0] & 0xfe00) == 0xfc00 ||
              (g[0] & 0xff00) == 0xff00 ||
              (g[0] == 0x0064 && g[1] == 0xff9b) ||
              prefix(const [0, 0, 0, 0, 0xffff, 0]) ||
              prefix(const [0x2001, 0x0000]) ||
              prefix(const [0x2001, 0x0db8]);
        }
        if (!host.contains(':') &&
            host.contains(RegExp(r'[^a-z0-9.\-]'))) {
          return true;
        }
        if (host == 'localhost' ||
            host.endsWith('.localhost') ||
            host.endsWith('.local') ||
            host.endsWith('.internal') ||
            host.endsWith('.home.arpa') ||
            host.endsWith('.lan') ||
            host.endsWith('.home') ||
            host.endsWith('.corp') ||
            host.endsWith('.intranet') ||
            host.endsWith('.localdomain') ||
            host.endsWith('.private')) {
          return true;
        }
        if (!host.contains('.') && !host.contains(':')) {
          return true;
        }
        final octets = host.split('.');
        if (octets.length == 4 &&
            octets.every(
                (o) => o.isNotEmpty && !o.contains(RegExp(r'[^0-9]')))) {
          final a = int.parse(octets[0]);
          final b = int.parse(octets[1]);
          return a == 0 ||
              a == 10 ||
              a == 127 ||
              (a == 100 && b >= 64 && b <= 127) ||
              (a == 169 && b == 254) ||
              (a == 172 && b >= 16 && b <= 31) ||
              (a == 192 && b == 0) ||
              (a == 192 && b == 168) ||
              (a == 198 && (b == 18 || b == 19)) ||
              (a == 198 && b == 51) ||
              (a == 203 && b == 0) ||
              a >= 224;
        }
        return false;
      }
      // Siklus291: field _idStr spec payload
      // maxLength 1024 over-length (sourceId/id/
      // showId/episodeId/chapterId) dulu tereksport
      // lalu dibuang diam-diam payload clean
      // sehingga identitas hilang; fail-closed yang
      // sama, persis 1024/null/absen utuh.
      // savedFrom ambigu (produsen maks 100 vs spec
      // 64) tidak dinilai.
      bool junkIdStr(String field) =>
          row.containsKey(field) &&
          row[field] != null &&
          !(row[field] is String &&
              (row[field] as String).length <= 1024);
      // Siklus292: my_list score/releaseYear hadir
      // non-null junk juga fail-closed yang sama
      // (spec payload score integer 0..100,
      // releaseYear integer 1900..2100
      // dropOutOfRange; dulu tereksport lalu
      // dibuang/di-clamp diam-diam payload clean).
      // Bentuk sah produsen utuh: score int 0..100
      // + double integral JS-shaped (fromJson num
      // toleran), releaseYear int/double integral/
      // string 4-digit 1900..2100 (toleransi
      // _releaseYearFromJson); null/absen utuh.
      bool junkScore() {
        if (!row.containsKey('score') || row['score'] == null) {
          return false;
        }
        final v = row['score'];
        if (v is int) return v < 0 || v > 100;
        if (v is double) {
          return !v.isFinite ||
              v != v.truncateToDouble() ||
              v < 0 ||
              v > 100;
        }
        // Non-num ambigu (pin279/280 score 'x'
        // bertahan) tidak dinilai.
        return false;
      }

      bool junkReleaseYear() {
        if (!row.containsKey('releaseYear') ||
            row['releaseYear'] == null) {
          return false;
        }
        final v = row['releaseYear'];
        if (v is int) return v < 1900 || v > 2100;
        if (v is double) {
          return !v.isFinite ||
              v != v.truncateToDouble() ||
              v < 1900 ||
              v > 2100;
        }
        // String/bool ambigu tidak dinilai
        // (pin279/280); string 4-digit sah utuh.
        return false;
      }
      // Siklus281: watch_history/read_history field
      // String hadir non-null tapi junk juga fail-
      // closed yang sama (produsen watch_history
      // put + ReadEntry.toJson hanya String/null;
      // payload clean drop diam-diam).
      // coverHeaders ambigu tidak dinilai;
      // null/absen utuh.
      // Siklus282: watch_history malId hadir
      // non-null tapi junk (non-int/<1) juga
      // fail-closed yang sama (produsen
      // watch_history put hanya MalId int/null;
      // payload trackerId drop diam-diam).
      // Siklus286: watch_history malId di atas max
      // spec payload _trackerId 2147483647 juga
      // fail-closed yang sama (payload clamp/drop
      // diam-diam, sama my_list siklus285); nilai
      // persis max/null/absen utuh.
      // coverHeaders sah sengaja dieksklusi
      // payload (bisa bawa API key) tidak
      // dinilai; null/absen utuh.
      // Siklus283: isAdult hadir non-null tapi
      // junk (non-bool) di watch_history/
      // read_history juga fail-closed yang sama
      // (produsen history tidak menulis isAdult,
      // stamp merge hanya bool true, spec payload
      // _bool drop diam-diam; sama my_list
      // siklus279). bool/null/absen utuh.
      // (junkHistString siklus281 digantikan
      // junkIdStr siklus291 untuk episodeId/
      // chapterId.)
      // Siklus284: numerik history di atas max spec
      // payload (positionMs/durationMs 604800000,
      // episodeNumber/chapterNumber 100000, pos/total
      // 10000000) dulu tereksport lalu di-clamp
      // diam-diam di payload; fail-closed yang sama,
      // nilai persis max utuh.
      bool junkIntMax(String field, int max) =>
          row.containsKey(field) &&
          !(row[field] is int &&
              (row[field] as int) >= 0 &&
              (row[field] as int) <= max);
      // Siklus293: timestamp savedAtMs/updatedAt/
      // updatedMs far-future di atas 4102444800000
      // (2100-01-01 UTC ms) juga fail-closed yang
      // sama (spec payload _stamp timestamp,
      // _cleanValue clamp v>nowMs diam-diam
      // sehingga baris rusak menang keep-newer
      // tampak sah; produsen hanya menulis now
      // ms). Persis batas/0/null savedAtMs/absen
      // utuh; savedFrom ambigu + format URL
      // residual tidak dinilai.
      bool junkNumMax(String field, num max) =>
          row.containsKey(field) &&
          !(row[field] is num &&
              (row[field] as num).isFinite &&
              (row[field] as num) >= 0 &&
              (row[field] as num) <= max);
      final junkNumeric = switch (boxName) {
        'watch_history' => junkIdStr('sourceId') ||
            junkIdStr(idField) ||
            junkIntMax('positionMs', 604800000) ||
            junkIntMax('durationMs', 604800000) ||
            junkIntMax('updatedAt', 4102444800000) ||
            junkNumMax('episodeNumber', 100000) ||
            junkTitle('showTitle') ||
            junkHttpImage('cover') ||
            junkHttpImage('thumbnail') ||
            junkPlainUrl('showUrl') ||
            junkShort('category') ||
            junkIdStr('episodeId') ||
            junkPlainUrl('episodeUrl') ||
            junkMyIntMax('malId', 1, 2147483647) ||
            junkMyBool('isAdult'),
        'read_history' => junkIdStr('sourceId') ||
            junkIdStr(idField) ||
            junkIntMax('pos', 10000000) ||
            junkIntMax('total', 10000000) ||
            junkIntMax('updatedMs', 4102444800000) ||
            junkNumMax('chapterNumber', 100000) ||
            junkPlainUrl('showUrl') ||
            junkTitle('title') ||
            junkHttpImage('cover') ||
            junkIdStr('chapterId') ||
            junkPlainUrl('chapterUrl') ||
            junkShort('type') ||
            junkMyBool('isAdult'),
        'my_list' => junkIdStr('sourceId') ||
            junkIdStr(idField) ||
            junkMyIntMax('subCount', 0, 100000) ||
            junkMyIntMax('dubCount', 0, 100000) ||
            junkMyIntMax('savedAtMs', 0, 4102444800000) ||
            junkMyIntMax('malId', 1, 2147483647) ||
            junkMyIntMax('anilistId', 1, 2147483647) ||
            junkMyIntMax('tmdbId', 1, 2147483647) ||
            junkMyBool('tmdbIsTv') ||
            junkMyBool('isAdult') ||
            junkTitle('title') ||
            junkTitle('englishTitle') ||
            junkHttpImage('cover') ||
            junkHttpImage('banner') ||
            junkPlainUrl('url') ||
            junkShort('type') ||
            junkShort('dubBadge') ||
            junkShort('imdbId') ||
            junkSavedFrom() ||
            junkShort('status') ||
            junkScore() ||
            junkReleaseYear() ||
            junkMyGenres(),
        _ => false,
      };
      if (junkNumeric) {
        throw const TransferException(
          'damaged',
          'Some data on this device could not be read. '
          'Nothing was changed; start the transfer again.',
        );
      }
      out.add(row);
    }
    return out;
  }

  /// Keyed rows (`read_positions`, `list_status`) owned by the
  /// profile, with the profile prefix stripped so the receiver can
  /// re-scope them to its chosen target profile. This is also the
  /// sender-side profile filter: another profile's rows are not in
  /// the snapshot at all.
  List<Map<String, dynamic>> _ownedKeyed(
    String boxName,
    String profileId, {
    required bool statusOnly,
    List<Map<String, dynamic>> profiles = const [],
    Set<String> proofIdentities = const {},
  }) {
    if (!_validBucket(profileId)) return const [];
    final box = _openBox(boxName);
    if (box == null) return const [];
    final prefix = profileId == kDefaultProfileId
        ? ''
        : profileScopePrefix(ProfileId(profileId));
    final out = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      // Prefix guard: the key must be a string under exactly this
      // bucket's prefix (or unprefixed for default) before any
      // stripping happens.
      if (key is! String ||
          !profileOwnsKey(key, ProfileId(profileId)) ||
          (prefix.isNotEmpty && !key.startsWith(prefix))) {
        continue;
      }
      final legacyKey = prefix.isEmpty
          ? key
          : key.substring(prefix.length);
      if (legacyKey.isEmpty || legacyKey.startsWith('p:')) continue;
      // Longest-owner wins: `p:a::b::legacy` is bucket `a::b`'s
      // row when that legacy profile exists, not profile `a`'s
      // keyed row `b::legacy`. Exporting it under `a` would leak
      // the other profile's rows into the payload.
      final ownedByLonger = profiles.any((profile) {
        final id = profile['id'];
        return id is String &&
            id != profileId &&
            id.contains(':') &&
            key.startsWith('p:$id::');
      });
      if (ownedByLonger) continue;
      // Orphan legacy bucket: `p:a::b::s::9` under profile `a`
      // leaves remainder `b::s::9`, one `::` segment more than a
      // keyed key of this shape may carry. Reject the excess
      // even when `a::b` is no longer a registered profile, so
      // orphan rows never leak into `a`'s export.
      if (transferKeyedKeyHasExcessSegments(
        statusOnly ? 'listStatus' : 'readPositions',
        legacyKey,
      )) {
        // Siklus267: excess bucket default dengan
        // segmen kosong (s::::b / s::a:: status,
        // s::::show::chap posisi) juga kunci
        // identitas rusak dan dulu terlewat
        // diam-diam di continue ini; bucket default
        // tak ambigu (orphan bucket berawalan p:),
        // fail-closed yang sama. Excess semua
        // non-kosong + excess non-default orphan
        // tidak disentuh.
        if (profileId == kDefaultProfileId &&
            legacyKey.split('::').any((segment) => segment.isEmpty)) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        continue;
      }
      final value = box.get(key);
      if (statusOnly) {
        // Ambiguous short remainder: `p:a::b::legacy` is either
        // profile a's status for title `b::legacy` or orphan
        // bucket `a::b`'s status for `legacy`, and the bare
        // status string cannot tell them apart. Export it only
        // when a library row in this same bucket proves the
        // identity `b::legacy` belongs here; otherwise withhold
        // it rather than leak another bucket's row. Default
        // bucket keys are unambiguous (orphan buckets are `p:`),
        // and a hashed `h:` remainder names no orphan segment.
        if (profileId != kDefaultProfileId &&
            legacyKey.contains('::') &&
            !legacyKey.startsWith('h:') &&
            !proofIdentities.contains(legacyKey)) {
          continue;
        }
        if (value is String) {
          // Siklus271: status String sah-typed bawah
          // namespace identitas h: bentuk non-md5
          // (h:xyz) juga kunci identitas rusak dan
          // dulu tereksport utuh; produsen hanya
          // menulis h:<md5>, junk non-typed bentuk
          // sama fail-closed siklus270.
          // Siklus272: status String bawah namespace
          // bookmark: (bookmark:xyz maupun bentuk
          // bookmark:h:<md5>) juga kunci identitas
          // rusak dan dulu tereksport utuh; namespace
          // bookmark: hanya produsen read_positions,
          // list_status hanya source::id + h:<md5>.
          if (legacyKey.startsWith('bookmark:') ||
              (legacyKey.startsWith('h:') &&
                  !RegExp(r'^h:[0-9a-f]{32}$')
                      .hasMatch(legacyKey))) {
            throw const TransferException(
              'damaged',
              'Some data on this device could not be read. '
              'Nothing was changed; start the transfer again.',
            );
          }
          // Siklus266: status String sah-typed bawah
          // kunci segmen-kosong s:: / ::1 juga kunci
          // identitas rusak dan dulu tereksport utuh;
          // fail-closed yang sama, metadata tanpa ::
          // + status ambigu yang ditahan di atas tidak
          // disentuh.
          final segments = legacyKey.split('::');
          if (segments.length == 2 &&
              segments.any((segment) => segment.isEmpty)) {
            throw const TransferException(
              'damaged',
              'Some data on this device could not be read. '
              'Nothing was changed; start the transfer again.',
            );
          }
          // Siklus294: status String kosong / di
          // atas 64 char bawah kunci identitas
          // s::id / h:<md5> juga fail-closed yang
          // sama (dulu tereksport lalu dibuang
          // diam-diam payload _shortStr maxLength
          // 64; produsen list_status_store hanya
          // menulis status.name maks 9 char).
          // Status legacy planned/reading + nilai
          // lain <=64 ambigu dipin bertahan
          // (pin259/270/271/272) tidak dinilai;
          // metadata tanpa :: utuh.
          final identityShaped = (segments.length == 2 &&
                  segments.every((segment) => segment.isNotEmpty)) ||
              RegExp(r'^h:[0-9a-f]{32}$').hasMatch(legacyKey);
          if (identityShaped && (value.isEmpty || value.length > 64)) {
            throw const TransferException(
              'damaged',
              'Some data on this device could not be read. '
              'Nothing was changed; start the transfer again.',
            );
          }
          out.add({'key': legacyKey, 'status': value});
        } else {
          // Siklus258: status non-String bawah kunci
          // identitas persis source::id dulu terlewat
          // per baris diam-diam (junk-row keyed) sehingga
          // ekspor tampak lengkap padahal status rusak
          // hilang. Fail-closed yang sama seperti
          // junk-row257; kunci metadata tanpa :: dan
          // status ambigu yang ditahan di atas tidak
          // disentuh.
          // Siklus259: status non-String bawah kunci
          // hashed h:<md5> (hiveKey produsen untuk
          // identitas panjang) juga junk-row yang dulu
          // terlewat karena tanpa ::; metadata tetap
          // tidak disentuh.
          // Siklus265: segmen-kosong s:: / ::1 juga
          // kunci identitas rusak (segmen kosong tak
          // pernah source/id sah), syarat non-empty
          // dicabut hanya cabang junk keyed ini;
          // metadata tanpa :: + status ambigu yang
          // ditahan di atas tidak disentuh.
          // Siklus270: junk status bawah namespace
          // identitas h: bentuk non-md5 (h:xyz) juga
          // junk-row yang dulu terlewat karena regex
          // md5 persis; produsen hanya menulis
          // h:<md5>, metadata tanpa prefix utuh.
          // Siklus272: junk status bawah namespace
          // bookmark: juga junk-row yang dulu
          // terlewat diam-diam; namespace bookmark:
          // hanya produsen read_positions.
          final segments = legacyKey.split('::');
          if (segments.length == 2 ||
              legacyKey.startsWith('h:') ||
              legacyKey.startsWith('bookmark:')) {
            throw const TransferException(
              'damaged',
              'Some data on this device could not be read. '
              'Nothing was changed; start the transfer again.',
            );
          }
        }
      } else if (value is Map) {
        // Siklus271: posisi Map sah-typed bawah
        // namespace identitas bookmark:/h: bentuk
        // non-md5 (bookmark:xyz / h:xyz) juga kunci
        // identitas rusak dan dulu tereksport utuh;
        // produsen hanya menulis bookmark:h:<md5> +
        // h:<md5>, junk non-typed bentuk sama
        // fail-closed siklus270.
        if ((legacyKey.startsWith('bookmark:') &&
                !RegExp(r'^bookmark:h:[0-9a-f]{32}$')
                    .hasMatch(legacyKey)) ||
            (legacyKey.startsWith('h:') &&
                !RegExp(r'^h:[0-9a-f]{32}$').hasMatch(legacyKey))) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        // Siklus273: posisi Map bucket default kunci
        // 2-segmen s::show juga kunci identitas rusak
        // dan dulu tereksport utuh; produsen hanya
        // source::show::chapter + h:<md5> +
        // bookmark:h:<md5>, 2-segmen bentuk
        // list_status. Bucket default tak ambigu
        // (orphan berawalan p:); non-default ambigu
        // orphan + metadata tanpa :: tidak disentuh.
        if (profileId == kDefaultProfileId &&
            legacyKey.split('::').length == 2) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        // An embedded `key` that disagrees with the Hive key
        // remainder is the orphan-bucket tell (`p:a::b::chap`
        // carrying embedded `chap`): reject the row instead of
        // re-scoping it into this profile. A matching or absent
        // embedded key exports under the real Hive key.
        final embedded = value['key'];
        if (embedded != null && embedded != legacyKey) {
          // Siklus269: embedded mismatch bawah kunci
          // bucket default segmen-kosong 3-segmen
          // (s::::chap / s::show::) juga kunci
          // identitas rusak dan dulu terlewat
          // diam-diam di continue ini, padahal
          // kunci sama embedded cocok fail-closed
          // siklus266 dan bucket default tak ambigu
          // (orphan berawalan p:). Mismatch semua
          // non-kosong + non-default orphan tidak
          // disentuh.
          final segments = legacyKey.split('::');
          if (profileId == kDefaultProfileId &&
              segments.length == 3 &&
              segments.any((segment) => segment.isEmpty)) {
            throw const TransferException(
              'damaged',
              'Some data on this device could not be read. '
              'Nothing was changed; start the transfer again.',
            );
          }
          continue;
        }
        // Siklus266: posisi Map sah-typed bawah kunci
        // segmen-kosong s::show:: / s::::chap juga
        // kunci identitas rusak dan dulu tereksport
        // utuh; fail-closed yang sama, embedded
        // mismatch orphan di atas + metadata tanpa ::
        // tidak disentuh.
        final segments = legacyKey.split('::');
        if (segments.length == 3 &&
            segments.any((segment) => segment.isEmpty)) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        // Siklus277: posisi Map kunci identitas
        // dengan pos/total/sentenceIndex hadir
        // tapi junk (non-int/negatif/pecahan)
        // atau read non-bool dulu tereksport lalu
        // dibersihkan diam-diam di payload (field
        // dibuang/di-clamp 0/truncate) sehingga
        // posisi rusak berpindah tampak sah;
        // produsen read_store hanya menulis
        // int >= 0 + read bool. Fail-closed yang
        // sama; posisi sah + metadata tanpa field
        // posisi tidak disentuh.
        final identityShaped = segments.length == 3 ||
            RegExp(r'^(bookmark:)?h:[0-9a-f]{32}$')
                .hasMatch(legacyKey);
        // Siklus287: pos/total/sentenceIndex di
        // atas max spec payload _pos 10000000 juga
        // fail-closed yang sama (payload clamp
        // diam-diam, sama read_history siklus284);
        // nilai persis max utuh.
        bool junkCount(String field) =>
            value.containsKey(field) &&
            !(value[field] is int &&
                (value[field] as int) >= 0 &&
                (value[field] as int) <= 10000000);
        if (identityShaped &&
            (junkCount('pos') ||
                junkCount('total') ||
                junkCount('sentenceIndex') ||
                (value.containsKey('read') &&
                    value['read'] is! bool) ||
                // Siklus283: isAdult junk non-bool
                // posisi identity-shaped juga
                // fail-closed yang sama (stamp merge
                // hanya bool true, payload _bool
                // drop diam-diam); bool/null/absen
                // utuh.
                (value.containsKey('isAdult') &&
                    value['isAdult'] != null &&
                    value['isAdult'] is! bool))) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        out.add({..._rowMap(value), 'key': legacyKey});
      } else {
        // Siklus258: posisi baca non-Map bawah kunci
        // identitas persis source::show::chapter dulu
        // terlewat per baris diam-diam (junk-row
        // keyed) sehingga ekspor tampak lengkap
        // padahal posisi rusak hilang. Fail-closed
        // yang sama; kunci metadata tanpa :: dan
        // kunci hashed/bookmark tidak disentuh.
        // Siklus259: posisi non-Map bawah kunci hashed
        // h:<md5> / bookmark:h:<md5> (bentuk produsen
        // read_store) juga junk-row yang dulu terlewat
        // karena tanpa ::; metadata tetap tidak
        // disentuh.
        // Siklus265: segmen-kosong s::show:: /
        // s::::chap juga kunci identitas rusak,
        // syarat non-empty dicabut hanya cabang
        // junk keyed ini; metadata tanpa :: +
        // excess-segmen orphan tidak disentuh.
        // Siklus270: junk posisi bawah namespace
        // identitas bookmark:/h: bentuk non-md5
        // (bookmark:xyz / bookmark: / h:xyz) juga
        // junk-row yang dulu terlewat karena regex
        // md5 persis; produsen hanya menulis
        // bookmark:h:<md5> + h:<md5>, metadata
        // tanpa prefix utuh.
        // Siklus273: junk posisi bucket default kunci
        // 2-segmen s::show juga junk-row yang dulu
        // terlewat diam-diam; bentuk list_status di
        // box read_positions, bucket default tak
        // ambigu. Non-default + metadata utuh.
        final segments = legacyKey.split('::');
        if (segments.length == 3 ||
            (profileId == kDefaultProfileId &&
                segments.length == 2) ||
            legacyKey.startsWith('h:') ||
            legacyKey.startsWith('bookmark:')) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
      }
    }
    return out;
  }

  /// Transferable snapshot of [profileId] on this device.
  /// [profiles]/[profilesKey] describe the receiver's profile list
  /// when this snapshot is the merge target.
  TransferSnapshot snapshot({
    required Map<String, dynamic> profile,
    List<Map<String, dynamic>> profiles = const [],
    String profilesKey = '',
    String? dataProfileId,
  }) {
    // Effective bucket: a signed-out guest's data lives under
    // kGuestProfileId even though the selected profile definition
    // is the account's default; exporting/importing through the
    // profile id would read/write the account bucket.
    final rawId = profile['id'];
    final profileId =
        dataProfileId ??
        (rawId is String && rawId.isNotEmpty ? rawId : kDefaultProfileId);
    // Siklus247: box sumber yang terbuka bertipe asing
    // (int/bool/List) dulu diam-diam kosong/terlewat sehingga
    // ekspor tampak lengkap padahal data hilang. Fail-closed
    // sebelum snapshot terbentuk; box tertutup tetap kosong
    // sah dan box sah terbaca persis.
    for (final name in [..._libraryBoxes, ...transferSettingsAllowlist.keys]) {
      if (Hive.isBoxOpen(name) && _openBox(name) == null) {
        throw const TransferException(
          'damaged',
          'Some data on this device could not be read. '
          'Nothing was changed; start the transfer again.',
        );
      }
    }
    // Siklus248: box bernilai Map yang terbuka Box<String>
    // lolos _openBox lalu barisnya diam-diam terlewat
    // sehingga ekspor tampak lengkap padahal data hilang.
    // Fail-closed yang sama; list_status String sah dan
    // settings campuran tidak disentuh.
    for (final name in const [
      'my_list',
      'watch_history',
      'read_history',
      'read_positions',
    ]) {
      if (_isStringBox(name)) {
        throw const TransferException(
          'damaged',
          'Some data on this device could not be read. '
          'Nothing was changed; start the transfer again.',
        );
      }
    }
    // Siklus249: simetri siklus248 - list_status bernilai
    // String yang terbuka Box<Map> lolos _openBox lalu
    // barisnya diam-diam terlewat sehingga ekspor tampak
    // lengkap padahal status hilang. Fail-closed yang sama;
    // Box<String>/dynamic/Object?/Object sah dan box
    // tertutup tidak disentuh.
    if (_isMapBox('list_status')) {
      throw const TransferException(
        'damaged',
        'Some data on this device could not be read. '
        'Nothing was changed; start the transfer again.',
      );
    }
    // Siklus250: settings box bertipe asing campuran -
    // tak ada settings allowlist bernilai Map, dan box
    // campuran (bool/int/number/List) yang terbuka
    // Box<String> kehilangan nilai non-String diam-diam
    // sehingga ekspor tampak lengkap padahal settings
    // hilang. Fail-closed yang sama; Box<String> box
    // all-String (locale/ui/search_view) dan
    // dynamic/Object?/Object sah tidak disentuh.
    for (final name in transferSettingsAllowlist.keys) {
      if (_isMapBox(name)) {
        throw const TransferException(
          'damaged',
          'Some data on this device could not be read. '
          'Nothing was changed; start the transfer again.',
        );
      }
    }
    for (final name in const [
      'playback_prefs',
      'theme_prefs',
      'reader_prefs',
      'nav_prefs',
    ]) {
      if (_isStringBox(name)) {
        throw const TransferException(
          'damaged',
          'Some data on this device could not be read. '
          'Nothing was changed; start the transfer again.',
        );
      }
    }
    final settings = <String, Map<String, dynamic>>{};
    for (final entry in transferSettingsAllowlist.entries) {
      final box = _openBox(entry.key);
      if (box == null) continue;
      final values = <String, dynamic>{};
      for (final key in entry.value) {
        final value = box.get(key);
        // Siklus251: nilai settings allowlist berbentuk asing
        // (Map/List selain nav tabs stringList, num
        // non-finite) di box dynamic dulu lolos snapshot lalu
        // dibersihkan diam-diam di payload sehingga ekspor
        // tampak lengkap padahal settings hilang/rusak.
        // Fail-closed yang sama; skalar sah + tabs sah
        // terbaca persis, box utuh tanpa reopen.
        // Siklus252: skalar salah-tipe per kunci (String di
        // kunci bool/number, bool/num di kunci string) juga
        // lolos lalu dibersihkan payload; fail-closed yang
        // sama dari spec tipe yang sama.
        if (value is Map ||
            (value is List &&
                !(entry.key == 'nav_prefs' &&
                    key == 'tabs' &&
                    value.every((item) => item is String))) ||
            (value is num && !value.isFinite) ||
            !transferSettingsScalarTypeMatches(entry.key, key, value)) {
          throw const TransferException(
            'damaged',
            'Some data on this device could not be read. '
            'Nothing was changed; start the transfer again.',
          );
        }
        if (value != null) values[key] = value;
      }
      if (values.isNotEmpty) settings[entry.key] = values;
    }
    final myList = _ownedRows('my_list', profileId, 'id');
    final history = _ownedRows('watch_history', profileId, 'showId');
    final readHistory = _ownedRows('read_history', profileId, 'showId');
    // Identities proven to belong to this bucket by an embedded
    // source/id pair; the proof ambiguous list-status remainders
    // need before they may export (see _ownedKeyed).
    final proofIdentities = <String>{
      for (final row in myList) '${row['sourceId']}::${row['id']}',
      for (final row in history) '${row['sourceId']}::${row['showId']}',
      for (final row in readHistory) '${row['sourceId']}::${row['showId']}',
    };
    return TransferSnapshot(
      profile: profile,
      myList: myList,
      history: history,
      readHistory: readHistory,
      readPositions: _ownedKeyed(
        'read_positions',
        profileId,
        statusOnly: false,
        profiles: profiles,
      ),
      listStatus: _ownedKeyed(
        'list_status',
        profileId,
        statusOnly: true,
        profiles: profiles,
        proofIdentities: proofIdentities,
      ),
      settings: settings,
      profiles: profiles,
      profilesKey: profilesKey,
      bucketId: profileId,
    );
  }

  // Siklus245: journal hanya sah sebagai Box<dynamic>/
  // Box<Object?>/Box<Object> (snapshot List + marker bool).
  // Box asing (int/bool) dulu bocor HiveError mentah dari
  // openBox ulang, Box<String>/Box<Map> lolos is Box lalu
  // put snapshot throw tipe dan applied:yes terbaca true.
  // Asing/bertipelain fail-closed TransferException
  // commit_failed zero-write box utuh tanpa reopen;
  // recoverPending menangkapnya dan tetap inert null.
  Future<Box> _journal() async {
    if (!Hive.isBoxOpen(journalBoxName)) {
      return Hive.openBox(journalBoxName);
    }
    for (final open in <Box Function()>[
      () => Hive.box<dynamic>(journalBoxName),
      () => Hive.box<Object?>(journalBoxName),
      () => Hive.box<Object>(journalBoxName),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    throw const TransferException(
      'commit_failed',
      'The transfer could not be saved. Nothing was changed.',
    );
  }

  String _appliedKey(String transferId) => 'applied:$transferId';
  String _pendingKey(String transferId) => 'pending:$transferId';

  /// True when this transfer id was already committed here.
  Future<bool> alreadyApplied(String transferId) async =>
      (await _journal()).containsKey(_appliedKey(transferId));

  /// A journal snapshot value must be plain Hive-shaped data:
  /// scalars, strings, and bounded lists/maps of the same. A
  /// crafted journal must not be able to write arbitrary objects
  /// (or unbounded structures) into a box during recovery.
  bool _validJournalValue(Object? value, int depth) {
    if (depth > 12) return false;
    if (value == null || value is bool) return true;
    if (value is num) return value.isFinite;
    if (value is String) return value.length <= 1048576;
    if (value is List) {
      return value.length <= 100000 &&
          value.every((item) => _validJournalValue(item, depth + 1));
    }
    if (value is Map) {
      return value.length <= 10000 &&
          value.entries.every(
            (entry) =>
                entry.key is String &&
                (entry.key as String).length <= 1024 &&
                _validJournalValue(entry.value, depth + 1),
          );
    }
    return false;
  }

  /// Whole-snapshot shape check, run before ANY rollback write:
  /// every entry must name an allowlisted writable box (never
  /// e.g. an auth/token box), a bounded key, a boolean `existed`,
  /// a plain-data value, and no box+key may repeat. One bad entry
  /// invalidates the snapshot as a whole, so recovery can never
  /// half-apply a crafted journal.
  /// Profile definitions currently stored under [key], for the
  /// legacy-id round-trip rule: only ids already here may appear
  /// in a written/restored list.
  Future<List<Map<String, dynamic>>> _existingProfiles(String key) async {
    try {
      final box = await _boxForWrite('viewer_profiles');
      final value = box.get(key);
      if (value is List) {
        return [
          for (final entry in value)
            if (entry is Map) Map<String, dynamic>.from(entry),
        ];
      }
    } catch (_) {
      // Unreadable profile box: no legacy id is proven existing.
    }
    return const [];
  }

  /// Every profile definition stored on this device, across
  /// owner keys: the context that tells a Kids bucket and a
  /// hashed long-id bucket from an invented bucket segment.
  Future<List<Map<String, dynamic>>> _allProfiles() async {
    final out = <Map<String, dynamic>>[];
    try {
      final box = await _boxForWrite('viewer_profiles');
      for (final key in box.keys) {
        if (key is String && key.startsWith('profiles:')) {
          out.addAll(await _existingProfiles(key));
        }
      }
    } catch (_) {
      // Unreadable profile box: no bucket is proven Kids/hashed.
    }
    return out;
  }

  bool _validJournalSnapshot(
    Object? snapshot, {
    Map<String, List<Map<String, dynamic>>> existingProfilesByKey = const {},
    List<Map<String, dynamic>> knownProfiles = const [],
  }) {
    if (snapshot is! List || snapshot.length > 200000) return false;
    final seen = <String>{};
    for (final entry in snapshot) {
      if (entry is! Map) return false;
      final boxName = entry['box'];
      final key = entry['key'];
      if (boxName is! String ||
          !writableBoxes.contains(boxName) ||
          key is! String ||
          key.isEmpty ||
          key.length > 1024 ||
          entry['existed'] is! bool ||
          !seen.add('$boxName\u0000$key')) {
        return false;
      }
      if (entry['existed'] == true &&
          !_validJournalValue(entry['value'], 0)) {
        return false;
      }
      // Per-box is not enough: the key itself and the value shape
      // must be ones a real commit could have snapshotted, so a
      // crafted journal cannot restore e.g. an external-player
      // package, a forged profile list, or a row into a Kids
      // bucket under a mismatched identity.
      if (!isValidJournalRestore(
        boxName,
        key,
        entry['value'],
        existed: entry['existed'] == true,
        existingProfiles: existingProfilesByKey[key] ?? const [],
        knownProfiles: knownProfiles,
        addedProfileId: entry['addedProfileId'] is String
            ? entry['addedProfileId'] as String
            : null,
      )) {
        return false;
      }
    }
    return true;
  }

  /// [_validJournalSnapshot] with the existing-profile context
  /// loaded, so a journal restoring a list that contains a
  /// pre-existing legacy profile validates, while one inventing
  /// a legacy id does not.
  Future<bool> _checkedJournalSnapshot(Object? snapshot) async {
    final byKey = <String, List<Map<String, dynamic>>>{};
    final known = await _allProfiles();
    if (snapshot is List) {
      for (final entry in snapshot) {
        if (entry is Map &&
            entry['box'] == 'viewer_profiles' &&
            entry['key'] is String) {
          byKey[entry['key'] as String] = await _existingProfiles(
            entry['key'] as String,
          );
          // Definitions the journal itself names (the previous
          // list) also identify Kids/hashed buckets its rows
          // restore into.
          final value = entry['value'];
          if (value is List) {
            known.addAll([
              for (final profile in value)
                if (profile is Map) Map<String, dynamic>.from(profile),
            ]);
          }
        }
      }
    }
    return _validJournalSnapshot(
      snapshot,
      existingProfilesByKey: byKey,
      knownProfiles: known,
    );
  }

  Future<void> _rollback(List<dynamic> snapshot) async {
    if (!await _checkedJournalSnapshot(snapshot)) {
      throw const FormatException('journal entry');
    }
    for (final entry in snapshot.reversed) {
      final record = Map<String, dynamic>.from(entry as Map);
      final box = await _boxForWrite(record['box'] as String);
      if (record['existed'] == true) {
        await box.put(record['key'], record['value']);
      } else {
        await box.delete(record['key']);
      }
    }
  }

  /// How many applied transfer ids the journal remembers for
  /// ack-lost idempotence. Older entries are pruned at commit and
  /// recovery time so the journal cannot grow without bound.
  static const int maxAppliedEntries = 64;

  Future<void> _pruneApplied(Box journal) async {
    final applied = <(String, int)>[];
    for (final key in journal.keys) {
      final name = '$key';
      if (!name.startsWith('applied:')) continue;
      final value = journal.get(name);
      final atMs = value is Map && value['atMs'] is num
          ? (value['atMs'] as num).toInt()
          : 0;
      applied.add((name, atMs));
    }
    if (applied.length <= maxAppliedEntries) return;
    applied.sort((a, b) => a.$2.compareTo(b.$2));
    for (final entry in applied.take(applied.length - maxAppliedEntries)) {
      await journal.delete(entry.$1);
    }
  }

  /// Rolls back every journal entry left by a crash mid-commit.
  /// Returns the last recovered transfer id, or null when nothing
  /// was pending. An entry whose commit actually finished (applied
  /// mark present) is simply cleared — and never blocks recovery of
  /// a later pending entry. Called at boot (after Hive is ready)
  /// and again when the transfer screen opens.
  /// In-flight recovery per journal box, shared across instances:
  /// boot recovery that times out must not become an orphan racing
  /// the transfer screen's (or a commit's) recovery — later
  /// callers join the same run instead of starting a second one.
  static final Map<String, Future<String?>> _recoveryInFlight = {};

  /// One serial lock per journal box, shared across instances:
  /// commit and recovery can never interleave, so a recovery that
  /// starts after a commit's pending journal lands cannot roll
  /// the commit back mid-flight, and two commits cannot snapshot
  /// over each other.
  static final Map<String, Future<void>> _locks = {};

  Future<T> _withLock<T>(Future<T> Function() body) async {
    final previous = _locks[journalBoxName] ?? Future<void>.value();
    final gate = Completer<void>();
    _locks[journalBoxName] = gate.future;
    try {
      await previous;
      return await body();
    } finally {
      gate.complete();
      if (identical(_locks[journalBoxName], gate.future)) {
        _locks.remove(journalBoxName);
      }
    }
  }

  Future<String?> recoverPending() {
    final running = _recoveryInFlight[journalBoxName];
    if (running != null) return running;
    final future = _withLock(_recoverPending);
    _recoveryInFlight[journalBoxName] = future;
    return future.whenComplete(() {
      if (identical(_recoveryInFlight[journalBoxName], future)) {
        _recoveryInFlight.remove(journalBoxName);
      }
    });
  }

  Future<String?> _recoverPending() async {
    final Box journal;
    try {
      journal = await _journal();
    } catch (_) {
      // Hive not ready yet (early boot / widget tests): nothing to
      // recover through this path; commit still fails loudly.
      return null;
    }
    String? recovered;
    for (final key in journal.keys.toList()) {
      final name = '$key';
      if (!name.startsWith('pending:')) continue;
      final transferId = name.substring('pending:'.length);
      try {
        if (journal.containsKey(_appliedKey(transferId))) {
          await journal.delete(name);
          continue;
        }
        final snapshot = journal.get(name);
        if (snapshot is! List) {
          // Corrupt journal entry: it cannot be rolled back, so
          // drop it without claiming a recovery, and never let it
          // block the entries behind it.
          await journal.delete(name);
          continue;
        }
        await _rollback(snapshot);
        await journal.delete(name);
        recovered = transferId;
      } catch (_) {
        // One damaged entry (bad shape, box failure) must not
        // block recovery of the rest. A shape-corrupt entry is
        // dropped unclaimed; an entry whose rollback failed for
        // another reason stays for the next attempt, which is
        // idempotent because it restores the same snapshot.
        try {
          final snapshot = journal.get(name);
          if (!await _checkedJournalSnapshot(snapshot)) {
            await journal.delete(name);
          }
        } catch (_) {
          // Journal itself unreadable; move on to the next entry.
        }
        continue;
      }
    }
    try {
      await _pruneApplied(journal);
    } catch (_) {
      // Pruning is housekeeping; recovery already happened.
    }
    return recovered;
  }

  Map<String, dynamic> _addedProfileMarker(
    Object? previous,
    Object? next,
  ) {
    Set<String> idsOf(Object? value) => {
      if (value is List)
        for (final entry in value)
          if (entry is Map && entry['id'] is String) entry['id'] as String,
    };
    final added = idsOf(next).difference(idsOf(previous));
    return added.length == 1
        ? {'addedProfileId': added.single}
        : const {};
  }

  /// Rolls [snapshot] back and clears the pending journal entry.
  /// If rollback itself fails, the pending entry stays so the
  /// next recovery run retries it (restoring the same snapshot
  /// is idempotent).
  Future<void> _rollbackAndClear(
    Box journal,
    String transferId,
    List<Map<String, dynamic>> snapshot,
  ) async {
    try {
      await _rollback(snapshot);
    } catch (_) {
      return;
    }
    try {
      await journal.delete(_pendingKey(transferId));
    } catch (_) {
      // Leftover pending with no applied mark: recovery retries
      // the same rollback, which is a no-op by then.
    }
  }

  /// Atomically commits [plan]. Returns true when applied now,
  /// false when this transfer id had already been applied.
  /// Any failure leaves the store exactly as before and rethrows.
  ///
  /// [revalidate], when given, runs INSIDE the commit lock after
  /// recovery, and again after the snapshot/journal write,
  /// immediately before the first write: the preview the user
  /// approved must still match current state at commit time, not
  /// merely when it was checked before queueing for the lock.
  /// Each key is also re-read right before its write and compared
  /// with the snapshot. Returning false (or a key that changed
  /// since the snapshot) refuses with `preview_stale`. Honest
  /// limit: the lock serializes transfer commits/recovery only,
  /// not other app writers, so a change landing between a key's
  /// re-read and its awaited put can still be overwritten; this
  /// narrows the TOCTOU window, it does not eliminate it.
  Future<bool> commitPlan(
    TransferMergePlan plan, {
    bool Function()? revalidate,
  }) => _withLock(() => _commitPlanLocked(plan, revalidate: revalidate));

  Future<bool> _commitPlanLocked(
    TransferMergePlan plan, {
    bool Function()? revalidate,
  }) async {
    // Never race a boot/screen recovery rollback: run it first,
    // inside the same lock so nothing interleaves with the commit.
    await _recoverPending();
    if (revalidate != null && !revalidate()) {
      throw const TransferException(
        'preview_stale',
        'Data on this device changed during review. '
        'Nothing was changed; start the transfer again.',
      );
    }
    // A plan may only write allowlisted box+key+value shapes,
    // however it was constructed; anything else is refused
    // before any snapshot.
    final existingByKey = <String, List<Map<String, dynamic>>>{};
    final knownProfiles = await _allProfiles();
    for (final write in plan.writes) {
      if (write.box == 'viewer_profiles') {
        existingByKey[write.key] = await _existingProfiles(write.key);
        // A profile this plan creates (e.g. a Kids or long-id
        // profile) identifies its own bucket for the row writes
        // landing in it.
        final value = write.value;
        if (value is List) {
          knownProfiles.addAll([
            for (final profile in value)
              if (profile is Map) Map<String, dynamic>.from(profile),
          ]);
        }
      }
    }
    if (plan.writes.any(
      (write) =>
          !writableBoxes.contains(write.box) ||
          !isValidTransferWrite(
            write.box,
            write.key,
            write.value,
            existingProfiles: existingByKey[write.key] ?? const [],
            knownProfiles: knownProfiles,
          ),
    )) {
      throw const TransferException(
        'commit_failed',
        'The transfer could not be saved. Nothing was changed.',
      );
    }
    final journal = await _journal();
    if (journal.containsKey(_appliedKey(plan.transferId))) return false;

    // Snapshot phase: resolve every box and record previous values
    // before the first write. A failure here aborts untouched.
    final snapshot = <Map<String, dynamic>>[];
    final boxes = <String, dynamic>{};
    final snapshotted = <String>{};
    for (final write in plan.writes) {
      final box = boxes[write.box] ??= await _boxForWrite(write.box);
      // One snapshot entry per box+key (the pre-commit value),
      // even if a plan writes the same key twice.
      if (!snapshotted.add('${write.box}\u0000${write.key}')) continue;
      final previous = box.get(write.key);
      snapshot.add({
        'box': write.box,
        'key': write.key,
        'existed': box.containsKey(write.key),
        'value': previous,
        // Record the one profile this plan adds, so a journal
        // restore may remove exactly that profile and no other.
        if (write.box == 'viewer_profiles')
          ..._addedProfileMarker(previous, write.value),
      });
    }
    await journal.put(_pendingKey(plan.transferId), snapshot);

    // Second revalidation, after the snapshot: state that moved
    // while boxes were resolved must refuse as stale before any
    // write lands.
    if (revalidate != null && !revalidate()) {
      try {
        await journal.delete(_pendingKey(plan.transferId));
      } catch (_) {
        // Leftover pending rolls back to the same snapshot.
      }
      throw const TransferException(
        'preview_stale',
        'Data on this device changed during review. '
        'Nothing was changed; start the transfer again.',
      );
    }

    var stale = false;
    try {
      final snapshotByKey = {
        for (final entry in snapshot)
          '${entry['box']}\u0000${entry['key']}': entry,
      };
      final written = <String>{};
      var step = 0;
      for (final write in plan.writes) {
        _faultInjector?.call(step++);
        final box = boxes[write.box];
        final tag = '${write.box}\u0000${write.key}';
        if (written.add(tag)) {
          // Per-key TOCTOU narrowing: the value about to be
          // overwritten must still be the snapshotted one.
          final entry = snapshotByKey[tag];
          final unchanged =
              entry != null &&
              box.containsKey(write.key) == (entry['existed'] == true) &&
              jsonEncode(box.get(write.key)) == jsonEncode(entry['value']);
          if (!unchanged) {
            stale = true;
            throw StateError('stale key');
          }
        }
        await box.put(write.key, write.value);
      }
    } catch (_) {
      await _rollbackAndClear(journal, plan.transferId, snapshot);
      if (stale) {
        throw const TransferException(
          'preview_stale',
          'Data on this device changed during review. '
          'Nothing was changed; start the transfer again.',
        );
      }
      throw const TransferException(
        'commit_failed',
        'The transfer could not be saved. Nothing was changed.',
      );
    }
    // Applied mark: if it cannot be written, the commit is NOT
    // durable-idempotent, so roll back and report failure
    // honestly instead of claiming success (or leaking a raw
    // storage error). A retry then applies cleanly.
    try {
      _faultInjector?.call(plan.writes.length);
      await journal.put(_appliedKey(plan.transferId), {
        'hash': plan.planHash,
        'atMs': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {
      await _rollbackAndClear(journal, plan.transferId, snapshot);
      throw const TransferException(
        'commit_failed',
        'The transfer could not be saved. Nothing was changed.',
      );
    }
    // Past the applied mark the commit stands: pending-cleanup or
    // pruning failure must not turn it into a reported failure.
    // Recovery clears a leftover pending entry when the applied
    // mark is present, and a retry is an idempotent no-op.
    try {
      _faultInjector?.call(plan.writes.length + 1);
      await journal.delete(_pendingKey(plan.transferId));
      await _pruneApplied(journal);
    } catch (_) {
      // Housekeeping only; the applied mark already landed.
    }
    return true;
  }

  /// Boxes a plan may write; exposed for tests and diagnostics.
  static List<String> get writableBoxes => [
    ..._libraryBoxes,
    'viewer_profiles',
    ...transferSettingsAllowlist.keys,
  ];
}
