import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/log_redaction.dart';

void main() {
  group('pin209 username discord + presence bare + show= AY79', () {
    test('READY as username tidak bocor, ekor selamat', () {
      final out = LogRedaction.redact(
        'gateway READY as andika_rahasia — pushing presence',
      );
      expect(out, isNot(contains('andika_rahasia')));
      expect(out, contains('gateway READY as'));
      expect(out, contains('pushing presence'));
    });

    test('READY as global name multi-kata tidak bocor', () {
      final out = LogRedaction.redact(
        'gateway READY as Nama Pribadi Saya — pushing presence',
      );
      expect(out, isNot(contains('Nama Pribadi')));
      expect(out, contains('pushing presence'));
    });

    test('presence queued type nama bare tidak bocor, clear persis', () {
      final out = LogRedaction.redact(
        'presence queued until READY: type=3 Judul Rahasia Saya',
      );
      expect(out, isNot(contains('Judul Rahasia')));
      expect(out, contains('type=3'));
      expect(
        LogRedaction.redact('presence queued until READY: clear'),
        'presence queued until READY: clear',
      );
    });

    test('show= judul multi-kata tidak bocor, kind/id selamat', () {
      final out = LogRedaction.redact(
        'showTvPlaybackErrorDialog · code=net show=Judul Rahasia Saya',
      );
      expect(out, isNot(contains('Judul Rahasia')));
      expect(out, contains('code=net'));
      expect(
        LogRedaction.redact('[playback] show=tv/12345 fast=true'),
        '[playback] show=tv/12345 fast=true',
      );
    });
  });
}
