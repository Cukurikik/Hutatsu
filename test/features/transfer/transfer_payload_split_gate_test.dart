// Guards the Q8 god-file split of transfer_payload.dart (3,039 lines)
// into one library file plus responsibility parts. The split is a
// pure `part`/`part of` move: every declaration keeps its exact body
// and the public API is unchanged, so round-trip behaviour cannot
// drift. This gate fails if a part regrows past the cap or the part
// wiring is dropped, which would silently re-merge the god file.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _dir = 'lib/features/transfer';
const _parts = [
  'transfer_payload_clean.dart',
  'transfer_payload_validate.dart',
  'transfer_payload_merge.dart',
  'transfer_payload_adult_markers.dart',
  'transfer_payload_write_validation.dart',
];

int _lines(String path) => File(path).readAsLinesSync().length;

void main() {
  group('transfer payload split gate', () {
    test('library file stays a thin constants + parts shell', () {
      final main = File('$_dir/transfer_payload.dart').readAsStringSync();
      expect(_lines('$_dir/transfer_payload.dart'), lessThan(260));
      for (final part in _parts) {
        expect(main, contains("part '$part';"), reason: part);
      }
    });

    test('every part is part-of and under the 1,000-line cap', () {
      for (final part in _parts) {
        final body = File('$_dir/$part').readAsStringSync();
        expect(
          body.startsWith("part of 'transfer_payload.dart';"),
          isTrue,
          reason: part,
        );
        expect(_lines('$_dir/$part'), lessThan(1000), reason: part);
      }
    });
  });
}
