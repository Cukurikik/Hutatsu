import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/external_player.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('hutatsu/external_player');

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<List<({String package, String label, bool known})>> installedWith(
    Object? result,
  ) {
    messenger.setMockMethodCallHandler(channel, (call) async => result);
    return ExternalPlayer(platform: const PlatformInfo.android()).installed();
  }

  test('duplicate package rows drop, first known row wins', () async {
    final installed = await installedWith(<Object?>[
      {'package': 'org.videolan.vlc', 'label': 'VLC', 'known': '1'},
      {'package': 'org.videolan.vlc', 'label': 'VLC other', 'known': '0'},
      {'package': '  org.videolan.vlc  ', 'label': 'VLC padded', 'known': '0'},
      {'package': 'org.xbmc.kodi', 'label': 'Kodi', 'known': '0'},
    ]);
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
      (package: 'org.xbmc.kodi', label: 'Kodi', known: false),
    ]);
  });

  test('distinct packages keep producer order exact', () async {
    final installed = await installedWith(<Object?>[
      {'package': 'org.xbmc.kodi', 'label': 'Kodi', 'known': '0'},
      {'package': 'org.videolan.vlc', 'label': 'VLC', 'known': '1'},
    ]);
    expect(installed, [
      (package: 'org.xbmc.kodi', label: 'Kodi', known: false),
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
    ]);
  });
}
