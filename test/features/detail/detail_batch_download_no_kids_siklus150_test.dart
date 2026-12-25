import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/detail/detail_batch_download_plan.dart';

void main() {
  test('siklus150 batch download gate has no Kids leg', () {
    final src = File(
      'lib/features/detail/detail_batch_download_plan.dart',
    ).readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    expect(src.contains('kidsAdult'), isFalse);
    expect(src.contains('kidsUnknownAdult'), isFalse);
  });

  test('siklus150 identity adult-toggle fail-closed utuh', () {
    expect(
      batchDownloadGate(
        identityLoaded: true,
        isAdult: false,
        nsfwAllowed: false,
      ),
      isNull,
    );
    expect(
      batchDownloadGate(
        identityLoaded: true,
        isAdult: true,
        nsfwAllowed: false,
      ),
      BatchDownloadGateBlock.nsfwNotAllowed,
    );
    expect(
      batchDownloadGate(
        identityLoaded: false,
        isAdult: true,
        nsfwAllowed: true,
      ),
      BatchDownloadGateBlock.identityUnloaded,
    );
    expect(
      batchDownloadGate(
        identityLoaded: true,
        isAdult: true,
        nsfwAllowed: true,
      ),
      isNull,
    );
  });
}
