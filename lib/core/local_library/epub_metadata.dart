import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../storage/profile_key_value_store.dart';

/// AY20 (gabung AY61): EPUB metadata from the book's own OPF, and
/// per-profile reading progress for local books.
///
/// The local library stored only the file name a book was imported
/// under; title/author/language/cover inside the EPUB were never
/// read, and there was no progress record at all. Parsing here is
/// bounded and fail-soft: a hostile or broken EPUB yields null,
/// never a crash and never a path outside the archive. The import
/// validator (local_book_validator) still gates what may be stored;
/// this module only reads metadata from bytes already accepted.

/// Metadata read from an EPUB's OPF package document.
class EpubMetadata {
  const EpubMetadata({
    this.title,
    this.creators = const [],
    this.language,
    this.identifier,
    this.coverHref,
    this.spineCount = 0,
  });

  final String? title;
  final List<String> creators;

  /// dc:language as written in the OPF, or null when absent.
  final String? language;
  final String? identifier;

  /// Archive path of the cover image (resolved against the OPF
  /// directory), or null when the book declares none.
  final String? coverHref;

  /// Number of spine itemrefs (reading-order documents).
  final int spineCount;
}

const int _maxContainerBytes = 64 * 1024;
const int _maxOpfBytes = 2 * 1024 * 1024;

bool _isSafeArchivePath(String path) {
  if (path.isEmpty || path.startsWith('/') || path.contains('\\')) {
    return false;
  }
  return path
      .split('/')
      .every((segment) => segment.isNotEmpty && segment != '..' && segment != '.');
}

String? _resolveHref(String opfPath, String href) {
  final clean = href.split('#').first.split('?').first;
  if (clean.isEmpty) return null;
  final decoded = Uri.decodeComponent(clean);
  final dir = opfPath.contains('/')
      ? opfPath.substring(0, opfPath.lastIndexOf('/'))
      : '';
  final joined = dir.isEmpty ? decoded : '$dir/$decoded';
  // Normalize . and .. segments without ever escaping the root.
  final parts = <String>[];
  for (final segment in joined.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (parts.isEmpty) return null;
      parts.removeLast();
    } else {
      parts.add(segment);
    }
  }
  final resolved = parts.join('/');
  return _isSafeArchivePath(resolved) ? resolved : null;
}

Iterable<XmlElement> _byLocalName(XmlNode root, String local) =>
    root.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == local);

String? _firstText(XmlNode root, String local) {
  for (final element in _byLocalName(root, local)) {
    final text = element.innerText.trim();
    if (text.isNotEmpty) return text;
  }
  return null;
}

/// Parses [bytes] as an EPUB and reads its OPF metadata, or null
/// when the container/OPF is missing, oversized, unsafe or broken.
EpubMetadata? parseEpubMetadata(List<int> bytes) {
  if (bytes.isEmpty) return null;
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    return null;
  }
  ArchiveFile? entry(String name) {
    for (final file in archive.files) {
      if (file.name == name) return file;
    }
    return null;
  }

  String? readText(String name, int cap) {
    final file = entry(name);
    if (file == null || file.size > cap) return null;
    try {
      return utf8.decode(file.content as List<int>);
    } catch (_) {
      return null;
    }
  }

  final containerXml = readText('META-INF/container.xml', _maxContainerBytes);
  if (containerXml == null) return null;
  final String? opfPath;
  try {
    final container = XmlDocument.parse(containerXml);
    opfPath = _byLocalName(container, 'rootfile')
        .map((e) => e.getAttribute('full-path'))
        .whereType<String>()
        .firstOrNull;
  } catch (_) {
    return null;
  }
  if (opfPath == null ||
      !_isSafeArchivePath(opfPath) ||
      !opfPath.toLowerCase().endsWith('.opf')) {
    return null;
  }
  final opfXml = readText(opfPath, _maxOpfBytes);
  if (opfXml == null) return null;
  final XmlDocument opf;
  try {
    opf = XmlDocument.parse(opfXml);
  } catch (_) {
    return null;
  }

  // Cover: EPUB3 properties="cover-image" wins; EPUB2
  // <meta name="cover" content="id"> is the fallback.
  String? coverHref;
  final manifestItems = _byLocalName(opf, 'item').toList();
  for (final item in manifestItems) {
    final properties = item.getAttribute('properties') ?? '';
    if (properties.split(RegExp(r'\s+')).contains('cover-image')) {
      final href = item.getAttribute('href');
      if (href != null) coverHref = _resolveHref(opfPath, href);
      break;
    }
  }
  if (coverHref == null) {
    final coverId = _byLocalName(opf, 'meta')
        .where((e) => e.getAttribute('name') == 'cover')
        .map((e) => e.getAttribute('content'))
        .whereType<String>()
        .firstOrNull;
    if (coverId != null) {
      for (final item in manifestItems) {
        if (item.getAttribute('id') == coverId) {
          final href = item.getAttribute('href');
          if (href != null) coverHref = _resolveHref(opfPath, href);
          break;
        }
      }
    }
  }

  return EpubMetadata(
    title: _firstText(opf, 'title'),
    creators: [
      for (final e in _byLocalName(opf, 'creator'))
        if (e.innerText.trim().isNotEmpty) e.innerText.trim(),
    ],
    language: _firstText(opf, 'language'),
    identifier: _firstText(opf, 'identifier'),
    coverHref: coverHref,
    spineCount: _byLocalName(opf, 'itemref').length,
  );
}

/// Reading progress for one local book under one profile.
class EpubProgress {
  const EpubProgress({
    required this.bookId,
    required this.spineIndex,
    required this.fraction,
    required this.updatedAtEpochMs,
  });

  final String bookId;

  /// Spine document index, >= 0.
  final int spineIndex;

  /// Overall fraction read, clamped to 0..1 on save/load.
  final double fraction;
  final int updatedAtEpochMs;

  EpubProgress clamped() => EpubProgress(
        bookId: bookId,
        spineIndex: spineIndex < 0 ? 0 : spineIndex,
        fraction: fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0,
        updatedAtEpochMs: updatedAtEpochMs,
      );

  Map<String, Object?> toMap() => {
        'bookId': bookId,
        'spineIndex': spineIndex,
        'fraction': fraction,
        'updatedAtEpochMs': updatedAtEpochMs,
      };

  static EpubProgress? tryFromMap(Object? raw) {
    if (raw is! Map) return null;
    final bookId = raw['bookId'];
    final spineIndex = raw['spineIndex'];
    final fraction = raw['fraction'];
    final updatedAt = raw['updatedAtEpochMs'];
    if (bookId is! String ||
        spineIndex is! int ||
        fraction is! num ||
        updatedAt is! int) {
      return null;
    }
    return EpubProgress(
      bookId: bookId,
      spineIndex: spineIndex,
      fraction: fraction.toDouble(),
      updatedAtEpochMs: updatedAt,
    ).clamped();
  }
}

/// Per-profile EPUB progress. Incognito never writes.
class EpubProgressStore {
  EpubProgressStore(this._store);

  final ProfileKeyValueStore _store;

  String _key(String ownerKey, String profileId, String bookId) =>
      profileScopedKey(
        namespace: 'epub_progress',
        ownerKey: ownerKey,
        profileId: profileId,
        suffix: bookId,
      );

  Future<bool> save({
    required String ownerKey,
    required String profileId,
    required bool incognito,
    required EpubProgress progress,
  }) async {
    if (progress.bookId.trim().isEmpty ||
        !canPersistForProfile(
            ownerKey: ownerKey, profileId: profileId, incognito: incognito)) {
      return false;
    }
    await _store.write(
      _key(ownerKey, profileId, progress.bookId),
      jsonEncode(progress.clamped().toMap()),
    );
    return true;
  }

  /// Profile-deletion purge: every progress row of this
  /// owner+profile dies, whatever book suffix it carries. The
  /// hashed key prefix is recomputed from the identity the
  /// delete path knows; a store that cannot enumerate keys
  /// purges nothing and says so (false), never a silent pass.
  Future<bool> purgeProfile({
    required String ownerKey,
    required String profileId,
  }) async {
    if (ownerKey.trim().isEmpty || profileId.trim().isEmpty) {
      return false;
    }
    final store = _store;
    if (store is! ProfileKeyLister) return false;
    final lister = store as ProfileKeyLister;
    final prefix = '${_key(ownerKey, profileId, '')}:';
    try {
      for (final key in await lister.keys()) {
        if (key.startsWith(prefix)) await store.delete(key);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<EpubProgress?> load({
    required String ownerKey,
    required String profileId,
    required String bookId,
  }) async {
    if (ownerKey.trim().isEmpty ||
        profileId.trim().isEmpty ||
        bookId.trim().isEmpty) {
      return null;
    }
    final raw = await _store.read(_key(ownerKey, profileId, bookId));
    if (raw == null || raw.isEmpty) return null;
    try {
      return EpubProgress.tryFromMap(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }
}
