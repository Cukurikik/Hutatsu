import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/copy_playback_link.dart';

void main() {
  Future<String?> copyWith(WidgetTester tester, String url) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );
    await copyPlaybackLink(ctx, WebUrl(url));
    await tester.pump(const Duration(seconds: 4));
    return copied;
  }

  testWidgets('jarum181 whitespace-only url never copied', (tester) async {
    expect(await copyWith(tester, '   '), isNull);
    expect(find.text('Link copied'), findsNothing);
  });

  testWidgets('jarum181 padded url copied trimmed, exact url preserved',
      (tester) async {
    expect(
      await copyWith(tester, '  https://cdn.example/v.mp4  '),
      'https://cdn.example/v.mp4',
    );
  });

  testWidgets('jarum181 exact url copied verbatim', (tester) async {
    expect(
      await copyWith(tester, 'https://cdn.example/v.mp4?x=1'),
      'https://cdn.example/v.mp4?x=1',
    );
  });
}
