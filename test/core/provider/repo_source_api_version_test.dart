import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extensions/secondary_extension_client.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';

Map<String, dynamic> _entry([Object? apiVersion]) => {
  'id': 'archive',
  'name': 'Internet Archive',
  'version': '1.0.0',
  'type': 'movie',
  'lang': 'en',
  'file': 'providers/archive.js',
  'apiVersion': ?apiVersion,
};

void main() {
  group('metadata repo apiVersion opsional (backward compatible)', () {
    test('index lama tanpa apiVersion tetap terbaca dan kompatibel', () {
      final s = RepoSource.fromJson(_entry());
      expect(s.apiVersion, isNull);
      expect(s.apiCompatibility, SecondaryExtensionCompatibility.compatible);
      expect(s.apiIncompatibilityReason, isNull);
      expect(s.toJson().containsKey('apiVersion'), isFalse);
    });

    test('apiVersion 1 kompatibel dan roundtrip', () {
      final s = RepoSource.fromJson(_entry(1));
      expect(s.apiVersion, 1);
      expect(s.apiCompatibility, SecondaryExtensionCompatibility.compatible);
      expect(RepoSource.fromJson(s.toJson()).apiVersion, 1);
    });

    test('apiVersion 2 tooNew dengan alasan', () {
      final s = RepoSource.fromJson(_entry(2));
      expect(s.apiCompatibility, SecondaryExtensionCompatibility.tooNew);
      expect(s.apiIncompatibilityReason, contains('lebih baru'));
    });

    test('apiVersion 0 tooOld, rusak invalid, string angka diterima', () {
      expect(
        RepoSource.fromJson(_entry(0)).apiCompatibility,
        SecondaryExtensionCompatibility.tooOld,
      );
      expect(
        RepoSource.fromJson(_entry('rusak')).apiCompatibility,
        SecondaryExtensionCompatibility.invalid,
      );
      expect(RepoSource.fromJson(_entry('1')).apiVersion, 1);
    });
  });
}
