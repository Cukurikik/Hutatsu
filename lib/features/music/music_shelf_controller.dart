import 'package:flutter/foundation.dart';

import '../../core/echo/builtin_librivox.dart';
import '../../core/echo/builtin_radio.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_track.dart';
import '../../core/echo/music_library_store.dart';

/// State + loading logic for the music dashboard's built-in
/// shelves (radio, LibriVox) and search, extracted from the
/// dashboard State so shelf updates notify listeners instead
/// of rebuilding the whole dashboard. Loaders are read through
/// getters so a rebuilt dashboard widget's seams stay live;
/// manager/store are read through callbacks for the same
/// reason (registration can appear after initState).
class MusicShelfController extends ChangeNotifier {
  MusicShelfController({
    required Future<List<EchoTrack>> Function()? Function() radioLoader,
    required Future<List<EchoTrack>> Function(int offset)? Function()
    radioPageLoader,
    required Future<List<EchoTrack>> Function(String query)? Function()
    radioSearchLoader,
    required Future<List<EchoTrack>> Function(String query, int offset)?
    Function()
    radioSearchPageLoader,
    required Future<List<EchoTrack>> Function()? Function() librivoxLoader,
    required Future<List<EchoTrack>> Function(int offset)? Function()
    librivoxPageLoader,
    required Future<List<EchoTrack>> Function(String query)? Function()
    librivoxSearchLoader,
    required Future<List<EchoTrack>> Function(String query, int offset)?
    Function()
    librivoxSearchPageLoader,
    required EchoManager? Function() manager,
    required MusicLibraryStore? Function() store,
  }) : _radioLoader = radioLoader,
       _radioPageLoader = radioPageLoader,
       _radioSearchLoader = radioSearchLoader,
       _radioSearchPageLoader = radioSearchPageLoader,
       _librivoxLoader = librivoxLoader,
       _librivoxPageLoader = librivoxPageLoader,
       _librivoxSearchLoader = librivoxSearchLoader,
       _librivoxSearchPageLoader = librivoxSearchPageLoader,
       _managerOf = manager,
       _storeOf = store;

  final Future<List<EchoTrack>> Function()? Function() _radioLoader;
  final Future<List<EchoTrack>> Function(int offset)? Function()
  _radioPageLoader;
  final Future<List<EchoTrack>> Function(String query)? Function()
  _radioSearchLoader;
  final Future<List<EchoTrack>> Function(String query, int offset)? Function()
  _radioSearchPageLoader;
  final Future<List<EchoTrack>> Function()? Function() _librivoxLoader;
  final Future<List<EchoTrack>> Function(int offset)? Function()
  _librivoxPageLoader;
  final Future<List<EchoTrack>> Function(String query)? Function()
  _librivoxSearchLoader;
  final Future<List<EchoTrack>> Function(String query, int offset)? Function()
  _librivoxSearchPageLoader;
  final EchoManager? Function() _managerOf;
  final MusicLibraryStore? Function() _storeOf;

  var _disposed = false;

  List<EchoTrack> _radioStations = const [];
  var _radioLoading = false;
  var _radioFailed = false;
  var _radioHasMore = false;
  var _radioLoadingMore = false;
  var _radioMoreFailed = false;
  var _radioOffset = 0;
  List<EchoTrack> _librivoxBooks = const [];
  var _librivoxLoading = false;
  var _librivoxFailed = false;
  var _librivoxHasMore = false;
  var _librivoxLoadingMore = false;
  var _librivoxMoreFailed = false;
  List<EchoTrack> _searchResults = const [];
  var _searching = false;
  var _searched = false;
  var _searchFailed = false;
  var _searchedQuery = '';
  var _searchRadioOffset = 0;
  var _searchRadioHasMore = false;
  var _searchRadioLoadingMore = false;
  var _searchRadioMoreFailed = false;
  var _searchLibrivoxOffset = 0;
  var _searchLibrivoxHasMore = false;
  var _searchLibrivoxLoadingMore = false;
  var _searchLibrivoxMoreFailed = false;

  List<EchoTrack> get radioStations => _radioStations;
  bool get radioLoading => _radioLoading;
  bool get radioFailed => _radioFailed;
  bool get radioHasMore => _radioHasMore;
  bool get radioLoadingMore => _radioLoadingMore;
  bool get radioMoreFailed => _radioMoreFailed;
  List<EchoTrack> get librivoxBooks => _librivoxBooks;
  bool get librivoxLoading => _librivoxLoading;
  bool get librivoxFailed => _librivoxFailed;
  bool get librivoxHasMore => _librivoxHasMore;
  bool get librivoxLoadingMore => _librivoxLoadingMore;
  bool get librivoxMoreFailed => _librivoxMoreFailed;
  List<EchoTrack> get searchResults => _searchResults;
  bool get searching => _searching;
  bool get searched => _searched;
  bool get searchFailed => _searchFailed;
  bool get searchRadioHasMore => _searchRadioHasMore;
  bool get searchRadioLoadingMore => _searchRadioLoadingMore;
  bool get searchRadioMoreFailed => _searchRadioMoreFailed;
  bool get searchLibrivoxHasMore => _searchLibrivoxHasMore;
  bool get searchLibrivoxLoadingMore => _searchLibrivoxLoadingMore;
  bool get searchLibrivoxMoreFailed => _searchLibrivoxMoreFailed;

  /// Gate/profile changed: search results captured under the
  /// old context are cleared, never surfaced under the new
  /// one. Shelf contents themselves stay (they are public
  /// built-in catalogs, re-filtered on rebuild).
  void clearSearch() {
    _update(() {
      _searchResults = const [];
      _searched = false;
      _searchedQuery = '';
      _searchRadioHasMore = false;
      _searchRadioMoreFailed = false;
      _searchLibrivoxHasMore = false;
      _searchLibrivoxMoreFailed = false;
    });
  }

  void _update(void Function() mutate) {
    mutate();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Built-in radio (P0): real stations with zero input, so
  /// a fresh install / guest / no-extension dashboard still
  /// has playable audio. Failure is honest + retryable.
  Future<void> loadRadio({bool force = false}) async {
    if (_radioLoading) return;
    if (_radioStations.isNotEmpty && !force) return;
    _update(() {
      _radioLoading = true;
      _radioFailed = false;
    });
    try {
      final stations = await (_radioLoader() ?? fetchBuiltinRadioStations)();
      if (_disposed) return;
      _update(() {
        _radioStations = stations;
        _radioLoading = false;
        _radioOffset = builtinRadioRawPageSize;
        _radioHasMore = stations.isNotEmpty;
        _radioMoreFailed = false;
      });
    } catch (_) {
      if (_disposed) return;
      _update(() {
        _radioLoading = false;
        _radioFailed = true;
      });
    }
  }

  /// Appends the next top-voted radio page. The offset
  /// advances by the raw page size (most stations are
  /// cleartext and dropped), overlaps dedupe away, and an
  /// empty page ends the shelf. Failure keeps the loaded
  /// stations and offers retry on the same button.
  Future<void> loadMoreRadio() async {
    if (_radioLoadingMore || !_radioHasMore) return;
    _update(() {
      _radioLoadingMore = true;
      _radioMoreFailed = false;
    });
    try {
      final page =
          await (_radioPageLoader() ??
              (offset) =>
                  fetchBuiltinRadioStations(offset: offset))(_radioOffset);
      if (_disposed) return;
      _update(() {
        _radioStations = mergeBuiltinRadioStations(_radioStations, page);
        _radioOffset += builtinRadioRawPageSize;
        _radioLoadingMore = false;
        _radioHasMore = page.isNotEmpty;
      });
    } catch (_) {
      if (_disposed) return;
      _update(() {
        _radioLoadingMore = false;
        _radioMoreFailed = true;
      });
    }
  }

  /// Built-in LibriVox (P0): real audiobooks with zero
  /// input beside the radio shelf. Failure is honest +
  /// retryable, never a silent empty shelf.
  Future<void> loadLibrivox({bool force = false}) async {
    if (_librivoxLoading) return;
    if (_librivoxBooks.isNotEmpty && !force) return;
    _update(() {
      _librivoxLoading = true;
      _librivoxFailed = false;
    });
    try {
      final books = await (_librivoxLoader() ?? fetchBuiltinLibrivoxBooks)();
      if (_disposed) return;
      _update(() {
        _librivoxBooks = books;
        _librivoxLoading = false;
        _librivoxHasMore = books.length >= builtinLibrivoxPageSize;
        _librivoxMoreFailed = false;
      });
    } catch (_) {
      if (_disposed) return;
      _update(() {
        _librivoxLoading = false;
        _librivoxFailed = true;
      });
    }
  }

  /// Appends the next LibriVox catalog page. The offset is
  /// the shelf size, overlaps dedupe away, and a short or
  /// empty page ends the shelf. Failure keeps the loaded
  /// books and offers retry on the same button.
  Future<void> loadMoreLibrivox() async {
    if (_librivoxLoadingMore || !_librivoxHasMore) return;
    _update(() {
      _librivoxLoadingMore = true;
      _librivoxMoreFailed = false;
    });
    try {
      final page =
          await (_librivoxPageLoader() ??
              (offset) => fetchBuiltinLibrivoxBooks(offset: offset))(
            _librivoxBooks.length,
          );
      if (_disposed) return;
      _update(() {
        _librivoxBooks = mergeBuiltinLibrivoxBooks(_librivoxBooks, page);
        _librivoxLoadingMore = false;
        _librivoxHasMore = page.length >= builtinLibrivoxPageSize;
      });
    } catch (_) {
      if (_disposed) return;
      _update(() {
        _librivoxLoadingMore = false;
        _librivoxMoreFailed = true;
      });
    }
  }

  Future<void> search(String rawQuery) async {
    final query = rawQuery.trim();
    if (_searching) return;
    if (query.isEmpty) {
      _update(() {
        _searchResults = const [];
        _searched = false;
        _searchFailed = false;
        _searchedQuery = '';
        _searchRadioHasMore = false;
        _searchRadioMoreFailed = false;
        _searchLibrivoxHasMore = false;
        _searchLibrivoxMoreFailed = false;
      });
      return;
    }
    _update(() {
      _searching = true;
      _searchFailed = false;
    });
    // Extension search and built-in radio search run side by
    // side: a fresh install / guest with no extension enabled
    // must still find playable stations from the visible
    // search box instead of a dead control. One side failing
    // never hides the other side's real results; both failing
    // is reported honestly, not as "no tracks".
    var failed = false;
    final merged = <EchoTrack>[];
    final seen = <String>{};
    void addAll(List<EchoTrack> tracks) {
      for (final track in tracks) {
        if (seen.add('${track.extensionKey}:${track.id}')) {
          merged.add(track);
        }
      }
    }

    final manager = _managerOf();
    if (manager != null) {
      try {
        addAll(await manager.search(query));
      } catch (_) {
        failed = true;
      }
    }
    var radioSearchCount = 0;
    try {
      final radioResults =
          await (_radioSearchLoader() ?? searchBuiltinRadioStations)(query);
      radioSearchCount = radioResults.length;
      addAll(radioResults);
    } catch (_) {
      // Local shelf matches still count as a result; only a
      // total miss with a failure is an error state.
      addAll(filterBuiltinRadioStations(_radioStations, query));
      if (merged.isEmpty) failed = true;
    }
    var librivoxSearchCount = 0;
    try {
      final librivoxResults =
          await (_librivoxSearchLoader() ?? searchBuiltinLibrivoxBooks)(query);
      librivoxSearchCount = librivoxResults.length;
      addAll(librivoxResults);
      if (merged.isNotEmpty) failed = false;
    } catch (_) {
      addAll(filterBuiltinLibrivoxBooks(_librivoxBooks, query));
      if (merged.isEmpty) failed = true;
    }
    if (_disposed) return;
    _update(() {
      _searchResults = merged;
      _searched = true;
      _searching = false;
      _searchFailed = failed && merged.isEmpty;
      _searchedQuery = query;
      _searchRadioOffset = builtinRadioRawPageSize;
      // A non-empty first raw page can hide later matches
      // (most matches are cleartext and dropped); an empty
      // next page ends the list honestly.
      _searchRadioHasMore = radioSearchCount > 0;
      _searchRadioMoreFailed = false;
      _searchLibrivoxOffset = builtinLibrivoxSearchPageSize;
      // A full first page can hide later title matches
      // (verified live: ^the/^adventures page past 60 books);
      // a short next page ends the list honestly.
      _searchLibrivoxHasMore =
          librivoxSearchCount >= builtinLibrivoxSearchPageSize;
      _searchLibrivoxMoreFailed = false;
    });
    final store = _storeOf();
    if (store != null) {
      for (final track in merged) {
        store.rememberSessionTrack(track);
      }
    }
  }

  /// Appends the next radio search page for the searched
  /// query. Offset advances by the raw page size, duplicates
  /// already in the results are dropped, and a failure keeps
  /// the current results with Retry on the same button.
  Future<void> loadMoreSearchRadio() async {
    if (_searchRadioLoadingMore || !_searchRadioHasMore) return;
    final query = _searchedQuery;
    if (query.isEmpty) return;
    _update(() {
      _searchRadioLoadingMore = true;
      _searchRadioMoreFailed = false;
    });
    try {
      final page =
          await (_radioSearchPageLoader() ??
              (q, offset) => searchBuiltinRadioStations(q, offset: offset))(
            query,
            _searchRadioOffset,
          );
      if (_disposed || query != _searchedQuery) return;
      final seen = {
        for (final t in _searchResults) '${t.extensionKey}:${t.id}',
      };
      _update(() {
        _searchResults = [
          ..._searchResults,
          for (final t in page)
            if (seen.add('${t.extensionKey}:${t.id}')) t,
        ];
        _searchRadioOffset += builtinRadioRawPageSize;
        _searchRadioLoadingMore = false;
        _searchRadioHasMore = page.isNotEmpty;
      });
      final store = _storeOf();
      if (store != null) {
        for (final track in page) {
          store.rememberSessionTrack(track);
        }
      }
    } catch (_) {
      if (_disposed || query != _searchedQuery) return;
      _update(() {
        _searchRadioLoadingMore = false;
        _searchRadioMoreFailed = true;
      });
    }
  }

  /// Appends the next LibriVox search page for the searched
  /// query. Offset advances by the search page size,
  /// duplicates already in the results are dropped, and a
  /// failure keeps the current results with Retry on the
  /// same button.
  Future<void> loadMoreSearchLibrivox() async {
    if (_searchLibrivoxLoadingMore || !_searchLibrivoxHasMore) {
      return;
    }
    final query = _searchedQuery;
    if (query.isEmpty) return;
    _update(() {
      _searchLibrivoxLoadingMore = true;
      _searchLibrivoxMoreFailed = false;
    });
    try {
      final page =
          await (_librivoxSearchPageLoader() ??
              (q, offset) => searchBuiltinLibrivoxBooks(q, offset: offset))(
            query,
            _searchLibrivoxOffset,
          );
      if (_disposed || query != _searchedQuery) return;
      final seen = {
        for (final t in _searchResults) '${t.extensionKey}:${t.id}',
      };
      _update(() {
        _searchResults = [
          ..._searchResults,
          for (final t in page)
            if (seen.add('${t.extensionKey}:${t.id}')) t,
        ];
        _searchLibrivoxOffset += builtinLibrivoxSearchPageSize;
        _searchLibrivoxLoadingMore = false;
        _searchLibrivoxHasMore = page.length >= builtinLibrivoxSearchPageSize;
      });
      final store = _storeOf();
      if (store != null) {
        for (final track in page) {
          store.rememberSessionTrack(track);
        }
      }
    } catch (_) {
      if (_disposed || query != _searchedQuery) return;
      _update(() {
        _searchLibrivoxLoadingMore = false;
        _searchLibrivoxMoreFailed = true;
      });
    }
  }
}
