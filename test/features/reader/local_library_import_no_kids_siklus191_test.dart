import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('local library import host gate has no kids leg siklus191', () {
    final src =
        File('lib/features/reader/local_library_import.dart').readAsStringSync();
    final start = src.indexOf('LocalLibraryGate localLibraryGateFrom');
    final end = src.indexOf('Future<String?> pickLocalBookPath', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final gate = src.substring(start, end);
    expect(gate.contains('activeProfile.isKids'), isFalse);
    expect(gate.contains('isKids'), isFalse); // gate umur dihapus total
    expect(gate.contains('isLoadedForCurrentUser'), isTrue);
    expect(gate.contains('ownerKey'), isTrue);
    expect(gate.contains('dataProfileId'), isTrue);
    expect(gate.contains('IncognitoMode.on'), isTrue);
  });
}
