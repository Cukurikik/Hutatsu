import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// AY11 gate (RB4 siklus40): the chapter/video notification
/// prompt difference is deliberate, not an oversight. Video
/// manual downloads prompt because the foreground service
/// shows a progress notification; chapters are foreground-
/// only with no OS notification surface, so a manual chapter
/// download must not ask for a permission nothing uses.
/// Adding a chapter OS notification means flipping this gate
/// consciously and prompting manual-only at enqueue.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('chapter downloader has no OS notification surface', () {
    final chapter = read('lib/core/download/chapter_downloader.dart');
    expect(chapter, contains('AY11: a manual chapter download'));
    expect(chapter, isNot(contains('Permission.notification')));
    expect(chapter, isNot(contains('permission_handler')));
    expect(chapter, isNot(contains('FlutterLocalNotifications')));
    expect(chapter, isNot(contains('NotificationService')));
    expect(chapter, isNot(contains('configureNotification')));
  });

  test('video engine still prompts manual-only', () {
    final video = read('lib/core/download/download_manager.dart');
    expect(video, contains('notificationPermissionRequester'));
    expect(video, contains('Only ever called for a MANUAL download'));
  });
}
