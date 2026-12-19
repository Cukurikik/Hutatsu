import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_track_kind.dart';
import 'package:hutatsu/core/playback/hls.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _base = 'https://cdn.example/files/99/master.m3u8';

// AD rendition listed FIRST with the same language and name as the main
// track; only CHARACTERISTICS tells them apart.
const _master = '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",LANGUAGE="eng",NAME="English",CHARACTERISTICS="public.accessibility.describes-video",DEFAULT=NO,URI="a/ad.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",LANGUAGE="eng",NAME="English",DEFAULT=YES,URI="a/main.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",LANGUAGE="hin",NAME="Hindi",DEFAULT=NO,URI="a/hin.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=1920x1080,AUDIO="aud"
1080p/1080p.m3u8
''';

void main() {
  group('isDescribedAudio', () {
    test('HLS characteristics declare AD even when the name does not', () {
      expect(
        isDescribedAudio(
          title: 'English',
          characteristics: 'public.accessibility.describes-video',
        ),
        isTrue,
      );
    });

    test('title wording releases use', () {
      for (final t in [
        'English Audio Description',
        'Descriptive Audio 5.1',
        'English [AD]',
        'English (DVS)',
        'English - AD',
      ]) {
        expect(isDescribedAudio(title: t), isTrue, reason: t);
      }
    });

    test('main and commentary tracks are not AD', () {
      for (final t in [
        'English',
        'English TrueHD Atmos 7.1',
        'Director Commentary',
        'Adam Levine live',
        'Additional audio',
        '',
      ]) {
        expect(isDescribedAudio(title: t), isFalse, reason: t);
      }
      expect(isDescribedAudio(), isFalse);
    });
  });

  group('HLS AD renditions', () {
    test('characteristics are parsed and the label says AD', () {
      final a = parseHlsAudioRenditions(_master, MediaUrl(_base));
      expect(a.first.isDescribed, isTrue);
      expect(a.first.displayName, 'English (Audio description)');
      expect(a[1].isDescribed, isFalse);
      expect(a[1].displayName, 'English');
    });

    test('a name that already says AD is not doubled', () {
      const m = '#EXTM3U\n'
          '#EXT-X-MEDIA:TYPE=AUDIO,LANGUAGE="eng",'
          'NAME="English Audio Description",'
          'CHARACTERISTICS="public.accessibility.describes-video",'
          'URI="a/ad.m3u8"\n';
      final a = parseHlsAudioRenditions(m, MediaUrl(_base));
      expect(a.single.displayName, 'English Audio Description');
    });
  });

  group('pickHlsAudioRendition', () {
    final auds = parseHlsAudioRenditions(_master, MediaUrl(_base));

    test('no preference opens the default main track, never AD first', () {
      expect(pickHlsAudioRendition(auds).uri, contains('main'));
    });

    test('remembered main language does not fall back to AD', () {
      final pick = pickHlsAudioRendition(
        auds,
        wantLang: 'eng',
        wantTitle: 'english dolby digital 5.1',
      );
      expect(pick.uri, contains('main'));
    });

    test('remembered AD track restores AD in its language', () {
      final pick = pickHlsAudioRendition(
        auds,
        wantLang: 'eng',
        wantTitle: 'english (audio description)',
      );
      expect(pick.uri, contains('ad.m3u8'));
    });

    test('remembered plain name does not exact-match AD sharing it', () {
      final pick = pickHlsAudioRendition(auds, wantLang: 'eng', wantTitle: 'english');
      expect(pick.uri, contains('main'));
    });

    test('exact title still wins', () {
      final pick = pickHlsAudioRendition(auds, wantTitle: 'hindi');
      expect(pick.lang, 'hin');
    });

    test('AD-only master still opens its only track', () {
      final only = [auds.first];
      expect(pickHlsAudioRendition(only).uri, contains('ad.m3u8'));
    });
  });
}
