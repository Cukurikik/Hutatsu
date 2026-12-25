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

  test('padded label trimmed exact, inner spacing kept', () async {
    final installed = await installedWith(<Object?>[
      {'package': 'org.videolan.vlc', 'label': '  VLC  ', 'known': '1'},
      {'package': 'org.xbmc.kodi', 'label': '\tMX Player\n', 'known': '0'},
    ]);
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
      (package: 'org.xbmc.kodi', label: 'MX Player', known: false),
    ]);
  });

  test('blank or mistyped label still falls back to package', () async {
    final installed = await installedWith(<Object?>[
      {'package': 'org.videolan.vlc', 'label': '   ', 'known': '1'},
      {'package': 'org.xbmc.kodi', 'label': 42, 'known': '0'},
      {'package': 'com.mxtech.videoplayer.ad', 'known': '1'},
    ]);
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'org.videolan.vlc', known: true),
      (package: 'org.xbmc.kodi', label: 'org.xbmc.kodi', known: false),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'com.mxtech.videoplayer.ad',
        known: true,
      ),
    ]);
  });
}
