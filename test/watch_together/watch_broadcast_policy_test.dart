import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/watch_together/model/room_state.dart';
import 'package:hutatsu/features/watch_together/watch_broadcast_policy.dart';

const _now = 1766000000000;

Map<String, dynamic> _chat({
  Object? userId = 'user-1',
  Object? name = 'Ana',
  Object? avatar = '',
  Object? text = 'hello',
  Object? createdAt = _now,
}) => {
  'userId': userId,
  'name': name,
  'avatar': avatar,
  'text': text,
  'createdAt': createdAt,
};

RoomMessage _msg(String user, int at, String text) => RoomMessage(
  userId: UserId(user),
  name: 'Ana',
  avatar: const ImageUrl(''),
  text: text,
  createdAt: at,
);

void main() {
  group('WatchBroadcastPolicy.payloadAllowed', () {
    test('allowlisted events with clean payloads pass', () {
      expect(
        WatchBroadcastPolicy.payloadAllowed('host_state', {
          'pos': 1000,
          'rate': 1.0,
          'playing': true,
          'at': _now,
        }),
        isTrue,
      );
      expect(WatchBroadcastPolicy.payloadAllowed('chat', _chat()), isTrue);
    });

    test('unknown events, oversize and forbidden keys drop', () {
      expect(
        WatchBroadcastPolicy.payloadAllowed('admin', {'x': 1}),
        isFalse,
      );
      expect(
        WatchBroadcastPolicy.payloadAllowed('host_state', {
          'pos': 1,
          'pad': 'x' * 2000,
        }),
        isFalse,
      );
      for (final key in ['token', 'password', 'email', 'apiKey']) {
        expect(
          WatchBroadcastPolicy.payloadAllowed('chat', {
            ..._chat(),
            key: 'leak',
          }),
          isFalse,
          reason: key,
        );
      }
      // Forbidden keys nested at any depth.
      expect(
        WatchBroadcastPolicy.payloadAllowed('chat', {
          ..._chat(),
          'meta': {
            'deep': [
              {'refreshToken': 'leak'},
            ],
          },
        }),
        isFalse,
      );
    });
  });

  group('WatchBroadcastPolicy.parseChat', () {
    test('valid chat parses', () {
      final m = WatchBroadcastPolicy.parseChat(_chat(), nowMs: _now);
      expect(m?.text, 'hello');
      expect(m?.userId, 'user-1');
    });

    test('extra keys, wrong types and empty text drop', () {
      expect(
        WatchBroadcastPolicy.parseChat(
          {..._chat(), 'title': 'Secret Show'},
          nowMs: _now,
        ),
        isNull,
      );
      expect(
        WatchBroadcastPolicy.parseChat(_chat(userId: 42), nowMs: _now),
        isNull,
      );
      expect(
        WatchBroadcastPolicy.parseChat(_chat(text: '   '), nowMs: _now),
        isNull,
      );
      expect(
        WatchBroadcastPolicy.parseChat(
          _chat(text: 'x' * 501),
          nowMs: _now,
        ),
        isNull,
      );
      expect(
        WatchBroadcastPolicy.parseChat(
          _chat(text: 'bad\x01text'),
          nowMs: _now,
        ),
        isNull,
      );
    });

    test('avatar must be empty or https', () {
      expect(
        WatchBroadcastPolicy.parseChat(
          _chat(avatar: 'https://cdn.example/a.png'),
          nowMs: _now,
        ),
        isNotNull,
      );
      for (final bad in [
        'http://cdn.example/a.png',
        'javascript:alert(1)',
        'data:image/png;base64,AAAA',
      ]) {
        expect(
          WatchBroadcastPolicy.parseChat(_chat(avatar: bad), nowMs: _now),
          isNull,
          reason: bad,
        );
      }
    });

    test('stale and far-future chat drops (live-only, no replay)', () {
      expect(
        WatchBroadcastPolicy.parseChat(
          _chat(createdAt: _now - 11 * 60 * 1000),
          nowMs: _now,
        ),
        isNull,
      );
      expect(
        WatchBroadcastPolicy.parseChat(
          _chat(createdAt: _now + 6 * 60 * 1000),
          nowMs: _now,
        ),
        isNull,
      );
      expect(
        WatchBroadcastPolicy.parseChat(
          _chat(createdAt: _now - 9 * 60 * 1000),
          nowMs: _now,
        ),
        isNotNull,
      );
    });

    test('outgoing stamp must match the gate user', () {
      expect(
        WatchBroadcastPolicy.chatStampValid(_msg('user-1', _now, 'hi'), 'user-1'),
        isTrue,
      );
      expect(
        WatchBroadcastPolicy.chatStampValid(_msg('user-2', _now, 'hi'), 'user-1'),
        isFalse,
      );
      expect(
        WatchBroadcastPolicy.chatStampValid(_msg('user-1', _now, 'hi'), ''),
        isFalse,
      );
    });
  });

  group('presence payload', () {
    test('identity + generic state only', () {
      expect(
        WatchBroadcastPolicy.presencePayloadAllowed({
          'userId': 'user-1',
          'name': 'Ana',
          'avatar': '',
          'state': 'watching',
          'joinedAt': _now,
          'lastSeenAt': _now,
          'wantsControl': false,
        }),
        isTrue,
      );
      for (final leak in ['title', 'episodeId', 'positionMs', 'code']) {
        expect(
          WatchBroadcastPolicy.presencePayloadAllowed({
            'userId': 'user-1',
            leak: 'x',
          }),
          isFalse,
          reason: leak,
        );
      }
    });
  });

  group('WatchChatRateLimiter', () {
    test('flood from one sender drops, others unaffected', () {
      final limiter = WatchChatRateLimiter(maxPerWindow: 3, windowMs: 10000);
      for (var i = 0; i < 3; i++) {
        expect(limiter.accept(_msg('a', _now + i, 'm$i'), nowMs: _now + i), isTrue);
      }
      expect(limiter.accept(_msg('a', _now + 3, 'm3'), nowMs: _now + 3), isFalse);
      expect(limiter.accept(_msg('b', _now + 3, 'hi'), nowMs: _now + 3), isTrue);
      // Window slides: after 10s the sender may speak again.
      expect(
        limiter.accept(_msg('a', _now + 10001, 'back'), nowMs: _now + 10001),
        isTrue,
      );
    });

    test('exact duplicates drop', () {
      final limiter = WatchChatRateLimiter();
      expect(limiter.accept(_msg('a', _now, 'same'), nowMs: _now), isTrue);
      expect(limiter.accept(_msg('a', _now, 'same'), nowMs: _now + 1), isFalse);
    });
  });
}
