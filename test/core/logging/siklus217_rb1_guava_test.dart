import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin217 avatarUrl/viewerAvatar box key', () {
    test('map dump avatarUrl tidak bocor, tetangga selamat', () {
      final out = LogRedaction.redact(
        '{avatarUrl: https://cdn.example/avatars/99887766/hashrahasia.png, '
        'viewerId: 12345}',
      );
      expect(out, isNot(contains('99887766')));
      expect(out, isNot(contains('hashrahasia')));
      expect(out, contains('avatarUrl: <redacted>'));
      expect(out, contains('viewerId: <redacted>'));
    });

    test('JSON viewerAvatar tidak bocor', () {
      final out = LogRedaction.redact(
        '{"viewerAvatar": "https://img.example/u/akunrahasia/avatar.jpg", '
        '"state": "xyz"}',
      );
      expect(out, isNot(contains('akunrahasia')));
      expect(out, contains('"viewerAvatar": <redacted>'));
    });

    test('avatarUrl= dan viewerAvatar: tidak bocor', () {
      final out = LogRedaction.redact(
        'discord avatarUrl=https://cdn.example/a/11223344.png eps=12 '
        'viewerAvatar: https://img.example/u/55667788.png selesai',
      );
      expect(out, isNot(contains('11223344')));
      expect(out, isNot(contains('55667788')));
      expect(out, contains('eps=12'));
    });

    test('prosa avatarUrl tanpa nilai persis selamat', () {
      expect(
        LogRedaction.redact('avatarUrl rotation scheduled'),
        'avatarUrl rotation scheduled',
      );
      expect(
        LogRedaction.redact('viewerAvatar field is required'),
        'viewerAvatar field is required',
      );
    });
  });
}
