import 'dart:math' as math;

import 'complex.dart';
import 'expr.dart';
import 'models.dart';
import 'units.dart';

/// Un exercice tiré au sort : valeurs des paramètres et réponses attendues.
class ExerciseInstance {
  ExerciseInstance(this.exercise, this.seed, this.env, this.expected);
  final Exercise exercise;
  final int seed;

  /// Paramètres et grandeurs calculées.
  final Map<String, Complex> env;

  /// Réponse attendue par question (id → valeur ; pour un QCM, l'indice).
  final Map<String, Complex> expected;

  /// Remplace les modèles [[…]] d'un texte par leurs valeurs.
  String render(String text) => renderTemplate(text, env, units: _units);

  Map<String, String> get _units => {for (final e in exercise.params.entries) e.key: e.value.unit};
}

class GenerationError implements Exception {
  GenerationError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Tire les paramètres d'un exercice. Le même [seed] donne toujours le même
/// énoncé (reprise d'un exercice, vérification automatique des corrigés).
ExerciseInstance generate(Exercise ex, int seed, {int maxTries = 200}) {
  final rnd = math.Random(seed);
  final parsedVars = [for (final v in ex.vars) MapEntry(v.key, parseExpr(v.value))];
  final parsedConstraints = [for (final c in ex.constraints) _parseConstraint(c)];
  String? lastError;
  for (var attempt = 0; attempt < maxTries; attempt++) {
    final env = <String, Complex>{};
    ex.params.forEach((name, spec) => env[name] = Complex(_draw(spec, rnd, name)));
    try {
      for (final v in parsedVars) {
        env[v.key] = v.value.eval(env);
      }
      if (!parsedConstraints.every((c) => c(env))) {
        lastError = 'contraintes non respectées';
        continue;
      }
      final expected = <String, Complex>{};
      for (final q in ex.questions) {
        if (q.kind == 'choice') {
          final idx = q.correctExpr != null ? parseExpr(q.correctExpr!).eval(env).re.round() : (q.correct ?? -1);
          if (idx < 0 || idx >= q.choices.length) throw ExprError('bonne proposition hors liste pour ${q.id}');
          expected[q.id] = Complex(idx.toDouble());
        } else {
          final v = parseExpr(q.answer ?? '').eval(env);
          if (!v.isFinite) throw ExprError('réponse non finie pour ${q.id}');
          expected[q.id] = v;
        }
      }
      return ExerciseInstance(ex, seed, env, expected);
    } on ExprError catch (e) {
      lastError = e.message;
    }
  }
  throw GenerationError('${ex.id} : tirage impossible ($lastError)');
}

double _draw(ParamSpec s, math.Random rnd, String name) {
  if (s.values != null && s.values!.isNotEmpty) return s.values![rnd.nextInt(s.values!.length)];
  final lo = s.min, hi = s.max;
  if (lo == null || hi == null) throw GenerationError('paramètre $name sans valeurs');
  final step = s.step;
  if (step != null && step > 0) {
    final n = ((hi - lo) / step).floor();
    final v = lo + step * rnd.nextInt(n + 1);
    // supprime les erreurs d'arrondi binaires (0.1 + 0.2…)
    return double.parse(v.toStringAsPrecision(12));
  }
  return lo + (hi - lo) * rnd.nextDouble();
}

bool Function(Map<String, Complex>) _parseConstraint(String c) {
  for (final op in const ['>=', '<=', '!=', '>', '<', '==']) {
    final i = c.indexOf(op);
    if (i > 0) {
      final a = parseExpr(c.substring(0, i)), b = parseExpr(c.substring(i + op.length));
      return (env) {
        final x = a.eval(env).re, y = b.eval(env).re;
        switch (op) {
          case '>=':
            return x >= y;
          case '<=':
            return x <= y;
          case '!=':
            return (x - y).abs() > 1e-12 * math.max(1, x.abs());
          case '>':
            return x > y;
          case '<':
            return x < y;
          default:
            return (x - y).abs() <= 1e-12 * math.max(1, x.abs());
        }
      };
    }
  }
  throw ExprError('Contrainte illisible : $c');
}

final _tpl = RegExp(r'\[\[(=?)([^\[\]|]+?)(?::(\d+))?(?:\|([^\[\]]*))?\]\]');

/// Modèles reconnus dans les textes :
/// - `[[R]]` : valeur d'un paramètre (avec son unité si elle est déclarée) ;
/// - `[[=expr]]`, `[[=expr:3]]` : valeur calculée, 3 chiffres significatifs ;
/// - `[[=expr:3|Ω]]` : avec unité et préfixe SI ; `[[=expr|polar]]` : complexe en polaire ;
/// - `[[=expr|nu]]` : sans unité.
String renderTemplate(String text, Map<String, Complex> env, {Map<String, String> units = const {}}) {
  return text.replaceAllMapped(_tpl, (m) {
    final out = _renderOne(m, env, units);
    return _insideTex(text, m.start) ? texSafe(out) : out;
  });
}

/// Vrai si la position est entre deux \$ (formule en ligne).
bool _insideTex(String text, int pos) {
  var n = 0;
  for (var k = 0; k < pos; k++) {
    if (text[k] == r'$' && (k == 0 || text[k - 1] != '\\')) n++;
  }
  return n.isOdd;
}

/// Adapte une valeur mise en forme pour l'insérer dans du LaTeX.
String texSafe(String s) => s
    .replaceAll('−', '-')
    .replaceAll(',', '{,}')
    .replaceAll('\u202f', '\\,')
    .replaceAll('Ω', '\\Omega')
    .replaceAll('µ', '\\mu ')
    .replaceAll('°', '^{\\circ}')
    .replaceAll('∠', '\\angle ')
    .replaceAll('×', '\\times ')
    .replaceAll(' ', '\\ ');

String _renderOne(Match m, Map<String, Complex> env, Map<String, String> units) {
  {
    final computed = m.group(1) == '=';
    final src = m.group(2)!.trim();
    final sig = int.tryParse(m.group(3) ?? '') ?? 3;
    final opts = (m.group(4) ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final polar = opts.remove('polar');
    final noUnit = opts.remove('nu');
    final value = parseExpr(src).eval(env);
    if (opts.remove('bin')) return value.re.round().toRadixString(2);
    if (opts.remove('hex')) return value.re.round().toRadixString(16).toUpperCase();
    var unit = opts.isNotEmpty ? opts.first : '';
    if (!computed && unit.isEmpty && !noUnit) unit = units[src] ?? '';
    if (noUnit) unit = '';
    if (!value.isReal || polar) return formatComplex(value, sig: sig, polar: polar, unit: unit);
    return unit.isEmpty ? formatNumber(value.re, sig: sig) : formatEng(value.re, unit, sig: sig);
  }
}

/// Vrai si un texte contient encore un modèle non remplacé.
bool hasTemplate(String text) => _tpl.hasMatch(text) || text.contains('[[') || text.contains(']]');

/// Résultat de la correction d'une réponse.
class Verdict {
  Verdict(this.correct, this.message, {this.value, this.hint, this.invalid = false});
  final bool correct;
  final String message;
  final Complex? value;

  /// Saisie impossible à lire (vide, mal formée) : ce n'est pas une erreur de fond.
  final bool invalid;

  /// Piste sur l'origine probable de l'erreur (facteur 1000, √2, signe…).
  final String? hint;
}

/// Cherche l'erreur classique qui explique une réponse fausse.
String? diagnose(Question q, Complex expected, Complex given) {
  if (q.kind == 'complex' || !expected.isReal || !given.isReal) {
    final e = expected, g = given;
    if (e.abs == 0) return null;
    final modOk = (g.abs - e.abs).abs() <= q.tolerance * e.abs;
    final argOk = ((g.arg - e.arg + 3 * math.pi) % (2 * math.pi) - math.pi).abs() <= 0.02;
    if (modOk && !argOk) {
      if ((g - e.conj).abs <= q.tolerance * e.abs) return 'Le module est juste mais tu as donné le conjugué : vérifie le signe de la partie imaginaire.';
      if ((g + e).abs <= q.tolerance * e.abs) return 'Le module est juste mais l\'argument est décalé de 180° (signe opposé).';
      return 'Le module est juste, l\'argument ne l\'est pas : reprends le calcul de l\'angle (arctan, quadrant, degrés).';
    }
    if (!modOk && argOk) return 'L\'argument est juste, le module ne l\'est pas.';
    if (!modOk && (g.re - e.re).abs() <= q.tolerance * e.abs) return 'La partie réelle est juste, la partie imaginaire ne l\'est pas.';
    if (!modOk && (g.im - e.im).abs() <= q.tolerance * e.abs) return 'La partie imaginaire est juste, la partie réelle ne l\'est pas.';
    return null;
  }
  final e = expected.re, x = given.re;
  if (e == 0 || x == 0) return null;
  final tol = math.max(q.tolerance, 0.005);
  bool near(double r, double target) => (r / target - 1).abs() <= tol * 1.5;
  final r = x / e;
  if (q.unit == '°' || q.unit == 'rad') {
    if (near(r, math.pi / 180)) return 'Tu as donné la valeur en radians : convertis en degrés (× 180/π), ou passe la calculatrice en mode degrés.';
    if (near(r, 180 / math.pi)) return 'Ta valeur semble en degrés alors qu\'on attend des radians (ou ta calculatrice est en mode radians).';
    if (near(r, -1)) return 'Le signe est faux : avance ou retard ? Vérifie quelle grandeur est la référence.';
    if (near(x - e, 180) || near(e - x, 180) || (x - e).abs() > 179 && ((x - e).abs() - 180).abs() <= 1) return 'Écart de 180° : vérifie le quadrant (arctan ne donne qu\'un angle entre −90° et 90°).';
  }
  if (near(r, -1)) return 'Le signe est faux : vérifie le sens choisi (convention, flèche, gain ou perte).';
  for (final k in [3, 6, 9, -3, -6, -9]) {
    if (near(r, math.pow(10, k).toDouble())) {
      return 'Ton résultat est ${k > 0 ? 'trop grand' : 'trop petit'} d\'un facteur ${k.abs() == 3 ? '1000' : k.abs() == 6 ? '1 000 000' : '10⁹'} : erreur de préfixe ou de conversion (m, k, µ, M ; mA/A, kW/W, mm²/m², ms/s).';
    }
  }
  for (final k in [1, 2, -1, -2]) {
    if (near(r, math.pow(10, k).toDouble())) return 'Il y a une erreur de puissance de 10 (virgule décalée de ${k.abs()} rang${k.abs() > 1 ? 's' : ''}) : vérifie tes conversions.';
  }
  if (near(r, 3600) || near(r, 1 / 3600)) return 'Facteur 3600 : confusion entre heures et secondes (ou entre Wh et J).';
  if (near(r, 60) || near(r, 1 / 60)) return 'Facteur 60 : confusion entre minutes et secondes (ou tr/min et tr/s).';
  if (near(r, 30 / math.pi) || near(r, math.pi / 30)) return 'Facteur 2π/60 : confusion entre tr/min et rad/s (Ω = 2πn/60).';
  if (near(r, 2 * math.pi) || near(r, 1 / (2 * math.pi))) return 'Facteur 2π : confusion entre fréquence f et pulsation ω (ω = 2πf).';
  if (near(r, math.sqrt2) || near(r, 1 / math.sqrt2)) return 'Facteur √2 : confusion entre valeur maximale et valeur efficace (Umax = U√2).';
  if (near(r, math.sqrt(3)) || near(r, 1 / math.sqrt(3))) return 'Facteur √3 : confusion entre tension simple et composée, ou entre courant de ligne et courant dans un enroulement.';
  if (near(r, 3) || near(r, 1 / 3)) return 'Facteur 3 : as-tu compté une seule phase au lieu des trois (ou l\'inverse) ?';
  if (near(r, 2) || near(r, 0.5)) return 'Facteur 2 : as-tu oublié un ½ (½CU², ½LI², ½mv²) ou un 2 (2π, double alternance) ?';
  if (near(r * e * e, 1) || near(x * e, 1)) return 'Tu as calculé l\'inverse de la grandeur demandée.';
  if (near(r, e) || near(x, e * e)) return 'Tu as élevé au carré une grandeur qui ne devait pas l\'être (ou l\'inverse).';
  if (near(x * x, e)) return 'Il manque une racine carrée dans ton calcul.';
  final rel = (r - 1).abs();
  if (rel <= 10 * q.tolerance || rel <= 0.08) {
    return 'Tu es proche (écart de ${formatNumber(rel * 100, sig: 2)} %) : garde plus de chiffres pendant le calcul et n\'arrondis qu\'à la fin.';
  }
  return null;
}

/// Corrigé détaillé d'une question calculée : formules puis valeurs du tirage,
/// en TeX (une ligne par étape). Vide pour un QCM.
List<String> explain(Question q, ExerciseInstance inst) {
  if (q.answer == null || q.kind == 'choice' || q.kind == 'base') return const [];
  final Expr ans;
  try {
    ans = parseExpr(q.answer!);
  } on ExprError {
    return const [];
  }
  final defs = {for (final e in inst.exercise.vars) e.key: e.value};
  final used = <String>{};
  void visit(Expr e) {
    for (final v in e.variables) {
      if (defs.containsKey(v) && used.add(v)) {
        try {
          visit(parseExpr(defs[v]!));
        } on ExprError {
          // ignore
        }
      }
    }
  }

  visit(ans);
  final out = <String>[];
  String line(Expr e, String lhs, Complex value, {String? valueTex}) {
    final f = e.tex();
    final sub = e.tex(inst.env);
    final vt = valueTex ?? _texOf(value);
    final b = StringBuffer();
    if (lhs.isNotEmpty) b.write('$lhs = ');
    b.write(f);
    if (e.variables.isNotEmpty && sub != f) b.write(' = $sub');
    if (vt != f && vt != sub) b.write(' \\approx $vt');
    return b.toString();
  }

  for (final e in inst.exercise.vars) {
    if (!used.contains(e.key)) continue;
    final v = inst.env[e.key];
    if (v == null) continue;
    try {
      out.add(line(parseExpr(e.value), texName(e.key), v));
    } on ExprError {
      continue;
    }
  }
  final v = inst.expected[q.id];
  if (v != null) out.add(line(ans, '', v, valueTex: _texShown(formatExpected(q, v), q.unit)));
  return out;
}

/// Réponse mise en forme (« 4,7 kΩ », « 5 ∠ 53,1° ») convertie en TeX.
String _texShown(String shown, String unit) {
  var num = shown, u = '';
  final k = shown.lastIndexOf(' ');
  if (unit.isNotEmpty && k > 0 && !RegExp(r'\d').hasMatch(shown.substring(k + 1))) {
    num = shown.substring(0, k);
    u = shown.substring(k + 1);
  }
  num = num
      .replaceAllMapped(RegExp(r'10\^(−?\d+)'), (m) => '10^{${m.group(1)!.replaceAll('−', '-')}}')
      .replaceAll('−', '-')
      .replaceAll(',', '{,}')
      .replaceAll('×', '\\times')
      .replaceAll('∠', '\\angle')
      .replaceAll('\u202f', '\\,')
      .replaceAll('(', '\\left(')
      .replaceAll(')', '\\right)');
  num = num.replaceAllMapped(RegExp(r'(\d)°'), (m) => '${m.group(1)}^{\\circ}');
  return u.isEmpty ? num : '$num\\;\\text{$u}';
}

String _texOf(Complex v) {
  if (v.isReal) return texNumber(v.re);
  final re = v.re.abs() <= 1e-12 * v.abs ? '' : texNumber(v.re);
  final im = texNumber(v.im.abs());
  if (re.isEmpty) return '${v.im < 0 ? '-' : ''}j$im';
  return '$re ${v.im < 0 ? '-' : '+'} j$im';
}

/// Corrige la saisie d'un étudiant pour une question.
Verdict check(Question q, Complex expected, String input) {
  final raw = input.trim();
  if (raw.isEmpty) return Verdict(false, 'Réponse vide.', invalid: true);
  if (q.kind == 'choice') {
    final i = int.tryParse(raw);
    final ok = i != null && i == expected.re.round();
    return Verdict(ok, ok ? 'Bonne réponse.' : 'Ce n\'est pas la bonne proposition.');
  }
  if (q.kind == 'base') {
    final digits = raw.replaceAll(RegExp(r'[\s\u202f\u00a0]'), '').replaceFirst(RegExp(r'^0[xXbB]'), '').replaceFirst(RegExp(r'[hH₂]$'), '');
    final v = int.tryParse(digits, radix: q.base);
    if (v == null) {
      return Verdict(false, q.base == 2 ? 'Écris uniquement des 0 et des 1.' : 'Écris un nombre hexadécimal (chiffres 0–9 et lettres A–F).', invalid: true);
    }
    final ok = v == expected.re.round();
    return Verdict(ok, ok ? 'Bonne réponse.' : 'Ce n\'est pas la valeur attendue.', value: Complex(v.toDouble()));
  }
  final split = splitUnit(raw, q.unit.isEmpty ? null : q.unit);
  if (split == null) {
    final t = trailingUnit(raw);
    return Verdict(false, t == null ? 'Unité incorrecte : l\'unité attendue est « ${q.unit} ».' : 'Unité incorrecte : tu as écrit « $t », l\'unité attendue est « ${q.unit} ».',
        hint: 'Vérifie la grandeur demandée : « ${q.unit} » ne se convertit pas en « ${t ?? '?'} ».');
  }
  Complex v;
  try {
    v = parseExpr(split.numberPart, userInput: true).eval(const {});
  } on ExprError catch (e) {
    // sans unité demandée, on tolère une unité écrite à la fin (« 1500 kWh », « 12 € »)
    final stripped = q.unit.isEmpty ? split.numberPart.replaceFirst(RegExp(r'\s*[A-Za-zΩµ°€%/²³]+\s*$'), '') : '';
    Complex? retry;
    if (stripped.isNotEmpty && stripped != split.numberPart && !RegExp(r'[ji]\s*$').hasMatch(split.numberPart)) {
      try {
        retry = parseExpr(stripped, userInput: true).eval(const {});
      } on ExprError {
        retry = null;
      }
    }
    if (retry == null) return Verdict(false, 'Saisie illisible : ${e.message}.', invalid: true);
    v = retry;
  }
  if (!v.isFinite) return Verdict(false, 'Saisie illisible.', invalid: true);
  v = v.scale(split.factor);
  final tol = q.tolerance;
  bool close(Complex a, Complex b) {
    final scale = math.max(b.abs, 1e-300);
    return (a - b).abs <= tol * scale + 1e-15;
  }

  bool ok;
  if (q.kind == 'numeric') {
    if (!v.isReal) return Verdict(false, 'Une valeur réelle est attendue.', value: v);
    ok = close(v, Complex(expected.re));
    if (!ok && q.unit == '°') {
      // angles égaux à 360° près
      final d = ((v.re - expected.re) % 360 + 360) % 360;
      ok = d <= tol * math.max(expected.re.abs(), 1) || 360 - d <= tol * math.max(expected.re.abs(), 1);
    }
  } else {
    ok = close(v, expected);
  }
  final unitNote = (split.unitGiven == null && q.unit.isNotEmpty) ? ' Pense à écrire l\'unité (${q.unit}).' : '';
  if (ok) return Verdict(true, 'Bonne réponse.$unitNote', value: v);
  return Verdict(false, 'Ce n\'est pas la valeur attendue.$unitNote', value: v, hint: diagnose(q, expected, v));
}

/// Réponse attendue mise en forme, pour l'affichage du corrigé.
String formatExpected(Question q, Complex v) {
  if (q.kind == 'choice') {
    final i = v.re.round();
    return i >= 0 && i < q.choices.length ? q.choices[i] : '?';
  }
  if (q.kind == 'base') return v.re.round().toRadixString(q.base).toUpperCase();
  if (q.kind == 'complex') return formatComplex(v, sig: q.sig, polar: q.polar, unit: q.unit);
  return q.unit.isEmpty ? formatNumber(v.re, sig: q.sig) : formatEng(v.re, q.unit, sig: q.sig);
}

/// Ordre d'affichage des propositions d'un QCM, mélangé de façon reproductible
/// pour un tirage donné (la bonne réponse n'est pas toujours la première).
List<int> choiceOrder(ExerciseInstance inst, Question q) {
  final order = List<int>.generate(q.choices.length, (i) => i);
  order.shuffle(math.Random(inst.seed * 31 + q.id.hashCode));
  return order;
}
