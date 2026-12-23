// AY60: the dataSync torrent foreground service must implement
// onTimeout (Android 15 FGS dataSync timeout) and stop itself,
// or the system kills the app with a foreground-service timeout.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TorrentDownloadService handles onTimeout by stopping', () {
    final src = File(
      'android/app/src/main/kotlin/com/hutatsu/app/'
      'TorrentDownloadService.kt',
    ).readAsStringSync();
    expect(src, contains('override fun onTimeout'));
    final body = src.substring(src.indexOf('override fun onTimeout'));
    expect(body, contains('stopSelf()'));
    expect(body, contains('stopForeground'));
  });
}
