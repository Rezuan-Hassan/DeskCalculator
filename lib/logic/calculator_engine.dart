import 'dart:math' as math;
import 'package:math_expressions/math_expressions.dart';

class CalculatorEngine {
  CalculatorEngine({this.useRadians = false});

  bool useRadians;
  double _memory = 0.0;
  bool _hasMemory = false;

  final math.Random _random = math.Random();
  final ShuntingYardParser _parser = ShuntingYardParser();

  double get memory => _memory;
  bool get hasMemory => _hasMemory;

  void memoryClear() {
    _memory = 0.0;
    _hasMemory = false;
  }

  void memoryAdd(double value) {
    if (value.isFinite) {
      _memory += value;
      _hasMemory = true;
    }
  }

  void memorySubtract(double value) {
    if (value.isFinite) {
      _memory -= value;
      _hasMemory = true;
    }
  }

  double? memoryRecall() => _hasMemory ? _memory : null;

  String randomValue() {
    final val = _random.nextDouble();
    return formatNumber(val);
  }

  /// Evaluates a display expression. Returns `null` if invalid or incomplete.
  double? tryEvaluate(String rawExpression) {
    try {
      final value = evaluate(rawExpression);
      if (value.isNaN || value.isInfinite) return null;
      return value;
    } catch (_) {
      return null;
    }
  }

  /// Returns a formatted live preview string, or `null` if expression is empty,
  /// invalid, or just a plain literal number.
  String? evaluatePreview(String rawExpression) {
    final trimmed = rawExpression.trim();
    if (trimmed.isEmpty) return null;

    // Avoid showing redundant preview when input is purely a single number.
    final plainNumberRegex = RegExp(r'^[−\-+]?\d*\.?\d+$');
    if (plainNumberRegex.hasMatch(trimmed)) return null;

    final value = tryEvaluate(trimmed);
    if (value == null) return null;
    return formatNumber(value);
  }

  /// Evaluates a display expression and throws [FormatException] on errors.
  double evaluate(String rawExpression) {
    String expr = rawExpression.trim();
    if (expr.isEmpty) {
      throw const FormatException('Empty expression');
    }

    // Remove trailing binary operators for live preview forgiveness only if
    // caller wants it; for strict evaluate we clean up whitespace & symbols.
    expr = expr
        .replaceAll(' ', '')
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('–', '-')
        .replaceAll(',', '');

    // Replace display superscripts and inverse tokens with canonical names.
    expr = expr
        .replaceAll('sin⁻¹', 'asinh_tmp_guard_asin')
        .replaceAll('sinh⁻¹', 'asinh')
        .replaceAll('cosh⁻¹', 'acosh')
        .replaceAll('tanh⁻¹', 'atanh')
        .replaceAll('asinh_tmp_guard_asin', 'asin')
        .replaceAll('cos⁻¹', 'acos')
        .replaceAll('tan⁻¹', 'atan')
        .replaceAll('log₂', 'logtwo')
        .replaceAll('²', '^(2)')
        .replaceAll('³', '^(3)')
        .replaceAll('EE', '*10^');

    // Auto-close unmatched opening parentheses so live preview stays fluid.
    int openParens = 0;
    for (int i = 0; i < expr.length; i++) {
      if (expr[i] == '(') openParens++;
      if (expr[i] == ')') openParens--;
    }
    if (openParens > 0) {
      expr += ')' * openParens;
    }

    // Handle scientific notation numbers written like 1.5e-4 or 2e+6.
    expr = _normalizeScientificNotation(expr);

    // Insert implicit multiplication (e.g., 2π, 2(3), (2)(3), 2sin(30), π(2)).
    expr = _insertImplicitMultiplication(expr);

    // Replace postfix percentage (e.g., 50% -> (50/100), (20+30)% -> ((20+30)/100)).
    expr = _rewritePercentages(expr);

    // Replace infix yth-root (xʸ√y -> (x)^(1/(y))).
    expr = _rewriteYthRoots(expr);

    // Replace postfix factorial (5! -> 120, (2+3)! -> 120).
    expr = _rewriteFactorials(expr);

    // Recursively rewrite functions (trig deg/rad, hyperbolics, logs, roots).
    expr = _rewriteFunctions(expr);

    // Replace constants π and standalone e.
    expr = _replaceConstants(expr);

    final parsed = _parser.parse(expr);
    final cm = ContextModel()
      ..bindVariable(Variable('kPI'), Number(math.pi))
      ..bindVariable(Variable('kE'), Number(math.e));

    final result = parsed.evaluate(EvaluationType.REAL, cm);
    if (result is num) {
      final d = result.toDouble();
      if (d.isNaN || d.isInfinite) {
        throw const FormatException('Undefined');
      }
      return d;
    }
    throw const FormatException('Invalid result');
  }

  /// Formats a numeric value cleanly for display without floating-point dust.
  String formatNumber(double value) {
    if (value.isNaN || value.isInfinite) return 'Error';

    // Snap near-zero floating point dust (e.g. sin(pi) = 1.22e-16).
    if (value.abs() < 1e-12) return '0';

    final absVal = value.abs();
    if (absVal >= 1e12 || absVal < 1e-8) {
      final sci = value.toStringAsExponential(8);
      final parts = sci.split('e');
      var mantissa = parts[0];
      if (mantissa.contains('.')) {
        mantissa = mantissa.replaceAll(RegExp(r'0+$'), '');
        mantissa = mantissa.replaceAll(RegExp(r'\.$'), '');
      }
      final exponent = parts[1].replaceFirst('+', '');
      return '${mantissa}e$exponent';
    }

    // Round to 10 significant digits to eliminate 0.1 + 0.2 = 0.30000000000000004.
    var rounded = value.toStringAsPrecision(10);
    if (rounded.contains('e') || rounded.contains('E')) {
      final num? parsed = double.tryParse(rounded);
      if (parsed != null) {
        rounded = parsed.toStringAsFixed(10);
      }
    }
    if (rounded.contains('.')) {
      rounded = rounded.replaceAll(RegExp(r'0+$'), '');
      rounded = rounded.replaceAll(RegExp(r'\.$'), '');
    }
    if (rounded == '-0') return '0';
    return rounded;
  }

  String _normalizeScientificNotation(String input) {
    final regex = RegExp(r'(\d+\.?\d*)[eE]([+\-]?\d+)');
    return input.replaceAllMapped(regex, (m) {
      return '(${m.group(1)}*(10^(${m.group(2)})))';
    });
  }

  String _insertImplicitMultiplication(String input) {
    final buffer = StringBuffer();
    bool isDigitOrDot(String ch) =>
        (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) || ch == '.';
    bool isLetter(String ch) {
      final c = ch.codeUnitAt(0);
      return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
    }

    for (int i = 0; i < input.length; i++) {
      final curr = input[i];
      if (i > 0) {
        final prev = input[i - 1];
        final prevIsValueEnd = isDigitOrDot(prev) ||
            prev == ')' ||
            prev == 'π' ||
            prev == '!' ||
            prev == '%' ||
            (prev == 'e' && (i < 2 || !isLetter(input[i - 2])));

        final currStartsValue = curr == '(' ||
            curr == 'π' ||
            curr == '√' ||
            curr == '∛' ||
            isLetter(curr);

        final prevIsClosing = prev == ')' || prev == 'π' || prev == '!' || prev == '%';
        final currIsDigit = isDigitOrDot(curr);

        // Don't insert '*' inside multi-letter function names or after '^'/'*'.
        if (prevIsValueEnd && currStartsValue && !isLetter(prev)) {
          buffer.write('*');
        } else if (prevIsClosing && currIsDigit) {
          buffer.write('*');
        } else if (prev == 'e' &&
            (i < 2 || !isLetter(input[i - 2])) &&
            (curr == '(' || curr == 'π' || curr == '√' || curr == '∛' || currIsDigit)) {
          buffer.write('*');
        } else if (prev == 'π' && curr == 'e') {
          buffer.write('*');
        }
      }
      buffer.write(curr);
    }
    return buffer.toString();
  }

  String _rewritePercentages(String input) {
    String expr = input;
    while (expr.contains('%')) {
      final idx = expr.indexOf('%');
      final span = _findPrecedingOperand(expr, idx);
      if (span == null) {
        throw const FormatException('Invalid percentage');
      }
      final operand = expr.substring(span.$1, span.$2);
      expr = '${expr.substring(0, span.$1)}(($operand)/100)${expr.substring(idx + 1)}';
    }
    return expr;
  }

  String _rewriteFactorials(String input) {
    String expr = input;
    while (expr.contains('!')) {
      final idx = expr.indexOf('!');
      final span = _findPrecedingOperand(expr, idx);
      if (span == null) {
        throw const FormatException('Invalid factorial');
      }
      final operand = expr.substring(span.$1, span.$2);
      final val = evaluate(operand);
      if (val < 0 || val > 170 || (val - val.round()).abs() > 1e-10) {
        throw const FormatException('Factorial requires non-negative integer');
      }
      final n = val.round();
      double fact = 1.0;
      for (int i = 2; i <= n; i++) {
        fact *= i;
      }
      expr = '${expr.substring(0, span.$1)}(${fact.toString()})${expr.substring(idx + 1)}';
    }
    return expr;
  }

  String _rewriteYthRoots(String input) {
    String expr = input;
    const token = 'ʸ√';
    while (expr.contains(token)) {
      final idx = expr.indexOf(token);
      final leftSpan = _findPrecedingOperand(expr, idx);
      final rightSpan = _findFollowingOperand(expr, idx + token.length);
      if (leftSpan == null || rightSpan == null) {
        throw const FormatException('Invalid root expression');
      }
      final base = expr.substring(leftSpan.$1, leftSpan.$2);
      final degree = expr.substring(rightSpan.$1, rightSpan.$2);
      final replacement = '(($base)^(1/($degree)))';
      expr = expr.substring(0, leftSpan.$1) +
          replacement +
          expr.substring(rightSpan.$2);
    }
    return expr;
  }

  String _rewriteFunctions(String input) {
    const knownFunctions = [
      'asinh',
      'acosh',
      'atanh',
      'logtwo',
      'sinh',
      'cosh',
      'tanh',
      'asin',
      'acos',
      'atan',
      'sin',
      'cos',
      'tan',
      'sqrt',
      'cbrt',
      'ln',
      'lg',
      '√',
      '∛',
    ];

    final out = StringBuffer();
    int i = 0;

    while (i < input.length) {
      String? matched;
      for (final fn in knownFunctions) {
        if (input.startsWith(fn, i)) {
          // Ensure we match complete token boundary when ASCII-starting.
          final afterIdx = i + fn.length;
          if (afterIdx < input.length && input[afterIdx] == '(') {
            matched = fn;
            break;
          }
          // Support shorthand like √9 or ∛27 without parentheses.
          if ((fn == '√' || fn == '∛') && afterIdx < input.length) {
            final rightSpan = _findFollowingOperand(input, afterIdx);
            if (rightSpan != null) {
              final rawArg = input.substring(rightSpan.$1, rightSpan.$2);
              final arg = _rewriteFunctions(rawArg);
              if (fn == '√') {
                out.write('sqrt($arg)');
              } else {
                out.write('(($arg)^(1/3))');
              }
              i = rightSpan.$2;
              matched = '__HANDLED__';
              break;
            }
          }
        }
      }

      if (matched == '__HANDLED__') continue;

      if (matched != null) {
        final openIdx = i + matched.length;
        final closeIdx = _findMatchingParen(input, openIdx);
        if (closeIdx == -1) {
          throw FormatException('Unclosed parenthesis for $matched');
        }
        final innerRaw = input.substring(openIdx + 1, closeIdx);
        final inner = _rewriteFunctions(innerRaw);
        out.write(_expandFunction(matched, inner));
        i = closeIdx + 1;
      } else {
        out.write(input[i]);
        i++;
      }
    }

    return out.toString();
  }

  String _expandFunction(String fn, String arg) {
    switch (fn) {
      case 'sin':
      case 'cos':
      case 'tan':
        if (useRadians) return '$fn($arg)';
        return '$fn(($arg)*kPI/180)';
      case 'asin':
        return useRadians ? 'arcsin($arg)' : '(arcsin($arg)*180/kPI)';
      case 'acos':
        return useRadians ? 'arccos($arg)' : '(arccos($arg)*180/kPI)';
      case 'atan':
        return useRadians ? 'arctan($arg)' : '(arctan($arg)*180/kPI)';
      case 'sinh':
        return '((kE^($arg)-kE^(-($arg)))/2)';
      case 'cosh':
        return '((kE^($arg)+kE^(-($arg)))/2)';
      case 'tanh':
        return '((kE^($arg)-kE^(-($arg)))/(kE^($arg)+kE^(-($arg))))';
      case 'asinh':
        return 'ln(($arg)+sqrt((($arg)^2)+1))';
      case 'acosh':
        return 'ln(($arg)+sqrt((($arg)^2)-1))';
      case 'atanh':
        return '(0.5*ln((1+($arg))/(1-($arg))))';
      case 'lg':
        return '(ln($arg)/ln(10))';
      case 'logtwo':
        return '(ln($arg)/ln(2))';
      case 'ln':
        return 'ln($arg)';
      case '√':
      case 'sqrt':
        return 'sqrt($arg)';
      case '∛':
      case 'cbrt':
        return '(($arg)^(1/3))';
      default:
        return '$fn($arg)';
    }
  }

  String _replaceConstants(String input) {
    // Replace π first.
    String expr = input.replaceAll('π', 'kPI');

    // Replace standalone Euler's number 'e' that isn't part of 'kE' or an identifier.
    final out = StringBuffer();
    bool isLetter(String ch) {
      final c = ch.codeUnitAt(0);
      return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
    }

    for (int i = 0; i < expr.length; i++) {
      final ch = expr[i];
      if (ch == 'e') {
        final prevIsLetter = i > 0 && isLetter(expr[i - 1]);
        final nextIsLetter = i + 1 < expr.length && isLetter(expr[i + 1]);
        if (!prevIsLetter && !nextIsLetter) {
          out.write('kE');
          continue;
        }
      }
      out.write(ch);
    }
    return out.toString();
  }

  int _findMatchingParen(String s, int openIdx) {
    int depth = 0;
    for (int i = openIdx; i < s.length; i++) {
      if (s[i] == '(') depth++;
      if (s[i] == ')') {
        depth--;
        if (depth == 0) return i;
      }
    }
    return -1;
  }

  (int, int)? _findPrecedingOperand(String s, int endIdx) {
    if (endIdx <= 0) return null;
    int i = endIdx - 1;
    if (s[i] == ')') {
      int depth = 0;
      while (i >= 0) {
        if (s[i] == ')') depth++;
        if (s[i] == '(') {
          depth--;
          if (depth == 0) break;
        }
        i--;
      }
      if (i < 0) return null;
      return (i, endIdx);
    }
    if (s[i] == 'π' || s[i] == 'e') {
      return (i, endIdx);
    }
    while (i >= 0) {
      final c = s.codeUnitAt(i);
      final isDigitOrDot = (c >= 48 && c <= 57) || s[i] == '.';
      if (!isDigitOrDot) break;
      i--;
    }
    final start = i + 1;
    if (start >= endIdx) return null;
    return (start, endIdx);
  }

  (int, int)? _findFollowingOperand(String s, int startIdx) {
    if (startIdx >= s.length) return null;
    int i = startIdx;
    if (s[i] == '(') {
      final closeIdx = _findMatchingParen(s, i);
      if (closeIdx == -1) return null;
      return (startIdx, closeIdx + 1);
    }
    if (s[i] == '-') i++;
    if (i < s.length && (s[i] == 'π' || s[i] == 'e')) {
      return (startIdx, i + 1);
    }
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      final isDigitOrDot = (c >= 48 && c <= 57) || s[i] == '.';
      if (!isDigitOrDot) break;
      i++;
    }
    if (i == startIdx || (i == startIdx + 1 && s[startIdx] == '-')) {
      return null;
    }
    return (startIdx, i);
  }
}
