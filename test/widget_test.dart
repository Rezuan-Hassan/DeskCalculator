import 'dart:math' as math;
import 'package:core_calculator/logic/calculator_engine.dart';
import 'package:core_calculator/models/semester_model.dart';
import 'package:core_calculator/screens/home_shell.dart';
import 'package:core_calculator/screens/settings_screen.dart';
import 'package:core_calculator/services/ai_math_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalculatorEngine', () {
    test('evaluates PEMDAS, parentheses, and implicit multiplication', () {
      final engine = CalculatorEngine();
      expect(engine.evaluate('12 × (45 + 32)'), 924);
      expect(engine.evaluate('2 + 3 × 4'), 14);
      expect(engine.evaluate('2(3 + 4)'), 14);
      expect(engine.evaluate('(2 + 1)(4 - 1)'), 9);
      expect(engine.evaluate('2π'), closeTo(2 * math.pi, 1e-10));
      expect(engine.formatNumber(engine.evaluate('0.1 + 0.2')), '0.3');
    });

    test('auto-closes parentheses for live preview', () {
      final engine = CalculatorEngine();
      expect(engine.evaluatePreview('12 × (45 + 32'), '924');
      expect(engine.evaluatePreview('42'), isNull);
    });

    test('evaluates trig in Deg and Rad modes accurately', () {
      final degEngine = CalculatorEngine(useRadians: false);
      expect(degEngine.evaluate('sin(30)'), closeTo(0.5, 1e-10));
      expect(degEngine.evaluate('cos(60)'), closeTo(0.5, 1e-10));
      expect(degEngine.evaluate('tan(45)'), closeTo(1.0, 1e-10));
      expect(degEngine.evaluate('sin⁻¹(0.5)'), closeTo(30.0, 1e-8));
      expect(degEngine.evaluate('cos⁻¹(0.5)'), closeTo(60.0, 1e-8));
      expect(degEngine.evaluate('tan⁻¹(1)'), closeTo(45.0, 1e-8));
      expect(degEngine.evaluate('sin(45) × √256'), closeTo(11.313708499, 1e-6));

      final radEngine = CalculatorEngine(useRadians: true);
      expect(radEngine.evaluate('sin(π÷2)'), closeTo(1.0, 1e-10));
      expect(radEngine.evaluate('cos(π)'), closeTo(-1.0, 1e-10));
    });

    test('evaluates hyperbolic, inverse hyperbolic, log, factorial, and roots', () {
      final engine = CalculatorEngine();
      expect(engine.evaluate('sinh(0)'), closeTo(0.0, 1e-10));
      expect(engine.evaluate('cosh(0)'), closeTo(1.0, 1e-10));
      expect(engine.evaluate('tanh(0)'), closeTo(0.0, 1e-10));
      expect(engine.evaluate('sinh⁻¹(sinh(1.2))'), closeTo(1.2, 1e-8));
      expect(engine.evaluate('cosh⁻¹(cosh(1.5))'), closeTo(1.5, 1e-8));
      expect(engine.evaluate('tanh⁻¹(tanh(0.4))'), closeTo(0.4, 1e-8));
      expect(engine.evaluate('lg(1000)'), closeTo(3.0, 1e-10));
      expect(engine.evaluate('log₂(16)'), closeTo(4.0, 1e-10));
      expect(engine.evaluate('ln(e)'), closeTo(1.0, 1e-10));
      expect(engine.evaluate('5!'), 120);
      expect(engine.evaluate('8ʸ√3'), closeTo(2.0, 1e-10));
      expect(engine.evaluate('∛(27)'), closeTo(3.0, 1e-10));
      expect(engine.evaluate('2EE3'), 2000);
      expect(engine.evaluate('50%'), 0.5);
    });

    test('memory operations work cleanly', () {
      final engine = CalculatorEngine();
      expect(engine.hasMemory, isFalse);
      engine.memoryAdd(25);
      engine.memoryAdd(15);
      engine.memorySubtract(10);
      expect(engine.hasMemory, isTrue);
      expect(engine.memoryRecall(), 30);
      engine.memoryClear();
      expect(engine.hasMemory, isFalse);
      expect(engine.memoryRecall(), isNull);
    });
  });

  group('CGPA models', () {
    test('computes SGPA, cumulative CGPA, and target required SGPA', () {
      final sem1 = SemesterRecord(
        id: '1',
        name: 'Semester 1',
        createdAt: DateTime(2026, 1, 1),
        courses: const [
          CourseItem(id: 'a', code: 'CSE 101', credits: 3, gradePoint: 4.0),
          CourseItem(id: 'b', code: 'MAT 101', credits: 3, gradePoint: 3.5),
          CourseItem(id: 'c', code: 'LAB 101', credits: 1.5, gradePoint: 4.0),
        ],
      );

      expect(sem1.totalCredits, 7.5);
      expect(sem1.sgpa, closeTo((12 + 10.5 + 6) / 7.5, 1e-10));

      final summary = CgpaSummary.compute(
        savedSemesters: [sem1],
        baseline: const AcademicBaseline(
          previousCgpa: 3.6,
          previousCredits: 7.5,
          targetCgpa: 3.8,
          upcomingCredits: 15,
        ),
      );

      expect(summary.totalCredits, 15.0);
      expect(summary.totalSemesters, 1);
      final currentPoints = 7.5 * 3.6 + 28.5;
      expect(summary.cumulativeCgpa, closeTo(currentPoints / 15.0, 1e-10));
      expect(
        summary.requiredSgpa,
        closeTo((3.8 * 30.0 - currentPoints) / 15.0, 1e-10),
      );
    });
  });

  group('UI minimalism & security', () {
    testWidgets('SettingsScreen masks input with custom controller and no reveal icon', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: SettingsScreen()),
      );

      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.obscureText, isFalse);
      expect(textField.autocorrect, isFalse);
      expect(textField.enableSuggestions, isFalse);
      expect(find.byIcon(Icons.visibility), findsNothing);
      expect(find.byIcon(Icons.visibility_off), findsNothing);
      expect(find.byIcon(Icons.visibility_outlined), findsNothing);
      expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
      expect(find.text('Enter your Gemini API key here'), findsOneWidget);
      expect(find.text('Core Calculator'), findsNothing);
      expect(find.text('Desk Calculator'), findsNothing);

      // Verify custom controller renders dots for entered text
      textField.controller!.text = 'AIzaTest123';
      await tester.pump();
      final span = textField.controller!.buildTextSpan(
        context: tester.element(find.byType(TextField)),
        withComposing: false,
      );
      expect(span.toPlainText(), '•••••••••••');
    });

    test('sanitizeMathText strips LaTeX delimiters and Markdown cleanly', () {
      expect(
        sanitizeMathText(r'$$x = \frac{a + b}{2} \times \sqrt{x^2 + 1}$$'),
        'x = (a + b)/(2) × √(x² + 1)',
      );
      expect(
        sanitizeMathText(r'**Step 1:** `\int (2x + 5) dx = x^{2} + 5x + C`'),
        'Step 1: ∫ (2x + 5) dx = x² + 5x + C',
      );
      expect(
        sanitizeMathText(r'\(3 \cdot 4 \div 2 \pm \pi \le 10 \ge 1 \neq 0 \approx 6 \to \infty \theta\)'),
        '3 · 4 ÷ 2 ± π ≤ 10 ≥ 1 ≠ 0 ≈ 6 → ∞ θ',
      );
      expect(
        sanitizeMathText(r'$$\frac{\sqrt{x^{3}}}{2}$$'),
        '(√(x³))/(2)',
      );
    });

    testWidgets('HomeShell renders portrait top bar without app name', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: HomeShell()),
      );
      await tester.pump();
      expect(find.text('Core Calculator'), findsNothing);
      expect(find.text('Calculate'), findsOneWidget);
      expect(find.text('CGPA'), findsOneWidget);
    });

    testWidgets('HomeShell switches to scientific layout in landscape', (tester) async {
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: HomeShell()),
      );
      await tester.pump();
      expect(find.text('Core Calculator'), findsNothing);
      expect(find.text('sin'), findsOneWidget);
      expect(find.text('2nd'), findsOneWidget);
      expect(find.text('Calculate'), findsNothing);
    });
  });
}
