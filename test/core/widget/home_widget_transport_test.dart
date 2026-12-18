import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/widget/home_widget_transport.dart';

void main() {
  group('HomeWidgetTransport.sanitized', () {
    test('titled payload keeps allowlisted identity fields', () {
      final data = HomeWidgetTransport.sanitized({
        'kind': 'titled',
        'title': 'Frieren',
        'sub': 'Episode 12',
        'progress': 42,
        'cover': '/data/cover.jpg',
        'source': 'src1',
        'show': 'show1',
        'forceReload': true,
        'coverUrl': 'https://example.invalid/x.jpg',
        'accountId': 'secret-account',
      });
      expect(data, {
        'kind': 'titled',
        'title': 'Frieren',
        'sub': 'Episode 12',
        'progress': 42,
        'cover': '/data/cover.jpg',
        'source': 'src1',
        'show': 'show1',
      });
    });

    test('generic payload strips cover/source/show even if present', () {
      // Defense in depth: Kids/NSFW/opt-out snapshots are generic;
      // identity fields must not reach widget storage even if a
      // future payload builder regresses and includes them.
      final data = HomeWidgetTransport.sanitized({
        'kind': 'generic',
        'title': 'Continue Watching',
        'sub': 'Open Hutatsu to continue',
        'progress': 30,
        'cover': '/data/adult-cover.jpg',
        'source': 'nsfw-src',
        'show': 'adult-show',
      });
      expect(data['cover'], isNull);
      expect(data['source'], isNull);
      expect(data['show'], isNull);
      expect(data['title'], 'Continue Watching');
    });

    test('empty payload strips identity fields too', () {
      final data = HomeWidgetTransport.sanitized({
        'kind': 'empty',
        'title': 'Continue Watching',
        'cover': '/data/cover.jpg',
        'source': 'src1',
        'show': 'show1',
      });
      expect(data['cover'], isNull);
      expect(data['source'], isNull);
      expect(data['show'], isNull);
    });

    test('clear payload erases every key', () {
      final data = HomeWidgetTransport.sanitized({
        'kind': 'clear',
        'title': 'Previous Identity Title',
        'sub': 'Episode 3',
        'progress': 80,
        'cover': '/data/cover.jpg',
        'source': 'src1',
        'show': 'show1',
      });
      expect(data.values, everyElement(isNull));
      expect(data.keys, HomeWidgetTransport.keys);
    });

    test('unknown or missing kind fails closed as clear', () {
      for (final payload in <Map<String, Object?>>[
        {'kind': 'titled-ish', 'title': 'X', 'source': 's', 'show': 'h'},
        {'title': 'X', 'source': 's', 'show': 'h'},
        {'kind': 42, 'title': 'X'},
        {},
      ]) {
        final data = HomeWidgetTransport.sanitized(payload);
        expect(data.values, everyElement(isNull), reason: '$payload');
      }
    });

    test('non-string identity fields and progress are coerced safe', () {
      final data = HomeWidgetTransport.sanitized({
        'kind': 'titled',
        'title': 123,
        'sub': null,
        'progress': 250,
        'cover': '',
        'source': 7,
        'show': 'show1',
      });
      expect(data['title'], isNull);
      expect(data['sub'], isNull);
      expect(data['progress'], 100);
      expect(data['cover'], isNull);
      expect(data['source'], isNull);
      expect(data['show'], 'show1');
    });

    test('title is control-stripped and capped', () {
      final data = HomeWidgetTransport.sanitized({
        'kind': 'titled',
        'title': 'A\nB\t${'x' * 200}',
        'progress': -5,
      });
      final title = data['title']! as String;
      expect(title.contains('\n'), isFalse);
      expect(title.length, lessThanOrEqualTo(120));
      expect(data['progress'], 0);
    });
  });

  group('HomeWidgetTransport.send', () {
    test('writes namespaced keys then updates both providers', () async {
      final saved = <String, Object?>{};
      final updated = <String>[];
      final transport = HomeWidgetTransport(
        save: (id, data) async {
          saved[id] = data;
          return true;
        },
        update: (name) async {
          updated.add(name);
          return true;
        },
      );
      await transport.send({
        'kind': 'generic',
        'title': 'Continue Watching',
        'sub': 'Open Hutatsu to continue',
        'progress': 10,
        'source': 'must-not-leak',
      });
      expect(saved['hutatsu_continue_kind'], 'generic');
      expect(saved['hutatsu_continue_source'], isNull);
      expect(saved.keys, hasLength(HomeWidgetTransport.keys.length));
      expect(updated, HomeWidgetTransport.androidProviders);
    });

    test('plugin save refusal throws for honest retry', () async {
      final transport = HomeWidgetTransport(
        save: (id, data) async => false,
        update: (name) async => true,
      );
      await expectLater(
        transport.send({'kind': 'clear'}),
        throwsStateError,
      );
    });

    test('plugin update refusal throws for honest retry', () async {
      final transport = HomeWidgetTransport(
        save: (id, data) async => true,
        update: (name) async => false,
      );
      await expectLater(
        transport.send({'kind': 'empty', 'title': 'Continue Watching'}),
        throwsStateError,
      );
    });
  });
}
