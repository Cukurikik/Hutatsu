import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/app_text.dart';
import 'package:hutatsu/core/theme/app_theme.dart';
import 'package:hutatsu/core/ui/poster_card.dart';

/// UR11: hierarki tipografi, tinggi baris Indonesia/Jepang,
/// pemotongan judul konsisten.
void main() {
  const id = Locale('id');
  const ja = Locale('ja');

  test('CJK locales get taller lines, Latin keeps tuned heights', () {
    expect(AppText.isCjkLocale(ja), isTrue);
    expect(AppText.isCjkLocale(const Locale('zh')), isTrue);
    expect(AppText.isCjkLocale(id), isFalse);
    expect(AppText.isCjkLocale(null), isFalse);
    expect(AppText.bodyLineHeight(id), 1.35);
    expect(AppText.bodyLineHeight(ja), greaterThan(AppText.bodyLineHeight(id)));
    expect(AppText.titleLineHeight(ja), greaterThan(AppText.titleLineHeight(id)));
    expect(AppText.bodyFor(id).height, AppText.body.height);
    expect(AppText.captionFor(id).height, AppText.caption.height);
  });

  test('section hierarchy: same size/weight, tracking adapts', () {
    final idStyle = AppText.sectionTitleFor(id);
    final jaStyle = AppText.sectionTitleFor(ja);
    expect(jaStyle.fontSize, idStyle.fontSize);
    expect(jaStyle.fontWeight, idStyle.fontWeight);
    expect(jaStyle.letterSpacing, 0);
    expect(idStyle.letterSpacing, lessThan(0));
    expect(jaStyle.height, greaterThan(idStyle.height!));
    // Hierarchy order never inverts.
    expect(AppText.largeTitle.fontSize, greaterThan(AppText.title.fontSize!));
    expect(AppText.title.fontSize, greaterThan(AppText.sectionTitle.fontSize!));
    expect(AppText.sectionTitle.fontSize, greaterThan(AppText.headline.fontSize!));
    expect(AppText.headline.fontSize, greaterThan(AppText.body.fontSize!));
    expect(AppText.body.fontSize, greaterThan(AppText.caption.fontSize!));
  });

  test('card title height reservation matches the style exactly', () {
    for (final locale in [id, ja]) {
      final style = AppText.cardTitleFor(locale);
      final expected =
          (style.fontSize! * style.height!).ceilToDouble() * 2;
      expect(AppText.cardTitleHeight(locale), expected);
    }
    expect(
      AppText.cardTitleHeight(ja),
      greaterThanOrEqualTo(AppText.cardTitleHeight(id)),
    );
    // Scaled text reserves scaled height.
    expect(
      AppText.cardTitleHeight(id, textScaler: const TextScaler.linear(2)),
      greaterThan(AppText.cardTitleHeight(id)),
    );
  });

  test('theme text scale maps onto AppText, locale-aware', () {
    final latin = buildAppTheme(locale: id).textTheme;
    final cjk = buildAppTheme(locale: ja).textTheme;
    expect(latin.titleLarge!.fontSize, AppText.sectionTitle.fontSize);
    expect(latin.bodyMedium!.height, AppText.bodyLineHeight(id));
    expect(cjk.bodyMedium!.height, AppText.bodyLineHeight(ja));
    expect(cjk.displayLarge!.letterSpacing, 0);
    // Default (no locale) is the Latin scale existing callers saw.
    expect(buildAppTheme().textTheme.bodyMedium!.height, 1.35);
  });

  testWidgets('poster title truncates consistently in id and ja', (
    tester,
  ) async {
    for (final locale in [id, ja]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('id'), Locale('ja')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: SizedBox(
              width: 120,
              child: PosterCardTitle(
                title: 'Judul yang sangat panjang sekali untuk kartu poster',
                width: 120,
                maxHeight: 60,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final text = tester.widget<Text>(
        find.text('Judul yang sangat panjang sekali untuk kartu poster'),
      );
      expect(text.maxLines, 2);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.style!.height, AppText.cardTitleFor(locale).height);
      expect(tester.takeException(), isNull);
    }
  });
}

