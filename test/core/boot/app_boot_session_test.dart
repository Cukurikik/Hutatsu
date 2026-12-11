import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/app_boot.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePrefs implements SharedPreferences {
  _FakePrefs([Map<String, Object>? values]) : _values = {...?values};

  final Map<String, Object> _values;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  String? getString(String key) => _values[key] as String?;
}

/// Ronde 20 (R16 #6): reading the stored session must never throw - a
/// failed read means "no stored session", so boot continues logged-out
/// instead of trapping on the splash.
void main() {
  test('a stored session reports its user id (ronde 20)', () async {
    final prefs = _FakePrefs({
      Environment.supabaseSessionStorageKey: jsonEncode({
        'user': {'id': 'user-1'},
      }),
    });
    final stored = await readStoredAuthSession(
      getPreferences: () async => prefs,
    );
    expect(stored.hadSession, isTrue);
    expect(stored.userId, 'user-1');
  });

  test('no stored session reports logged-out (ronde 20)', () async {
    final stored = await readStoredAuthSession(
      getPreferences: () async => _FakePrefs(),
    );
    expect(stored.hadSession, isFalse);
    expect(stored.userId, isNull);
  });

  test(
    'a malformed stored session keeps hadSession but no user id (ronde 20)',
    () async {
      final prefs = _FakePrefs({
        Environment.supabaseSessionStorageKey: '{not json',
      });
      final stored = await readStoredAuthSession(
        getPreferences: () async => prefs,
      );
      expect(stored.hadSession, isTrue);
      expect(stored.userId, isNull);
    },
  );

  test('a failed preferences read reports logged-out (ronde 20)', () async {
    final stored = await readStoredAuthSession(
      getPreferences: () async => throw StateError('prefs failed'),
    );
    expect(stored.hadSession, isFalse);
    expect(stored.userId, isNull);
  });
}
