import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/page_mark_store.dart';

void main() {
  test('siklus152 page mark gate has no Kids leg', () {
    expect(
      pageMarkAccess(identityLoaded: false, incognito: false),
      PageMarkAccess.blocked,
    );
    expect(
      pageMarkAccess(identityLoaded: false, incognito: true),
      PageMarkAccess.blocked,
    );
    expect(
      pageMarkAccess(identityLoaded: true, incognito: true),
      PageMarkAccess.sessionOnly,
    );
    expect(
      pageMarkAccess(identityLoaded: true, incognito: false, peek: true),
      PageMarkAccess.sessionOnly,
    );
    expect(
      pageMarkAccess(identityLoaded: true, incognito: false),
      PageMarkAccess.persistent,
    );
    final src = File('lib/core/reading/page_mark_store.dart')
        .readAsStringSync();
    expect(src.contains('isKids'), isFalse);
    expect(src.contains('kidsProfile'), isFalse);
    final chrome = File('lib/features/reader/manga_reader_chrome.dart')
        .readAsStringSync();
    final access = chrome.substring(
      chrome.indexOf('PageMarkAccess _marksAccess()'),
    );
    expect(access.substring(0, access.indexOf(');')).contains('isKids'),
        isFalse);
  });
}
