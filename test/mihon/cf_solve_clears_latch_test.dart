import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mihon/mihon_extension_service.dart';
import 'package:hutatsu/core/provider/cf_solve_needed.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The native ecosystems (CloudStream, Aniyomi, Mihon) all solve Cloudflare
/// through [MihonExtensionService.solveCloudflare]. It used to leave the
/// `CfSolveNeeded` latch set, so the resolver and matcher went on skipping a
/// source the user had just solved — for the rest of the app's life, since the
/// latch is in-memory and nothing else clears it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('zangetsu/mihon');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => CfSolveNeeded.clear(HostName('animepahe.pw')));
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    CfSolveNeeded.clear(HostName('animepahe.pw'));
  });

  test('a completed solve lifts the latch for that host', () async {
    CfSolveNeeded.needsSolve(
      HostName('animepahe.pw'),
      WebUrl('https://animepahe.pw/api?m=search&q=x'),
      sourceId: SourceId('cs:AnimePahe'),
    );
    expect(CfSolveNeeded.sourceFlagged(SourceId('cs:AnimePahe')), isTrue);

    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'solveCloudflare');
      return null; // native resolves when the solve screen closes
    });

    await MihonExtensionService.solveCloudflare(
      WebUrl('https://animepahe.pw/api?m=search&q=x'),
    );

    expect(CfSolveNeeded.hostFlagged(HostName('animepahe.pw')), isFalse);
    // The real point: the resolver stops skipping the source.
    expect(CfSolveNeeded.sourceFlagged(SourceId('cs:AnimePahe')), isFalse);
  });

  test('no native solver (non-Android) leaves the latch alone', () async {
    CfSolveNeeded.needsSolve(
      HostName('animepahe.pw'),
      WebUrl('https://animepahe.pw/'),
      sourceId: SourceId('cs:AnimePahe'),
    );

    messenger.setMockMethodCallHandler(channel, (call) async {
      throw MissingPluginException('no native solver');
    });

    await MihonExtensionService.solveCloudflare(WebUrl('https://animepahe.pw/'));

    // Nothing solved anything, so the flag has to stand.
    expect(CfSolveNeeded.hostFlagged(HostName('animepahe.pw')), isTrue);
  });

  test('a malformed url cannot throw out of the solve', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    await expectLater(
      MihonExtensionService.solveCloudflare(WebUrl('::::not a url::::')),
      completes,
    );
  });
}
