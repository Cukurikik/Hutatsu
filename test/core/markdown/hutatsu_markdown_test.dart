import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/markdown/hutatsu_markdown.dart';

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
}
