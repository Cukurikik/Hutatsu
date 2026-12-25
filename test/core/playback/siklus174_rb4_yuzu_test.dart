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

  test('whitespace-only package drops alone, valid rows kept', () async {
    final installed = await installedWith(<Object?>[
      {'package': '   ', 'label': 'Ghost', 'known': '1'},
      {'package': '\t\n', 'known': '1'},
      {'package': 'org.videolan.vlc', 'label': 'VLC', 'known': '1'},
    ]);
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
    ]);
  });

  test('padded package trimmed exact, label fallback uses trimmed', () async {
    final installed = await installedWith(<Object?>[
      {'package': '  org.xbmc.kodi  ', 'known': '0'},
      {'package': ' com.mxtech.videoplayer.ad ', 'label': 'MX', 'known': '1'},
    ]);
    expect(installed, [
      (package: 'org.xbmc.kodi', label: 'org.xbmc.kodi', known: false),
      (package: 'com.mxtech.videoplayer.ad', label: 'MX', known: true),
    ]);
  });
}
