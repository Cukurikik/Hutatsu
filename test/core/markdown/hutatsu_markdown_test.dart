import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/markdown/hutatsu_markdown.dart';

const _adult = HutatsuMarkdownGate(identityLoaded: true);
const _kids = HutatsuMarkdownGate(identityLoaded: true, isKids: true);
const _incognito = HutatsuMarkdownGate(
  identityLoaded: true,
  incognito: true,
);
const _unknown = HutatsuMarkdownGate();

void main() {
  group('gate (fail-closed)', () {
    test('unknown identity blocks everything', () {
      expect(_unknown.contentBlocked, isTrue);
      expect(_unknown.linksAllowed, isFalse);
      expect(_unknown.imagesAllowed, isFalse);
    });

    test('NSFW needs loaded non-Kids non-incognito opt-in', () {
      HutatsuMarkdownGate gate({
        bool kids = false,
        bool incognito = false,
        bool allowed = false,
      }) => HutatsuMarkdownGate(
        identityLoaded: true,
        isKids: kids,
        incognito: incognito,
        contentNsfw: true,
        nsfwAllowed: allowed,
      );
      expect(gate().contentBlocked, isTrue);
      expect(gate(allowed: true).contentBlocked, isFalse);
      expect(gate(kids: true, allowed: true).contentBlocked, isTrue);
      expect(gate(incognito: true, allowed: true).contentBlocked, isTrue);
    });

    test('Kids/incognito see text but never links or images', () {
      for (final gate in [_kids, _incognito]) {
        expect(gate.contentBlocked, isFalse);
        expect(gate.linksAllowed, isFalse);
        expect(gate.imagesAllowed, isFalse);
      }
    });
  });

  group('sanitizeHutatsuMarkdown', () {
    test('adult keeps https link and image, drops the rest', () {
      final out = sanitizeHutatsuMarkdown(
        '[ok](https://example.com/a) [js](javascript:alert(1)) '
        '[http](http://example.com) [rel](//example.com) '
        '![pic](https://example.com/p.png) ![bad](data:image/png;base64,x)',
        _adult,
      );
      expect(out, contains('[ok](https://example.com/a)'));
      expect(out, contains('![pic](https://example.com/p.png)'));
      expect(out, isNot(contains('javascript:')));
      expect(out, isNot(contains('http://')));
      expect(out, isNot(contains('//example.com)')));
      expect(out, isNot(contains('data:image')));
      expect(out, contains('js'));
      expect(out, contains('bad'));
    });

    test('userinfo host-spoof is rejected', () {
      final out = sanitizeHutatsuMarkdown(
        '[bank](https://bank.example@evil.example/)',
        _adult,
      );
      expect(out, 'bank');
      expect(
        hutatsuMarkdownUriAllowed(
          Uri.parse('https://bank.example@evil.example/'),
        ),
        isFalse,
      );
    });

    test('Kids/incognito demote every link and image', () {
      for (final gate in [_kids, _incognito]) {
        final out = sanitizeHutatsuMarkdown(
          '[label](https://example.com) ![alt](https://example.com/p.png) '
          'see https://example.com/bare',
          gate,
        );
        expect(out, contains('label'));
        expect(out, contains('alt'));
        expect(out, isNot(contains('](https://')));
        // Bare URL is code-spanned, so the parser cannot autolink it.
        expect(out, contains('`https://example.com/bare`'));
      }
    });

    test('raw HTML and script bodies are stripped', () {
      final out = sanitizeHutatsuMarkdown(
        'hi <script>alert(1)</script><b>bold</b> '
        '<img src="https://example.com/x.png"> <https://example.com/auto>',
        _adult,
      );
      expect(out, isNot(contains('alert')));
      expect(out, isNot(contains('<b>')));
      expect(out, isNot(contains('<img')));
      expect(out, contains('bold'));
      expect(out, contains('[https://example.com/auto]'));
    });

    test('reference links cannot hide a destination', () {
      final out = sanitizeHutatsuMarkdown(
        '[click][x]\n\n[x]: javascript:alert(1)',
        _adult,
      );
      expect(out, contains('click'));
      expect(out, isNot(contains('javascript:')));
    });

    test('angle destination and single-quote title cannot sneak past', () {
      for (final gate in [_adult, _kids]) {
        final out = sanitizeHutatsuMarkdown(
          "[a](<javascript:alert(1)>) [b](https://example.com 'title') "
          "![c](<https://example.com/p.png> 't')",
          gate,
        );
        expect(out, isNot(contains('javascript:')));
        if (gate == _kids) {
          expect(out, isNot(contains('](https://')));
        } else {
          expect(out, contains('[b](https://example.com)'));
          expect(out, contains('![c](https://example.com/p.png)'));
        }
      }
    });

    test('oversized input is truncated before parsing', () {
      final out = sanitizeHutatsuMarkdown('a' * 200000, _adult);
      expect(out.length, hutatsuMarkdownMaxChars);
    });
  });

  group('HutatsuMarkdown widget', () {
    Future<void> pump(
      WidgetTester tester,
      HutatsuMarkdownGate gate, {
      void Function(Uri)? onLinkTap,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HutatsuMarkdown(
              data: '# Title\n\n[link](https://example.com) body',
              gate: gate,
              onLinkTap: onLinkTap,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('unknown identity renders placeholder only', (tester) async {
      await pump(tester, _unknown);
      expect(find.text('Content hidden'), findsOneWidget);
      expect(find.byType(MarkdownBody), findsNothing);
      expect(find.textContaining('Title'), findsNothing);
    });

    testWidgets('NSFW without opt-in renders placeholder only', (
      tester,
    ) async {
      await pump(
        tester,
        const HutatsuMarkdownGate(identityLoaded: true, contentNsfw: true),
      );
      expect(find.text('Content hidden'), findsOneWidget);
      expect(find.byType(MarkdownBody), findsNothing);
    });

    testWidgets('adult renders markdown body', (tester) async {
      await pump(tester, _adult);
      expect(find.byType(MarkdownBody), findsOneWidget);
      expect(find.textContaining('Title'), findsWidgets);
    });

    testWidgets('Kids renders text without a tappable link', (tester) async {
      Uri? tapped;
      await pump(tester, _kids, onLinkTap: (uri) => tapped = uri);
      expect(find.byType(MarkdownBody), findsOneWidget);
      await tester.tap(find.textContaining('link').first);
      await tester.pump();
      expect(tapped, isNull);
    });
  });
}
