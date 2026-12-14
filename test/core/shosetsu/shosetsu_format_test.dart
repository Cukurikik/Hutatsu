// Ronde 56 re-review 3: the Dart string.format subset that
// replaced delegation to the interpreter + sprintf, whose
// positional %1$s segments repeated one argument past the
// 16 MiB cap. One parser validates, measures, and executes;
// these tests pin the normal subset, the visible failures,
// the exact cap, and a seeded fuzz over random format
// segments proving the result never exceeds the cap.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_format.dart';

String fmt(
  String format,
  List<Object?> args, {
  int maxLength = 16 * 1024 * 1024,
  List<String>? stringArgs,
}) {
  return formatLuaString(
    format,
    maxLength: maxLength,
    argCount: args.length,
    numberArg: (index) => args[index],
    stringArg: (index) =>
        stringArgs != null ? stringArgs[index] : '${args[index]}',
  );
}

void main() {
  group('shosetsu format subset', () {
    test('ordinary extension formats', () {
      expect(
        fmt('%d %s %.2f %02d %-10s|', [42, 'hi', 1.005, 7, 'ab']),
        '42 hi 1.01 07 ab        |',
      );
      expect(
        fmt('%x %X %o %u %i %c %%', [255, 255, 8, 42, -3, 65]),
        'ff FF 10 42 -3 A %',
      );
      expect(
        fmt('%+d % d %#x %#o %05d %-5d|', [42, 42, 255, 8, -42, 42]),
        '+42  42 0xff 010 -0042 42   |',
      );
      expect(fmt('Chapter %d: %s', [12, 'Dawn']), 'Chapter 12: Dawn');
      expect(fmt('%s/%s', [null, 'x'], stringArgs: ['nil', 'x']), 'nil/x');
      expect(fmt('100%% done', []), '100% done');
      // Lua parses the space flag: "% d" is a conversion.
      expect(fmt('100% done', [7]), '100 7one');
      expect(fmt('%s', ['a', 'ignored']), 'a');
    });

    test('integer precision, flags, unsigned reinterpretation', () {
      expect(fmt('%.5d %.0d %.0d', [42, 0, 5]), '00042  5');
      // 0 flag ignored with precision, as in Lua/C.
      expect(fmt('%08.5d', [42]), '   00042');
      expect(fmt('%0-5d|', [42]), '42   |');
      expect(fmt('%x %u %o', [-1, -1, -1]),
          'ffffffffffffffff 18446744073709551615 '
          '1777777777777777777777');
      expect(fmt('%#.0o %.0x %#x', [0, 0, 0]), '0  0');
      expect(fmt('%d', [9223372036854775807]), '9223372036854775807');
      expect(fmt('%d', [-9223372036854775808]), '-9223372036854775808');
    });

    test('float shortest-repr half-up rounding', () {
      expect(fmt('%f %.0f %.1f', [1.5, 2.5, 9.99]), '1.500000 3 10.0');
      expect(fmt('%.2f %.2f %.2f', [2.675, 1.005, 0.125]),
          '2.68 1.01 0.13');
      expect(fmt('%10.3f|%-10.3f|%010.3f', [1.5, 1.5, -1.5]),
          '     1.500|1.500     |-00001.500');
      expect(fmt('%.20f', [0.1]), '0.10000000000000000000');
      expect(fmt('%f %f %+f % f', [double.nan, double.infinity,
          double.infinity, 1.5]), 'nan inf +inf  1.500000');
      expect(fmt('%f', [-0.0]), '-0.000000');
      expect(fmt('%#.0f', [2.0]), '2.');
      expect(fmt('%f', [1e21]), '1000000000000000000000.000000');
      expect(fmt('%.6f', [0.00000123]), '0.000001');
    });

    test('coercion and lenient zero', () {
      expect(fmt('%d %d %f', [3.7, '42', '1.5']), '3 42 1.500000');
      expect(fmt('%d %f %x', [null, null, true]), '0 0.000000 0');
      expect(fmt('%d %d', ['0x10', ' 7 ']), '16 7');
      expect(fmt('%5c|%-5c|%c', [65, 65, 128512]), '    A|A    |😀');
      expect(fmt('%05s|%.3s|%5.2s|%.s|', ['hi', 'hello', 'hello', 'hi']),
          '   hi|hel|   he||');
    });

    test('unsupported segments fail visibly, never reinterpret', () {
      for (final format in [
        '%1\$s',
        '%2\$s',
        '%1\$20000000s',
        '%s%1\$s%1\$s',
        '%*s',
        '%.*f',
        '%lls',
        '%e',
        '%g',
        '%q',
        '%y',
        '%5%',
        '%',
        'abc%',
        '%5-d',
      ]) {
        expect(
          () => fmt(format, ['x', 'y', 'z']),
          throwsA(isA<LuaFormatException>()),
          reason: format,
        );
      }
    });

    test('missing argument and range errors name the argument', () {
      expect(
        () => fmt('%s%s', ['a']),
        throwsA(isA<LuaFormatException>()
            .having((e) => e.args, 'args', [3])),
      );
      expect(() => fmt('%d', [1e30]), throwsA(isA<LuaFormatException>()));
      expect(() => fmt('%c', [-1]), throwsA(isA<LuaFormatException>()));
      expect(
          () => fmt('%c', [0x110000]), throwsA(isA<LuaFormatException>()));
    });

    test('cap is exact, checked before padding allocates', () {
      expect(fmt('%s%s', ['12345', '12345'], maxLength: 10), '1234512345');
      expect(() => fmt('%s%s', ['12345', '123456'], maxLength: 10),
          throwsA(isA<LuaFormatException>()));
      expect(fmt('%10d', [1], maxLength: 10), '         1');
      expect(() => fmt('%11d', [1], maxLength: 10),
          throwsA(isA<LuaFormatException>()));
      expect(fmt('%.8f', [1.5], maxLength: 10), '1.50000000');
      expect(() => fmt('%.9f', [1.5], maxLength: 10),
          throwsA(isA<LuaFormatException>()));
      // %s precision only truncates, so a huge precision over
      // a short string still fits.
      expect(fmt('%.20000000s', ['hi'], maxLength: 10), 'hi');
      // The re-review probes at unit scale.
      expect(
        () => fmt('%1\$s' * 10, ['x' * 200], maxLength: 1000),
        throwsA(isA<LuaFormatException>()),
      );
    });

    test('refusal runs no string conversion', () {
      var calls = 0;
      String counted(int index) {
        calls++;
        return 'hi';
      }

      for (final format in [
        '%s%1\$s',
        '%s%s',
        '%20000000d%s',
        '%s%.99f',
        // Finite %f precision at the cap boundary: the piece
        // alone cannot fit, refused before conversion.
        '%s%.50f',
        'ab%.49d%s',
      ]) {
        calls = 0;
        expect(
          () => formatLuaString(
            format,
            maxLength: 50,
            argCount: format == '%s%s' ? 1 : 2,
            numberArg: (index) => 1,
            stringArg: counted,
          ),
          throwsA(isA<LuaFormatException>()),
          reason: format,
        );
        expect(calls, 0, reason: format);
      }
    });

    test('seeded fuzz: result never exceeds the cap', () {
      final random = Random(56);
      const tokens = [
        '%s', '%d', '%i', '%u', '%x', '%X', '%o', '%f', '%c', '%%',
        '%1\$s', '%2\$d', '%*s', '%lls', '%05d', '%-10s', '%.2f',
        '%q', '%e', '%g', '%y', '%', 'abc', ' ', '%200s', '%.300s',
        '%+d', '%#x', '%5%', '%.s', '%0-5d', '%999999999d',
        '%.999999f', '\$', '*', '.', '0', '-', '%10.3f', '% d',
      ];
      const numberPool = <Object?>[
        42, -7, 0, 3.7, '42', 'x', null, true, 1e30, -1, 65,
        double.infinity, double.nan, '0x1F', 2.675,
      ];
      final stringPool = ['hi', 'x' * 300, '', 'nil', 'Chapter 12'];
      for (var iteration = 0; iteration < 4000; iteration++) {
        final tokenCount = 1 + random.nextInt(6);
        final format = [
          for (var i = 0; i < tokenCount; i++)
            tokens[random.nextInt(tokens.length)],
        ].join();
        final argCount = random.nextInt(5);
        final numbers = [
          for (var i = 0; i < argCount; i++)
            numberPool[random.nextInt(numberPool.length)],
        ];
        final strings = [
          for (var i = 0; i < argCount; i++)
            stringPool[random.nextInt(stringPool.length)],
        ];
        String run(int maxLength) => formatLuaString(
              format,
              maxLength: maxLength,
              argCount: argCount,
              numberArg: (index) => numbers[index],
              stringArg: (index) => strings[index],
            );
        String? small;
        try {
          small = run(257);
        } on LuaFormatException {
          small = null;
        }
        if (small != null) {
          expect(small.length, lessThanOrEqualTo(257), reason: format);
          // The cap never changes semantics: a result that
          // fits the small cap is byte-identical uncapped.
          expect(run(100000), small, reason: format);
        } else {
          // Refused at the small cap: either still refused, or
          // the uncapped result really is over the small cap.
          try {
            final big = run(100000);
            expect(big.length, greaterThan(257), reason: format);
          } on LuaFormatException {
            // Syntax/missing/range refusal at any cap.
          }
        }
      }
    });
  });
}
