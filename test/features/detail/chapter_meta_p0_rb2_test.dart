import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/chapter_meta.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

Episode chapter({String? date, String? scanlator}) => Episode(
      id: EntityId('c1'),
      title: 'Chapter 1',
      url: WebUrl('/c1'),
      number: 1,
      date: date,
      scanlator: scanlator,
    );

void main() {
  final now = DateTime(2026, 12, 21, 12);
  final l10n = lookupAppLocalizations(const Locale('en'));

  test('invisible scanlator from raw ingest shows no separator', () {
    expect(
      chapterMetaLine(
        l10n,
        chapter(scanlator: '​', date: now.toIso8601String()),
        now: now,
      ),
      'Today',
    );
  });

  test('epoch seconds and millis dates render relative', () {
    final twoDaysAgo = now.subtract(const Duration(days: 2));
    final secs = twoDaysAgo.millisecondsSinceEpoch ~/ 1000;
    expect(relativeDate(l10n, '$secs', now: now), '2 days ago');
    expect(
      relativeDate(l10n, '${twoDaysAgo.millisecondsSinceEpoch}', now: now),
      '2 days ago',
    );
  });

}
