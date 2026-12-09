import 'complex.dart';
import 'expr.dart';
import 'units.dart';

/// Une ligne de l'historique de la calculatrice.
class CalcEntry {
  CalcEntry(this.input, {this.value, this.error});
  final String input;
  final Complex? value;
  final String? error;

  bool get ok => value != null;

  /// Résultat affiché : réel « 12,57 », complexe « 3 + j4 » et « 5 ∠ 53,13° ».
  List<String> get display {
    final v = value;
    if (v == null) return [error ?? 'Erreur'];
    if (v.isReal) return [formatNumber(v.re, sig: 10)];
    return [formatComplex(v, sig: 6), formatComplex(v, sig: 6, polar: true)];
  }
}

/// Calculatrice scientifique : nombres complexes (j, ∠), virgule décimale,
/// exposants (10⁻³, 4,7x10^3, 1E-6), fonctions usuelles, mode degrés ou
/// radians, « Ans » pour le dernier résultat.
class Calculator {
  bool degrees = true;
  Complex ans = Complex.zero;
  final List<CalcEntry> history = [];

  /// Évalue [input] et l'ajoute à l'historique (sauf saisie vide).
  CalcEntry evaluate(String input) {
    final src = input.trim();
    if (src.isEmpty) return CalcEntry('', error: 'Saisie vide');
    CalcEntry e;
    try {
      final expr = parseExpr(src, userInput: true);
      final env = {'Ans': ans, 'ans': ans};
      final v = degrees ? withDegrees(() => expr.eval(env)) : expr.eval(env);
      if (!v.isFinite) throw ExprError('Résultat non défini (division par zéro ?)');
      final clean = Complex(_snap(v.re), _snap(v.im));
      ans = clean;
      e = CalcEntry(src, value: clean);
    } on ExprError catch (err) {
      e = CalcEntry(src, error: err.message);
    } on Object {
      e = CalcEntry(src, error: 'Calcul impossible');
    }
    history.insert(0, e);
    if (history.length > 50) history.removeLast();
    return e;
  }

  void clear() {
    history.clear();
    ans = Complex.zero;
  }

  // supprime le bruit numérique (sin(180°) = 1,2e-16 → 0)
  static double _snap(double x) => x.abs() < 1e-13 ? 0 : x;
}
