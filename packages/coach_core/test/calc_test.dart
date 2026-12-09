import 'dart:math' as math;

import 'package:coach_core/coach_core.dart';
import 'package:test/test.dart';

import 'content_test.dart' show loadReal;

Complex user(String s) => parseExpr(s, userInput: true).eval(const {});

Question numQ(String unit, {double tol = 0.02}) => Question(id: 'q', kind: 'numeric', prompt: '', answer: '0', unit: unit, tolerance: tol);

void main() {
  group('saisie élargie', () {
    test('exposants typographiques et « x » pour multiplier', () {
      expect(user('10⁻³').re, closeTo(1e-3, 1e-15));
      expect(user('4,7x10^3').re, closeTo(4700, 1e-9));
      expect(user('4,7 X 10⁻⁶').re, closeTo(4.7e-6, 1e-18));
      expect(user('2,5×10^-2').re, closeTo(0.025, 1e-15));
      expect(user('1E-6').re, closeTo(1e-6, 1e-18));
      expect(user('π/2').re, closeTo(math.pi / 2, 1e-12));
      expect(user('√2').re, closeTo(math.sqrt2, 1e-12));
      expect(user('3/4').re, 0.75);
    });
    test('polaire : degrés par défaut, radians sur demande', () {
      final a = user('10∠30');
      expect(a.abs, closeTo(10, 1e-9));
      expect(a.arg, closeTo(math.pi / 6, 1e-9));
      expect(user('10∠-90').im, closeTo(-10, 1e-9));
      expect(user('10∠0,5236 rad').arg, closeTo(0.5236, 1e-9));
      expect(user('5e^(j30°)').arg, closeTo(math.pi / 6, 1e-9));
    });
    test('unités converties', () {
      expect(check(numQ('J'), const Complex(3.6e6), '1 kWh').correct, isTrue);
      expect(check(numQ('s'), const Complex(120), '2 min').correct, isTrue);
      expect(check(numQ('Pa'), const Complex(2e5), '2 bar').correct, isTrue);
      expect(check(numQ('°'), const Complex(30), '${math.pi / 6} rad').correct, isTrue);
      expect(check(numQ('A'), const Complex(0.15), '150 mA').correct, isTrue);
      expect(check(numQ('rad/s'), Complex(2 * math.pi * 1500 / 60), '1500 tr/min').correct, isTrue);
      final bad = check(numQ('W'), const Complex(10), '10 V');
      expect(bad.correct, isFalse);
      expect(bad.message, contains('« V »'));
    });
  });

  group('retour sur l\'erreur', () {
    String? hint(String unit, double expected, String input) => check(numQ(unit), Complex(expected), input).hint;
    test('facteurs classiques', () {
      expect(hint('A', 0.15, '150'), contains('1000'));
      expect(hint('V', 230, '325,3'), contains('√2'));
      expect(hint('rad/s', 314.16, '50'), contains('2π'));
      expect(hint('V', 400, '230,9'), contains('√3'));
      expect(hint('J', 25, '50'), contains('½'));
      expect(hint('W', 100, '-100'), contains('signe'));
      expect(hint('°', 53.13, '0,9273'), contains('radians'));
      expect(hint('Ω', 4, '0,25'), contains('inverse'));
      expect(hint('V', 100, '103'), contains('proche'));
      expect(hint('s', 7200, '2'), contains('3600'));
      expect(hint('V', 100, '137'), isNull);
    });
    test('complexes', () {
      final q = Question(id: 'q', kind: 'complex', prompt: '', answer: '0', tolerance: 0.02);
      expect(check(q, const Complex(3, 4), '3-4j').hint, contains('conjugué'));
      expect(check(q, const Complex(3, 4), '3+5j').hint, contains('partie réelle est juste'));
    });
  });

  group('corrigés détaillés', () {
    final lib = loadReal();
    test('chaque question calculée a une explication en TeX', () {
      var n = 0;
      for (final ex in lib.exercises.take(400)) {
        final inst = generate(ex, 11);
        for (final q in ex.questions) {
          final steps = explain(q, inst);
          if (q.kind == 'choice' || q.kind == 'base') {
            expect(steps, isEmpty);
            continue;
          }
          expect(steps, isNotEmpty, reason: '${ex.id}/${q.id}');
          for (final s in steps) {
            expect(s, isNot(contains('[[')), reason: '${ex.id}/${q.id}');
            expect('{'.allMatches(s).length, '}'.allMatches(s).length, reason: 'accolades équilibrées ${ex.id}/${q.id} : $s');
          }
          n++;
        }
      }
      expect(n, greaterThan(300));
    });
    test('substitution des valeurs', () {
      final e = parseExpr('0.5*C*U^2');
      expect(e.tex(), r'0{,}5\,C \times U^{2}');
      expect(e.tex({'C': const Complex(1e-3), 'U': const Complex(100)}), contains(r'100^{2}'));
      expect(parseExpr('sqrt(UR^2 + UL^2)').tex(), r'\sqrt{U_{R}^{2} + U_{L}^{2}}');
      expect(parseExpr('2*pi*f').tex(), contains(r'\pi'));
      expect(texName('eta'), r'\eta');
      expect(texName('dt'), r'\Delta t');
      expect(texName('t1'), 't_{1}');
    });
  });

  group('calculatrice', () {
    test('degrés, Ans, complexes, erreurs', () {
      final c = Calculator();
      expect(c.evaluate('sin(30)').value!.re, closeTo(0.5, 1e-12));
      expect(c.evaluate('Ans*4').value!.re, closeTo(2, 1e-12));
      expect(c.evaluate('arctan(1)').value!.re, closeTo(45, 1e-9));
      c.degrees = false;
      expect(c.evaluate('sin(pi/2)').value!.re, closeTo(1, 1e-12));
      final z = c.evaluate('(3+4j)/(1-j)');
      expect(z.display.length, 2);
      expect(z.display[1], contains('∠'));
      expect(c.evaluate('230√2').value!.re, closeTo(325.27, 0.01));
      expect(c.evaluate('2+').ok, isFalse);
      expect(c.evaluate('sin(180)').ok, isTrue);
      expect(c.history.length, 8);
    });
  });
}
