import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/video_destination.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('jarum161 videoDestination untrusted location fail-closed', () {
    test('whitespace/relative/traversal/foreign scheme stay private', () {
      for (final loc in [
        '   ',
        'Movies',
        '../Movies',
        '/storage/../data',
        'https://example.com/Movies',
        'file:///storage/1234-ABCD',
        'CONTENT://tree/primary%3AMovies',
        '/',
      ]) {
        expect(
          videoDestination(keepPrivate: false, locationUri: ResourceUri(loc)),
          VideoDestination.privateStorage,
          reason: loc,
        );
      }
    });

    test('bare or authority-less content uri stays private', () {
      for (final loc in ['content://', 'content:///tree', 'content:// ']) {
        expect(
          videoDestination(keepPrivate: false, locationUri: ResourceUri(loc)),
          VideoDestination.privateStorage,
          reason: loc,
        );
      }
    });

    test('valid saf tree and volume path unchanged', () {
      expect(
        videoDestination(
          keepPrivate: false,
          locationUri: ResourceUri('content://com.android.externalstorage.documents/tree/primary%3AMovies'),
        ),
        VideoDestination.safTree,
      );
      expect(
        videoDestination(
          keepPrivate: false,
          locationUri: ResourceUri('/storage/1234-ABCD/Android/data/app/files'),
        ),
        VideoDestination.detectedVolume,
      );
    });

    test('empty stays public and keepPrivate still wins', () {
      expect(
        videoDestination(keepPrivate: false, locationUri: ResourceUri('')),
        VideoDestination.publicDownloads,
      );
      expect(
        videoDestination(keepPrivate: true, locationUri: ResourceUri('/storage/1234-ABCD')),
        VideoDestination.privateStorage,
      );
    });
  });
}
