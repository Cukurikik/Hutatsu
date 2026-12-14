/// Lua `string.format` subset implemented in Dart (ronde 56
/// re-review 3): one parser validates, measures, and executes,
/// so no second formatter can interpret a segment the cap
/// accounting did not see. The interpreter delegate
/// (lua_dardo_plus `_strFormat` plus package:sprintf) treated
/// any literal segment starting with `%` as a conversion and
/// handed it whole to sprintf, whose positional `%1$s` repeats
/// one argument past the 16 MiB cap while an estimator
/// counting only interpreter tags saw nothing (20,000,000
/// chars from `rep("%1$s", 10)` over a 2,000,000-char
/// `__tostring`; 20,000,000 from `"%1$20000000s"` with no evil
/// argument at all). Delegation is gone; this file is the
/// whole formatter, and the estimator/delegate mismatch class
/// with it.
///
/// Supported subset, declared: `%s %d %i %u %x %X %o %f %c %%`
/// with `-`, `+`, space, `#`, `0` flags (any combination),
/// decimal width, and `.precision`. Anything else — positional
/// `%1$s`, `*` width/precision, length modifiers (`%lls`),
/// `%e`/`%g`/`%q`, a trailing `%`, flags or width on `%%` —
/// fails visibly with a Lua-style `invalid option` error
/// instead of being reinterpreted by a second parser.
///
/// Semantics follow real Lua for the supported subset, with
/// the interpreter's existing leniencies kept where they do
/// not touch the cap: an explicit nil/bool/table numeric
/// argument formats as 0 (the delegate read it with
/// `toInteger`/`toNumber`, which answer 0), extra arguments
/// are ignored, and `%s` receives the caller's `__tostring`
/// conversion exactly once. Where the delegate was simply
/// wrong against Lua, Lua wins: `%d`/`%f` coerce numeric
/// strings and float arguments (the delegate answered 0),
/// `%u`/`%x`/`%o` reinterpret negative values as unsigned
/// 64-bit (the delegate printed `-1` / a 53-bit mask),
/// `%.0d` of 0 is empty, `%5c` pads, and `%.s` is precision
/// 0. `%f` rounding keeps the delegate's (and LuaJ/Shosetsu's)
/// shortest-repr half-up digits, so `%.2f` of 1.005 stays
/// `1.01`, not C's exact-binary `1.00`.
///
/// Cap contract: the result never exceeds the caller's
/// `maxLength`. Pass 1 parses the whole format (syntax,
/// width/precision bounds, missing arguments, a floor length)
/// before any `%s` conversion callback runs, so refusal has
/// no `__tostring` side effects. Pass 2 re-scans with the
/// same parser and checks each piece's exact length against
/// the remaining budget before allocating its padding or zero
/// run; a `%s` argument is converted once and measured as
/// the string that will be emitted.
library;

/// A format refusal: [message] is a sprintf-style template
/// (`%%` for a literal percent, `%d` for an argument number)
/// for the runtime's `error2`, [args] its substitutions.
class LuaFormatException implements Exception {
  const LuaFormatException(this.message, [this.args = const []]);

  final String message;
  final List<Object?> args;

  @override
  String toString() => 'LuaFormatException: $message $args';
}

const _tooLarge = LuaFormatException('string.format result too large');

typedef _Spec = ({
  bool left,
  bool plus,
  bool space,
  bool alt,
  bool zero,
  int width,
  int? precision,
  String conversion,
  int end,
});

/// Formats [fmt] against [argCount] value arguments (the
/// format string itself is not counted). [numberArg] answers
/// the raw numeric view of argument `index` (0-based): a
/// [num], a [String] to coerce Lua-style, or null for the
/// lenient zero (nil/bool/table); it must be side-effect
/// free, because pass 1 may read it to bound a `%f` piece
/// (finite values force precision digits, `inf`/`nan` do
/// not). [stringArg] answers the `%s` view, converting
/// through `__tostring` in the caller; it is called at most
/// once per `%s` conversion, in order, and only after the
/// whole format has validated.
String formatLuaString(
  String fmt, {
  required int maxLength,
  required int argCount,
  required Object? Function(int index) numberArg,
  required String Function(int index) stringArg,
}) {
  // Pass 1: parse only. Syntax, width/precision bounds,
  // missing arguments, and a floor length are all refused
  // before any %s conversion side effect can run.
  var conversions = 0;
  var floor = 0;
  _scan(fmt, maxLength, (start, end, spec) {
    if (spec == null) {
      floor += end - start;
    } else if (spec.conversion == '%') {
      floor += 1;
    } else {
      final argIndex = conversions;
      conversions++;
      final precision = spec.precision;
      if (precision != null &&
          precision > maxLength &&
          'diuxXof'.contains(spec.conversion)) {
        // Integer/float precision forces that many digits.
        // (%s precision only truncates; %c ignores it.)
        throw _tooLarge;
      }
      // A true lower bound on the piece length, so a format
      // that cannot fit is refused before any %s conversion:
      // integer precision is a minimum digit count, a finite
      // %f body is at least precision digits plus digit and
      // point, %c is one character. (%s core length is only
      // known after conversion, so its floor is the width.)
      var pieceFloor = spec.width;
      final conversion = spec.conversion;
      if (conversion == 'c') {
        if (pieceFloor < 1) pieceFloor = 1;
      } else if ('diuxXo'.contains(conversion)) {
        final minDigits = precision ?? 1;
        if (pieceFloor < minDigits) pieceFloor = minDigits;
      } else if (conversion == 'f') {
        final value = _doubleArg(
          argIndex < argCount ? numberArg(argIndex) : null,
        );
        final minBody = value.isFinite
            ? ((precision ?? 6) == 0 ? 1 : (precision ?? 6) + 2)
            : 3;
        if (pieceFloor < minBody) pieceFloor = minBody;
      }
      floor += pieceFloor;
    }
    if (floor > maxLength) throw _tooLarge;
  });
  if (conversions > argCount) {
    throw LuaFormatException(
      "bad argument #%d to 'format' (no value)",
      [argCount + 2],
    );
  }

  // Pass 2: same parser, exact lengths. Each piece is
  // checked against the remaining budget before its padding
  // or zero run is allocated, so the buffer never holds more
  // than maxLength characters.
  final out = StringBuffer();
  var total = 0;
  var argIndex = 0;
  _scan(fmt, maxLength, (start, end, spec) {
    if (spec == null) {
      final length = end - start;
      if (length > maxLength - total) throw _tooLarge;
      out.write(fmt.substring(start, end));
      total += length;
      return;
    }
    if (spec.conversion == '%') {
      if (total >= maxLength) throw _tooLarge;
      out.write('%');
      total += 1;
      return;
    }
    final piece = _convert(
      spec,
      argIndex,
      maxLength - total,
      numberArg,
      stringArg,
    );
    argIndex++;
    out.write(piece);
    total += piece.length;
  });
  return out.toString();
}

/// Visits literal runs as `(start, end, null)` and conversions
/// as `(start, end, spec)`, in order. The single parser both
/// passes share — there is no second interpretation of a
/// segment anywhere.
void _scan(
  String fmt,
  int maxLength,
  void Function(int start, int end, _Spec? spec) visit,
) {
  var i = 0;
  var literalStart = 0;
  while (i < fmt.length) {
    if (fmt.codeUnitAt(i) != 0x25) {
      i++;
      continue;
    }
    if (i > literalStart) visit(literalStart, i, null);
    final spec = _parseSpec(fmt, i, maxLength);
    visit(i, spec.end, spec);
    i = spec.end;
    literalStart = i;
  }
  if (fmt.length > literalStart) visit(literalStart, fmt.length, null);
}

_Spec _parseSpec(String fmt, int start, int maxLength) {
  var i = start + 1;
  var left = false;
  var plus = false;
  var space = false;
  var alt = false;
  var zero = false;
  var sawFlag = false;
  while (i < fmt.length) {
    final flag = fmt[i];
    if (flag == '-') {
      left = true;
    } else if (flag == '+') {
      plus = true;
    } else if (flag == ' ') {
      space = true;
    } else if (flag == '#') {
      alt = true;
    } else if (flag == '0') {
      zero = true;
    } else {
      break;
    }
    sawFlag = true;
    i++;
  }
  var width = 0;
  while (i < fmt.length && _isDigit(fmt[i])) {
    width = width * 10 + (fmt.codeUnitAt(i) - 48);
    // A conversion piece is at least its width long, so a
    // width past the cap can never fit. Refusing here also
    // keeps a thousand-digit width from overflowing.
    if (width > maxLength) throw _tooLarge;
    i++;
  }
  int? precision;
  if (i < fmt.length && fmt[i] == '.') {
    i++;
    var value = 0;
    while (i < fmt.length && _isDigit(fmt[i])) {
      value = value * 10 + (fmt.codeUnitAt(i) - 48);
      // Saturate one past the cap: enough for the pass-1
      // bound check and for %s truncation accounting, and a
      // thousand-digit precision cannot overflow.
      if (value > maxLength) value = maxLength + 1;
      i++;
    }
    precision = value;
  }
  if (i >= fmt.length) {
    throw const LuaFormatException(
      "invalid option '%%' to 'format'",
    );
  }
  final conversion = fmt[i];
  i++;
  if (!'sdiuxXofc%'.contains(conversion)) {
    throw LuaFormatException(
      "invalid option '%%$conversion' to 'format'",
    );
  }
  if (conversion == '%' && (sawFlag || width > 0 || precision != null)) {
    throw const LuaFormatException(
      "invalid option '%%' with flags, width or precision "
      "to 'format'",
    );
  }
  return (
    left: left,
    plus: plus,
    space: space,
    alt: alt,
    zero: zero,
    width: width,
    precision: precision,
    conversion: conversion,
    end: i,
  );
}

bool _isDigit(String ch) =>
    ch.compareTo('0') >= 0 && ch.compareTo('9') <= 0;

String _convert(
  _Spec spec,
  int argIndex,
  int remaining,
  Object? Function(int index) numberArg,
  String Function(int index) stringArg,
) {
  switch (spec.conversion) {
    case 's':
      return _convertString(spec, stringArg(argIndex), remaining);
    case 'c':
      return _convertChar(
        spec,
        _integerArg(numberArg(argIndex), argIndex),
        argIndex,
        remaining,
      );
    case 'f':
      return _convertFloat(
        spec,
        _doubleArg(numberArg(argIndex)),
        remaining,
      );
    default:
      return _convertInt(
        spec,
        _integerArg(numberArg(argIndex), argIndex),
        remaining,
      );
  }
}

/// Assembles sign + prefix + body + padding, refusing before
/// [buildBody] allocates a zero run or truncation copy that
/// cannot fit [remaining]. [bodyLength] must be exact.
String _finish(
  _Spec spec,
  String sign,
  String prefix,
  int bodyLength,
  String Function() buildBody,
  int remaining, {
  required bool zeroPad,
}) {
  final coreLength = sign.length + prefix.length + bodyLength;
  final length = spec.width > coreLength ? spec.width : coreLength;
  if (length > remaining) throw _tooLarge;
  final body = buildBody();
  final padding = length - coreLength;
  if (padding == 0) return '$sign$prefix$body';
  if (spec.left) return '$sign$prefix$body${' ' * padding}';
  if (zeroPad && spec.zero) {
    return '$sign$prefix${'0' * padding}$body';
  }
  return '${' ' * padding}$sign$prefix$body';
}

String _convertString(_Spec spec, String value, int remaining) {
  var length = value.length;
  final precision = spec.precision;
  if (precision != null && length > precision) length = precision;
  return _finish(
    spec,
    '',
    '',
    length,
    () => length == value.length ? value : value.substring(0, length),
    remaining,
    zeroPad: false,
  );
}

String _convertChar(
  _Spec spec,
  int value,
  int argIndex,
  int remaining,
) {
  if (value < 0 || value > 0x10FFFF) {
    throw LuaFormatException(
      "bad argument #%d to 'format' "
      '(character code out of range)',
      [argIndex + 2],
    );
  }
  final char = String.fromCharCode(value);
  return _finish(
    spec,
    '',
    '',
    char.length,
    () => char,
    remaining,
    zeroPad: false,
  );
}

String _convertInt(_Spec spec, int value, int remaining) {
  final conversion = spec.conversion;
  final signed = conversion == 'd' || conversion == 'i';
  var sign = '';
  var prefix = '';
  String digits;
  if (signed) {
    if (value < 0) {
      sign = '-';
      digits = value.toString().substring(1);
    } else {
      sign = spec.plus ? '+' : (spec.space ? ' ' : '');
      digits = '$value';
    }
  } else {
    // Lua reinterprets the signed 64-bit value as unsigned.
    final unsigned = BigInt.from(value).toUnsigned(64);
    final radix = conversion == 'o'
        ? 8
        : (conversion == 'u' ? 10 : 16);
    digits = unsigned.toRadixString(radix);
    if (conversion == 'X') digits = digits.toUpperCase();
    if (spec.alt && value != 0) {
      if (conversion == 'x') prefix = '0x';
      if (conversion == 'X') prefix = '0X';
    }
  }
  // Precision is the minimum digit count; %.0d of 0 is empty
  // (except %#o, which keeps its forced leading zero).
  var minDigits = spec.precision ?? 1;
  if (spec.precision == 0 && value == 0) {
    digits = spec.alt && conversion == 'o' ? '0' : '';
    minDigits = digits.length;
  }
  if (spec.alt &&
      conversion == 'o' &&
      value != 0 &&
      !digits.startsWith('0') &&
      minDigits < digits.length + 1) {
    minDigits = digits.length + 1;
  }
  final zeroDigits =
      minDigits > digits.length ? minDigits - digits.length : 0;
  return _finish(
    spec,
    sign,
    prefix,
    zeroDigits + digits.length,
    () => '${'0' * zeroDigits}$digits',
    remaining,
    // The 0 flag is ignored when a precision is given.
    zeroPad: spec.precision == null,
  );
}

String _convertFloat(_Spec spec, double value, int remaining) {
  final precision = spec.precision ?? 6;
  if (value.isNaN) {
    return _finish(
      spec,
      spec.plus ? '+' : (spec.space ? ' ' : ''),
      '',
      3,
      () => 'nan',
      remaining,
      zeroPad: false,
    );
  }
  final sign = value.isNegative
      ? '-'
      : (spec.plus ? '+' : (spec.space ? ' ' : ''));
  if (value.isInfinite) {
    return _finish(
      spec,
      sign,
      '',
      3,
      () => 'inf',
      remaining,
      zeroPad: false,
    );
  }
  // Shortest-repr digits, rounded half-up — the delegate's
  // and LuaJ's digits, so %.2f of 1.005 stays 1.01.
  final (digits, exponent) = _shortestDigits(value.abs());
  final shift = exponent + precision;
  final String scaledDigits;
  final int trailingZeros;
  if (shift >= 0) {
    scaledDigits = digits;
    trailingZeros = shift;
  } else {
    final keep = digits.length + shift;
    if (keep < 0) {
      scaledDigits = '0';
    } else {
      final kept = digits.substring(0, keep);
      final dropped = keep < digits.length ? digits[keep] : '0';
      if (dropped.compareTo('5') >= 0) {
        scaledDigits = _incrementDigits(kept);
      } else {
        scaledDigits = kept.isEmpty ? '0' : kept;
      }
    }
    trailingZeros = 0;
  }
  final scaledLength = scaledDigits.length + trailingZeros;
  final integerLength =
      scaledLength > precision ? scaledLength - precision : 1;
  final bodyLength = integerLength +
      ((precision > 0 || spec.alt) ? 1 + precision : 0);
  return _finish(
    spec,
    sign,
    '',
    bodyLength,
    () {
      final scaled = trailingZeros == 0
          ? scaledDigits
          : '$scaledDigits${'0' * trailingZeros}';
      final integerPart = scaledLength > precision
          ? scaled.substring(0, scaledLength - precision)
          : '0';
      if (precision == 0) {
        return spec.alt ? '$integerPart.' : integerPart;
      }
      final fractionPart = scaledLength >= precision
          ? scaled.substring(scaledLength - precision)
          : '${'0' * (precision - scaledLength)}$scaled';
      return '$integerPart.$fractionPart';
    },
    remaining,
    zeroPad: true,
  );
}

/// `digits` as an integer times 10^exponent, from the double's
/// shortest round-trip decimal text, with no leading or
/// trailing zeros (zero itself is `('0', 0)`).
(String, int) _shortestDigits(double abs) {
  if (abs == 0) return ('0', 0);
  var text = abs.toString();
  var exponent = 0;
  final eIndex = text.indexOf('e');
  if (eIndex >= 0) {
    exponent = int.parse(text.substring(eIndex + 1));
    text = text.substring(0, eIndex);
  }
  final dot = text.indexOf('.');
  String digits;
  if (dot >= 0) {
    final fraction = text.substring(dot + 1);
    digits = text.substring(0, dot) + fraction;
    exponent -= fraction.length;
  } else {
    digits = text;
  }
  var start = 0;
  while (start < digits.length - 1 && digits[start] == '0') {
    start++;
  }
  digits = digits.substring(start);
  var end = digits.length;
  while (end > 1 && digits[end - 1] == '0') {
    end--;
    exponent++;
  }
  return (digits.substring(0, end), exponent);
}

String _incrementDigits(String digits) {
  final chars = digits.split('');
  var i = chars.length - 1;
  while (i >= 0 && chars[i] == '9') {
    chars[i] = '0';
    i--;
  }
  if (i < 0) return '1${chars.join()}';
  chars[i] = String.fromCharCode(chars[i].codeUnitAt(0) + 1);
  return chars.join();
}

int _integerArg(Object? arg, int argIndex) {
  final number = _numberValue(arg);
  // Nil/bool/table/non-numeric string: the delegate's
  // toInteger answered 0; keep that leniency.
  if (number == null) return 0;
  if (number is int) return number;
  final value = number.toDouble();
  if (!value.isFinite ||
      value >= 9223372036854775808.0 ||
      value < -9223372036854775808.0) {
    throw LuaFormatException(
      "bad argument #%d to 'format' "
      '(number has no integer representation)',
      [argIndex + 2],
    );
  }
  return value.toInt();
}

double _doubleArg(Object? arg) => _numberValue(arg)?.toDouble() ?? 0.0;

num? _numberValue(Object? arg) {
  if (arg is num) return arg;
  if (arg is String) return _parseLuaNumber(arg);
  return null;
}

/// Lua string-to-number coercion for format arguments:
/// surrounding spaces, decimal and hex integers, hex floats,
/// and the `inf`/`nan` spellings strtod accepts.
num? _parseLuaNumber(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  var body = trimmed.toLowerCase();
  var sign = 1;
  if (body.startsWith('+')) {
    body = body.substring(1);
  } else if (body.startsWith('-')) {
    sign = -1;
    body = body.substring(1);
  }
  if (body == 'inf' || body == 'infinity') {
    return sign * double.infinity;
  }
  if (body == 'nan') return double.nan;
  if (body.startsWith('0x')) {
    return _parseHexNumber(body.substring(2), sign);
  }
  return double.tryParse(trimmed);
}

num? _parseHexNumber(String hex, int sign) {
  if (hex.isEmpty) return null;
  var exponent = 0;
  var mantissa = hex;
  final pIndex = hex.indexOf('p');
  if (pIndex >= 0) {
    final parsed = int.tryParse(hex.substring(pIndex + 1));
    if (parsed == null) return null;
    exponent = parsed;
    mantissa = hex.substring(0, pIndex);
  }
  final dot = mantissa.indexOf('.');
  if (dot < 0 && pIndex < 0) {
    final value = int.tryParse(mantissa, radix: 16);
    return value == null ? null : sign * value;
  }
  final integerPart = dot < 0 ? mantissa : mantissa.substring(0, dot);
  final fractionPart = dot < 0 ? '' : mantissa.substring(dot + 1);
  if (integerPart.isEmpty && fractionPart.isEmpty) return null;
  var value = 0.0;
  if (integerPart.isNotEmpty) {
    final parsed = int.tryParse(integerPart, radix: 16);
    if (parsed == null) return null;
    value = parsed.toDouble();
  }
  var place = 1.0 / 16;
  for (var i = 0; i < fractionPart.length; i++) {
    final digit = int.tryParse(fractionPart[i], radix: 16);
    if (digit == null) return null;
    value += digit * place;
    place /= 16;
  }
  // 2^exponent by repeated scaling; the exponent of a real
  // format argument is small, and infinity/zero saturate.
  var scale = 1.0;
  final steps = exponent.abs() > 2100 ? 2100 : exponent.abs();
  for (var i = 0; i < steps; i++) {
    scale *= 2;
  }
  return sign * value * (exponent < 0 ? 1 / scale : scale);
}
