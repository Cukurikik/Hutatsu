// jarum158: manifest HLS tak tepercaya tidak boleh throw atau
// memfabrikasi ukuran. BANDWIDTH raksasa/0, EXTINF raksasa, dan
// label kualitas 000 adalah unknowable: null/kosong, bukan nol
// solid dan bukan FormatException/UnsupportedError mentah.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_size_estimate.dart';

void main() {
  test('jarum158 BANDWIDTH digit raksasa dilewati, sah tetap terbaca', () {
    final variants = parseHlsVariants(
      '#EXTM3U\n'
      '#EXT-X-STREAM-INF:BANDWIDTH=999999999999999999999999999999,RESOLUTION=1920x1080\n'
      'huge.m3u8\n'
      '#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1280x720\n'
      'mid.m3u8\n',
    );
    expect(variants.map((v) => v.bandwidth), [2000000]);
    expect(variants.single.height, 720);
  });

  test('jarum158 BANDWIDTH=0 bukan varian ukuran nol solid', () {
    final variants = parseHlsVariants(
      '#EXTM3U\n'
      '#EXT-X-STREAM-INF:BANDWIDTH=0,RESOLUTION=1920x1080\n'
      'zero.m3u8\n',
    );
    expect(variants, isEmpty);
    expect(
      hlsVariantBytes(
        const [(bandwidth: 0, height: 1080)],
        runtimeSec: 1200,
      ),
      isNull,
    );
    expect(
      hlsVariantBytes(
        const [(bandwidth: -8000000, height: 1080)],
        runtimeSec: 1200,
      ),
      isNull,
    );
  });

  test('jarum158 bandwidth absurd overflow jadi null, bukan wrap', () {
    expect(
      hlsVariantBytes(
        const [(bandwidth: 9223372036854775807, height: 1080)],
        runtimeSec: 1200,
      ),
      isNull,
    );
    // Nilai sah tetap persis seperti sebelumnya.
    expect(
      hlsVariantBytes(
        const [(bandwidth: 5000000, height: 1080)],
        runtimeSec: 1200,
      ),
      5000000 ~/ 8 * 1200,
    );
  });

  test('jarum158 EXTINF digit raksasa jadi null, bukan throw', () {
    expect(
      parseHlsMediaDurationSec(
        '#EXTM3U\n#EXTINF:${'9' * 400}.0,\nseg.ts\n',
      ),
      isNull,
    );
    expect(
      parseHlsMediaDurationSec('#EXTM3U\n#EXTINF:6.0,\na.ts\n#EXTINF:4.5,\nb.ts\n'),
      11,
    );
  });

  test('jarum158 label kualitas nol tidak memfabrikasi bitrate', () {
    expect(qualityHeight('000p'), isNull);
    expect(assumedBitrateForHeight(qualityHeight('000p')), isNull);
    expect(qualityHeight('720p60'), 720);
    expect(assumedBitrateForHeight(720), 4000000);
  });

  test('jarum158 RESOLUTION raksasa height null, bandwidth sah utuh', () {
    final variants = parseHlsVariants(
      '#EXTM3U\n'
      '#EXT-X-STREAM-INF:BANDWIDTH=4000000,RESOLUTION=1920x99999999999999999999\n'
      'hi.m3u8\n',
    );
    expect(variants.single.bandwidth, 4000000);
    expect(variants.single.height, isNull);
  });
}
