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

  test('mistyped known flag fails closed to unknown, row kept', () async {
    final installed = await installedWith(<Object?>[
      {'package': 'com.example.zero', 'label': 'Zero', 'known': 0},
      {'package': 'com.example.false', 'label': 'False', 'known': false},
      {'package': 'com.example.blank', 'label': 'Blank', 'known': ''},
      {'package': 'com.example.word', 'label': 'Word', 'known': 'yes'},
    ]);
    expect(installed, [
      (package: 'com.example.zero', label: 'Zero', known: false),
      (package: 'com.example.false', label: 'False', known: false),
      (package: 'com.example.blank', label: 'Blank', known: false),
      (package: 'com.example.word', label: 'Word', known: false),
    ]);
  });

  test('known 1, known 0 and absent flag keep exact meaning', () async {
    final installed = await installedWith(<Object?>[
      {'package': 'org.videolan.vlc', 'label': 'VLC', 'known': '1'},
      {'package': 'com.example.other', 'label': 'Other', 'known': '0'},
      {'package': 'org.xbmc.kodi', 'label': 'Kodi'},
    ]);
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
      (package: 'com.example.other', label: 'Other', known: false),
      (package: 'org.xbmc.kodi', label: 'Kodi', known: true),
    ]);
  });
}
