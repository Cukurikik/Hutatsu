import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/builtin_librivox.dart';
import 'package:hutatsu/core/echo/echo_audio_download.dart';
import 'package:hutatsu/core/echo/echo_manager.dart';
import 'package:hutatsu/core/echo/echo_track.dart';

EchoTrack _chapter({String url = 'https://example.com/ch1.mp3'}) =>
    EchoTrack(
      extensionKey: builtinLibrivoxExtensionKey,
      id: 'section:1',
      title: '1. Chapter 1',
      artists: const ['Jane Austen'],
      album: 'Pride and Prejudice',
      trackJson: {'bookId': '253', 'streamUrl': url},
    );

void main() {
  late Directory dir;
  var fetches = 0;

  EchoAudioDownloadStore storeWith(List<int> bytes) =>
      EchoAudioDownloadStore(
        rootDir: () async => dir,
        fetch: (uri) async {
          fetches++;
          return Stream.fromIterable([bytes]);
        },
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('echo_dl_test');
    fetches = 0;
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test('download chapter MP3 -> record + file, no URL stored, '
      'reload lists it, delete removes file and record', () async {
    // ID3 header + payload: a plausible MP3 head.
    final mp3 = [0x49, 0x44, 0x33, 0x03, 0x00, ...List.filled(500, 7)];
    final store = storeWith(mp3);
    final record = await store.downloadTrack(_chapter());
    expect(record.bytes, mp3.length);
    expect(store.records, hasLength(1));
    expect(store.isDownloaded(_chapter()), isTrue);
    final file = File('${dir.path}/${record.fileName}');
    expect(await file.exists(), isTrue);
    expect(await file.length(), mp3.length);

    final index = await File('${dir.path}/index.json').readAsString();
    expect(index.contains('example.com'), isFalse);
    expect(index.contains('streamUrl'), isFalse);

    // Duplicate download does not refetch.
    await store.downloadTrack(_chapter());
    expect(fetches, 1);

    // A fresh store over the same directory lists the download.
    final reloaded = storeWith(mp3);
    await reloaded.load();
    expect(reloaded.records.single.title, '1. Chapter 1');

    await reloaded.delete(reloaded.records.single);
    expect(reloaded.records, isEmpty);
    expect(await file.exists(), isFalse);
    final afterDelete = storeWith(mp3);
    await afterDelete.load();
    expect(afterDelete.records, isEmpty);
  });

  test('non-MP3 response and non-LibriVox track are rejected '
      'with no partial file or record', () async {
    final html = utf8.encode('<html>not audio</html>');
    final store = storeWith(html);
    await expectLater(store.downloadTrack(_chapter()), throwsA(anything));
    expect(store.records, isEmpty);
    expect(
      dir.listSync().where((e) => e.path.endsWith('.part')),
      isEmpty,
    );

    const radio = EchoTrack(
      extensionKey: 'builtin@radio_browser',
      id: 'station:1',
      title: 'Radio',
      trackJson: {'streamUrl': 'https://example.com/live.mp3'},
    );
    expect(EchoAudioDownloadStore.canDownload(radio), isFalse);
    await expectLater(store.downloadTrack(radio), throwsA(anything));

    final cleartext = _chapter(url: 'http://example.com/ch1.mp3');
    expect(EchoAudioDownloadStore.canDownload(cleartext), isFalse);
  });

  test('record whose file vanished is dropped on load, index '
      'rewritten, orphan .part removed', () async {
    final mp3 = [0xFF, 0xFB, 0x90, ...List.filled(100, 3)];
    final store = storeWith(mp3);
    final record = await store.downloadTrack(_chapter());
    await File('${dir.path}/${record.fileName}').delete();
    // Interrupted download left behind by a killed process.
    final part = File('${dir.path}/deadbeef.mp3.part');
    await part.writeAsBytes(mp3);
    final reloaded = storeWith(mp3);
    await reloaded.load();
    expect(reloaded.records, isEmpty);
    expect(await part.exists(), isFalse);
    final index = jsonDecode(
      await File('${dir.path}/index.json').readAsString(),
    );
    expect(index, isEmpty);
  });

  test('downloaded chapter resolves offline to its local file',
      () async {
    final mp3 = [0x49, 0x44, 0x33, ...List.filled(64, 1)];
    final store = storeWith(mp3);
    final record = await store.downloadTrack(_chapter());
    final offlineTrack = record.toTrack(dir.path);
    expect(builtinLibrivoxOfflineFile(offlineTrack), isNotNull);

    final manager = EchoManager(
      dio: Dio(),
      identityLoaded: () => true,
      isGuest: () => true,
    );
    expect(
      manager.isTrackPlayable(offlineTrack, manager.currentProfileId),
      isTrue,
    );
    final streams = await manager.resolveStreams(offlineTrack);
    expect(streams.single.url, startsWith('file://'));
    expect(streams.single.url, contains(record.fileName));

    // After delete the same track is no longer playable offline.
    await store.delete(record);
    expect(
      manager.isTrackPlayable(offlineTrack, manager.currentProfileId),
      isFalse,
    );
    await expectLater(
      manager.resolveStreams(offlineTrack),
      throwsA(anything),
    );
  });
}
