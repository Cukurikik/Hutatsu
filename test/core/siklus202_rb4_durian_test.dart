import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_config.dart';

// Siklus202 durian: publicDownloadsSubDir/normalizePublicDownloadsSubDir
// passed traversal segments through untouched. A show title of '..'
// (the caller's _safe keeps dots) or a tampered journal sharedSubDir
// ('../../etc', '/abs') escaped the public Downloads folder when the
// result was joined into a Directory path. Fail closed to the plain
// Hutatsu folder; legitimate one-segment titles and stored
// 'Hutatsu/Show' / 'Other/Show' paths stay exactly as before.
void main() {
  test('traversal titles fail closed, legit title exact', () {
    expect(publicDownloadsSubDir('Show'), 'Hutatsu/Show');
    expect(publicDownloadsSubDir('..'), 'Hutatsu');
    expect(publicDownloadsSubDir('.'), 'Hutatsu');
    expect(publicDownloadsSubDir(''), 'Hutatsu');
    expect(publicDownloadsSubDir('a/b'), 'Hutatsu');
    expect(publicDownloadsSubDir(r'a\b'), 'Hutatsu');
  });

  test('tampered stored subDir fails closed, legit paths exact', () {
    expect(normalizePublicDownloadsSubDir('Hutatsu/Show'), 'Hutatsu/Show');
    expect(normalizePublicDownloadsSubDir('Other/Show'), 'Other/Show');
    expect(normalizePublicDownloadsSubDir('Hutatsu'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir(null), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir(''), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir('../../etc'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir('/abs/path'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir('Hutatsu/../../x'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir('Hutatsu/..'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir('Hutatsu//Show'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir('Hutatsu/./Show'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir(r'..\..\win'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir(r'C:\win'), 'Hutatsu');
    expect(normalizePublicDownloadsSubDir('Hutatsu/Show/'), 'Hutatsu');
  });
}
