import '../tracker/tracker_avatar_url.dart';

/// S82/S90: avatar viewer AniList memakai SATU definisi
/// bersama [cleanAvatarUrl] (tracker_avatar_url.dart) —
/// sebelumnya file ini menyalin pola yang sama persis dan
/// keduanya bisa drift celah bidi/format. Dipakai store
/// (getter/save/export/import) dan api viewer().
String? cleanAniListAvatarUrl(dynamic v) => cleanAvatarUrl(v);
