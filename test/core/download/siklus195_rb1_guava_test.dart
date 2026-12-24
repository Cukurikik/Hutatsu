// siklus195: id mistyped/legacy di payload listener
// download/cancel tidak boleh throw di callback async;
// baca sebagai jalur id-absen existing, id sah persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_service.dart';

void main() {
  test('mistyped listener id reads as absent, valid id exact', () {
    expect(downloadListenerId({'id': 42}), isNull);
    expect(downloadListenerId({'id': true}), isNull);
    expect(downloadListenerId({'id': ['x']}), isNull);
    expect(downloadListenerId({'parallel': 2}), isNull);
    expect(downloadListenerId(null), isNull);
    expect(downloadListenerId({'id': 'job-7'}), 'job-7');
    expect(downloadListenerId({'id': ''}), '');
  });
}
