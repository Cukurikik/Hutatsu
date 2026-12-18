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
  group('HutatsuMarkdownSanitizer', () {
    test('keeps ordinary changelog markdown intact', () {
      const source = '## Added\n\n- **Fast** sync\n- `code` span\n';
      expect(HutatsuMarkdownSanitizer.sanitize(source), source);
    });

    test('strips raw HTML tags and comments, keeps inner text', () {
      final out = HutatsuMarkdownSanitizer.sanitize(
        '<script>alert(1)</script>Hello <b>world</b><!-- secret -->',
      );
      expect(out, isNot(contains('<script>')));
      expect(out, isNot(contains('secret')));
      expect(out, contains('Hello world'));
    });

    test('images collapse to alt text, nothing to fetch', () {
      final out = HutatsuMarkdownSanitizer.sanitize(
        'Before ![poster](https://evil.example/x.png) after '
        '![tracker][t]\n\n[t]: https://evil.example/y.png',
      );
      expect(out, contains('Before poster after tracker'));
      expect(out, isNot(contains('evil.example/x.png')));
      expect(out, isNot(contains('![')));
    });

    test('only https inline links survive', () {
      final out = HutatsuMarkdownSanitizer.sanitize(
        '[ok](https://github.com/x) [js](javascript:alert(1)) '
        '[data](data:text/html;base64,AAAA) [file](file:///etc/passwd) '
        '[rel](/local/path) [http](http://example.com) '
        '[intent](intent://scan#Intent;scheme=zxing;end)',
      );
      expect(out, contains('[ok](https://github.com/x)'));
      expect(out, isNot(contains('javascript:')));
      expect(out, isNot(contains('data:text')));
      expect(out, isNot(contains('file://')));
      expect(out, isNot(contains('http://example.com')));
      expect(out, isNot(contains('intent://')));
      expect(out, contains('js'));
      expect(out, contains('rel'));
    });

    test('entity-disguised schemes fail closed', () {
      final out = HutatsuMarkdownSanitizer.sanitize(
        '[x](&#106;avascript:alert(1)) [y](java&#115;cript:alert(1))',
      );
      expect(out, isNot(contains('avascript')));
      expect(out, contains('x'));
      expect(out, contains('y'));
    });

    test('https links with embedded credentials are dropped', () {
      final out = HutatsuMarkdownSanitizer.sanitize(
        '[x](https://user:pass@example.com/)',
      );
      expect(out, isNot(contains('example.com')));
      expect(
        HutatsuMarkdownSanitizer.isSafeHttpsUrl(
          'https://user@example.com/',
        ),
        isFalse,
      );
    });

    test('angle autolinks keep https only', () {
      final out = HutatsuMarkdownSanitizer.sanitize(
        'See <https://example.com/a> and <javascript:alert(1)> end',
      );
      expect(out, contains('<https://example.com/a>'));
      expect(out, isNot(contains('javascript')));
    });

    test('reference definitions keep https only', () {
      final out = HutatsuMarkdownSanitizer.sanitize(
        '[a][1] [b][2]\n\n[1]: https://example.com\n[2]: javascript:alert(1)',
      );
      expect(out, contains('[1]: https://example.com'));
      expect(out, isNot(contains('javascript')));
    });

    test('fenced and inline code keep literal HTML', () {
      const source = 'Use `<div>` inline\n\n```html\n<script>x</script>\n```';
      expect(HutatsuMarkdownSanitizer.sanitize(source), source);
    });

    test('oversized source is capped', () {
      final out = HutatsuMarkdownSanitizer.sanitize('a' * 40000);
      expect(out.length, lessThan(33000));
      expect(out, endsWith('…'));
    });

    test('isSafeHttpsUrl rejects junk', () {
      expect(HutatsuMarkdownSanitizer.isSafeHttpsUrl(null), isFalse);
      expect(HutatsuMarkdownSanitizer.isSafeHttpsUrl(''), isFalse);
      expect(
        HutatsuMarkdownSanitizer.isSafeHttpsUrl('https://'),
        isFalse,
      );
      expect(
        HutatsuMarkdownSanitizer.isSafeHttpsUrl('https://exa mple.com'),
        isFalse,
      );
      expect(
        HutatsuMarkdownSanitizer.isSafeHttpsUrl('HTTPS://example.com'),
        isTrue,
      );
    });
  });

  group('HutatsuMarkdown widget', () {
    Future<void> pump(WidgetTester tester, Widget child) {
      return tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
      );
    }

    testWidgets('renders headings, bullets and bold', (tester) async {
      await pump(
        tester,
        const HutatsuMarkdown(
          source: '## What is new\n\n- **Fast** sync\n- Plain item',
          gate: HutatsuMarkdownGate.allowed,
        ),
      );
      expect(find.textContaining('What is new'), findsOneWidget);
      expect(find.textContaining('Fast'), findsOneWidget);
      expect(find.textContaining('Plain item'), findsOneWidget);
    });

    testWidgets('blocked gate renders nothing and never parses',
        (tester) async {
      await pump(
        tester,
        const HutatsuMarkdown(
          source: '## Secret title',
          gate: HutatsuMarkdownGate.blocked,
        ),
      );
      expect(find.textContaining('Secret'), findsNothing);
    });

    testWidgets('dangerous link is inert text, https tap is forwarded',
        (tester) async {
      Uri? tapped;
      await pump(
        tester,
        HutatsuMarkdown(
          source: '[evil](javascript:alert(1))\n\n'
              '[site](https://example.com/page)',
          gate: HutatsuMarkdownGate.allowed,
          onTapHttpsLink: (uri) => tapped = uri,
        ),
      );
      await tester.tap(find.textContaining('evil'));
      await tester.pump();
      expect(tapped, isNull);
      await tester.tap(find.textContaining('site'));
      await tester.pump();
      expect(tapped, Uri.parse('https://example.com/page'));
    });

    testWidgets('image source renders alt text only', (tester) async {
      await pump(
        tester,
        const HutatsuMarkdown(
          source: '![poster alt](https://evil.example/x.png)',
          gate: HutatsuMarkdownGate.allowed,
        ),
      );
      expect(find.textContaining('poster alt'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });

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
