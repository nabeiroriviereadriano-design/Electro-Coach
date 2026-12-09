import 'dart:async';
import 'dart:math' as math;

import 'complex.dart';
import 'units.dart';

/// Erreur de lecture ou de calcul d'une expression, avec un message en français
/// montrable à l'étudiant.
class ExprError implements Exception {
  ExprError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Expression analysée une fois, évaluable autant de fois que voulu
/// (tracés de courbes, tirages d'exercices).
abstract class Expr {
  Complex eval(Map<String, Complex> env);
  Set<String> get variables;

  /// Priorité pour le parenthésage TeX : 1 addition, 2 produit, 3 opposé,
  /// 4 puissance, 5 élément simple.
  int get prec => 5;

  /// Écriture TeX. Avec [values], les variables sont remplacées par leur
  /// valeur numérique (pour un corrigé détaillé).
  String tex([Map<String, Complex>? values]);
}

/// Nombre réel en TeX, à la française (virgule, × 10^n).
String texNumber(double v, {int sig = 4}) {
  var s = formatNumber(v, sig: sig);
  s = s.replaceAllMapped(RegExp(r'10\^(−?\d+)'), (m) => '10^{${m.group(1)!.replaceAll('−', '-')}}');
  return s.replaceAll('×', '\\times').replaceAll('−', '-').replaceAll(',', '{,}').replaceAll('\u202f', '\\,').replaceAll(' ', '\\,');
}

String _texValue(Complex v) {
  if (v.isReal) return texNumber(v.re);
  final re = v.re.abs() <= 1e-12 * v.abs ? '' : texNumber(v.re);
  final im = texNumber(v.im.abs());
  if (re.isEmpty) return '${v.im < 0 ? '-' : ''}j$im';
  return '\\left($re ${v.im < 0 ? '-' : '+'} j$im\\right)';
}

const Map<String, String> _greek = {
  'alpha': '\\alpha', 'al': '\\alpha', 'beta': '\\beta', 'gamma': '\\gamma', 'delta': '\\delta', 'eta': '\\eta',
  'theta': '\\theta', 'th': '\\theta', 'lam': '\\lambda', 'lambda': '\\lambda', 'mu': '\\mu', 'rho': '\\rho',
  'sigma': '\\sigma', 'tau': '\\tau', 'phi': '\\varphi', 'ph': '\\varphi', 'omega': '\\omega', 'w': '\\omega',
  'pi': '\\pi', 'π': '\\pi', 'Phi': '\\Phi', 'Delta': '\\Delta', 'Omega': '\\Omega', 'eps': '\\varepsilon',
};

/// Nom de variable en TeX : « UR » → U_{R}, « t1 » → t_{1}, « eta » → η,
/// « dt » → Δt, « mur » → μ_{r}.
String texName(String n) {
  final g = _greek[n];
  if (g != null) return g;
  if (n.length > 1 && n.startsWith('d') && RegExp(r'^[A-Za-z]').hasMatch(n.substring(1)) && !_greek.containsKey(n)) {
    return '\\Delta ${texName(n.substring(1))}';
  }
  for (final k in ['lambda', 'omega', 'sigma', 'alpha', 'theta', 'delta', 'gamma', 'beta', 'eta', 'tau', 'phi', 'rho', 'lam', 'mu']) {
    if (n.length > k.length && n.startsWith(k)) return '${_greek[k]}_{${n.substring(k.length)}}';
  }
  if (n.length == 1) return n;
  return '${n[0]}_{${n.substring(1)}}';
}

String _par(Expr e, int min, Map<String, Complex>? v) {
  final t = e.tex(v);
  final needs = e.prec < min || (v != null && e is _Var && (v[e.name]?.re ?? 0) < 0 && min > 1) || (e is _Num && e.v.re < 0 && min > 1);
  return needs ? '\\left($t\\right)' : t;
}

class _Num extends Expr {
  _Num(this.v);
  final Complex v;
  @override
  Complex eval(Map<String, Complex> env) => v;
  @override
  Set<String> get variables => const {};
  @override
  String tex([Map<String, Complex>? values]) => _texValue(v);
}

class _Var extends Expr {
  _Var(this.name);
  final String name;
  @override
  Complex eval(Map<String, Complex> env) {
    final v = env[name];
    if (v != null) return v;
    final c = constants[name];
    if (c != null) return c;
    throw ExprError('Variable inconnue : $name');
  }

  @override
  Set<String> get variables => constants.containsKey(name) ? const {} : {name};

  @override
  String tex([Map<String, Complex>? values]) {
    if (constants.containsKey(name)) return name == 'pi' || name == 'π' ? '\\pi' : name;
    final v = values?[name];
    return v != null ? _texValue(v) : texName(name);
  }
}

class _Neg extends Expr {
  _Neg(this.a);
  final Expr a;
  @override
  Complex eval(Map<String, Complex> env) => -a.eval(env);
  @override
  Set<String> get variables => a.variables;
  @override
  int get prec => 3;
  @override
  String tex([Map<String, Complex>? values]) => '-${_par(a, 3, values)}';
}

class _Bin extends Expr {
  _Bin(this.op, this.a, this.b);
  final String op;
  final Expr a, b;
  @override
  Complex eval(Map<String, Complex> env) {
    final x = a.eval(env), y = b.eval(env);
    switch (op) {
      case '+':
        return x + y;
      case '-':
        return x - y;
      case '*':
        return x * y;
      case '/':
        return x / y;
      case '^':
        return x.pow(y);
      case '∠':
        // module ∠ argument (argument en radians, ou en degrés avec « ° »)
        return Complex.polar(x.re, y.re);
    }
    throw ExprError('Opérateur inconnu : $op');
  }

  @override
  Set<String> get variables => {...a.variables, ...b.variables};

  @override
  int get prec => switch (op) { '+' || '-' => 1, '*' || '/' => 2, '^' => 4, _ => 0 };

  @override
  String tex([Map<String, Complex>? values]) {
    switch (op) {
      case '+':
        return '${a.tex(values)} + ${_par(b, 2, values)}';
      case '-':
        return '${a.tex(values)} - ${_par(b, 2, values)}';
      case '*':
        // angle en degrés écrit avec « ° » : 30° plutôt que 30 × π/180
        if (b is _Num && ((b as _Num).v.re - math.pi / 180).abs() < 1e-15) return '${_par(a, 4, values)}^{\\circ}';
        final la = _par(a, 2, values), lb = _par(b, 3, values);
        final juxt = values == null && a is _Num && (b is _Var || b is _Call);
        return juxt ? '$la\\,$lb' : '$la \\times $lb';
      case '/':
        return '\\dfrac{${a.tex(values)}}{${b.tex(values)}}';
      case '^':
        return '${_par(a, 5, values)}^{${b.tex(values)}}';
      case '∠':
        return '${a.tex(values)} \\angle ${b.tex(values)}';
    }
    return '${a.tex(values)} $op ${b.tex(values)}';
  }
}

class _Call extends Expr {
  _Call(this.name, this.args);
  final String name;
  final List<Expr> args;
  @override
  Complex eval(Map<String, Complex> env) {
    final f = functions[name];
    if (f == null) throw ExprError('Fonction inconnue : $name');
    final v = args.map((a) => a.eval(env)).toList();
    return f(v);
  }

  @override
  Set<String> get variables => {for (final a in args) ...a.variables};

  @override
  String tex([Map<String, Complex>? values]) {
    String arg(int i) => args.length > i ? args[i].tex(values) : '';
    String p(String t) => '\\left($t\\right)';
    switch (name) {
      case 'sqrt':
      case 'racine':
      case 'rac':
        return '\\sqrt{${arg(0)}}';
      case 'abs':
      case 'mod':
        return '\\left|${arg(0)}\\right|';
      case 'exp':
        return 'e^{${arg(0)}}';
      case 'ln':
        return '\\ln${p(arg(0))}';
      case 'log':
        return '\\log${p(arg(0))}';
      case 'sin':
      case 'cos':
      case 'tan':
        return '\\$name${p(arg(0))}';
      case 'atan':
      case 'arctan':
        return '\\arctan${p(arg(0))}';
      case 'asin':
      case 'arcsin':
        return '\\arcsin${p(arg(0))}';
      case 'acos':
      case 'arccos':
        return '\\arccos${p(arg(0))}';
      case 'deg':
      case 'round':
        return arg(0);
      case 'rad':
        return '${_par(args[0], 5, values)}^{\\circ}';
      case 'arg':
        return '\\arg${p(arg(0))}';
      case 're':
        return '\\mathrm{Re}${p(arg(0))}';
      case 'im':
        return '\\mathrm{Im}${p(arg(0))}';
      case 'conj':
        return '\\overline{${arg(0)}}';
      case 'C':
        return '\\binom{${arg(0)}}{${arg(1)}}';
      case 'gt':
        return '${arg(0)} > ${arg(1)}';
      case 'lt':
        return '${arg(0)} < ${arg(1)}';
      case 'eq':
        return '${arg(0)} = ${arg(1)}';
      case 'min':
      case 'max':
        return '\\$name${p(args.map((a) => a.tex(values)).join(' ; '))}';
    }
    return '\\operatorname{$name}${p(args.map((a) => a.tex(values)).join(' ; '))}';
  }
}

/// Constantes reconnues (π, j, e, g…).
const Map<String, Complex> constants = {
  'pi': Complex(math.pi),
  'π': Complex(math.pi),
  'Pi': Complex(math.pi),
  'PI': Complex(math.pi),
  'j': Complex(0, 1),
  'i': Complex(0, 1),
  'e': Complex(math.e),
};

/// Clé de zone : quand elle vaut true, sin/cos/tan prennent des degrés et
/// asin/acos/atan rendent des degrés (mode degrés de la calculatrice).
const Symbol angleDegreesKey = #coachAngleDegrees;

bool get _deg => Zone.current[angleDegreesKey] == true;
Complex _inAngle(Complex x) => _deg ? x.scale(math.pi / 180) : x;
Complex _outAngle(double r) => Complex(_deg ? r * 180 / math.pi : r);

/// Évalue [body] en mode degrés.
T withDegrees<T>(T Function() body) => runZoned(body, zoneValues: {angleDegreesKey: true});

double _real(Complex c, String fn) {
  if (!c.isReal) throw ExprError('$fn attend un nombre réel');
  return c.re;
}

Complex _one(List<Complex> a, String fn) {
  if (a.length != 1) throw ExprError('$fn attend 1 argument');
  return a[0];
}

/// Fonctions reconnues. Les angles sont en radians (deg() et rad() convertissent).
final Map<String, Complex Function(List<Complex>)> functions = {
  'sqrt': (a) => _one(a, 'sqrt').sqrt(),
  'racine': (a) => _one(a, 'racine').sqrt(),
  'exp': (a) => _one(a, 'exp').exp(),
  'ln': (a) => _one(a, 'ln').ln(),
  'log': (a) => Complex(math.log(_real(_one(a, 'log'), 'log')) / math.ln10),
  'rac': (a) => _one(a, 'rac').sqrt(),
  'sin': (a) => _inAngle(_one(a, 'sin')).sin(),
  'cos': (a) => _inAngle(_one(a, 'cos')).cos(),
  'tan': (a) => _inAngle(_one(a, 'tan')).tan(),
  'atan': (a) => _outAngle(math.atan(_real(_one(a, 'atan'), 'atan'))),
  'arctan': (a) => _outAngle(math.atan(_real(_one(a, 'arctan'), 'arctan'))),
  'asin': (a) => _outAngle(math.asin(_real(_one(a, 'asin'), 'asin'))),
  'arcsin': (a) => _outAngle(math.asin(_real(_one(a, 'arcsin'), 'arcsin'))),
  'acos': (a) => _outAngle(math.acos(_real(_one(a, 'acos'), 'acos'))),
  'arccos': (a) => _outAngle(math.acos(_real(_one(a, 'arccos'), 'arccos'))),
  'atan2': (a) {
    if (a.length != 2) throw ExprError('atan2 attend 2 arguments');
    return Complex(math.atan2(_real(a[0], 'atan2'), _real(a[1], 'atan2')));
  },
  'abs': (a) => Complex(_one(a, 'abs').abs),
  'mod': (a) => Complex(_one(a, 'mod').abs),
  'arg': (a) => Complex(_one(a, 'arg').arg),
  're': (a) => Complex(_one(a, 're').re),
  'im': (a) => Complex(_one(a, 'im').im),
  'conj': (a) => _one(a, 'conj').conj,
  'deg': (a) => Complex(_real(_one(a, 'deg'), 'deg') * 180 / math.pi),
  'rad': (a) => Complex(_real(_one(a, 'rad'), 'rad') * math.pi / 180),
  'min': (a) => Complex(a.map((x) => _real(x, 'min')).reduce(math.min)),
  'max': (a) => Complex(a.map((x) => _real(x, 'max')).reduce(math.max)),
  'round': (a) {
    if (a.isEmpty || a.length > 2) throw ExprError('round attend 1 ou 2 arguments');
    final d = a.length == 2 ? _real(a[1], 'round').round() : 0;
    final f = math.pow(10, d);
    return Complex((_real(a[0], 'round') * f).roundToDouble() / f);
  },
  // comparaisons (1 si vrai, 0 sinon) : bonne réponse calculée d'un QCM
  'gt': (a) {
    if (a.length != 2) throw ExprError('gt attend 2 arguments');
    return Complex(_real(a[0], 'gt') > _real(a[1], 'gt') ? 1 : 0);
  },
  'lt': (a) {
    if (a.length != 2) throw ExprError('lt attend 2 arguments');
    return Complex(_real(a[0], 'lt') < _real(a[1], 'lt') ? 1 : 0);
  },
  'eq': (a) {
    if (a.length != 2) throw ExprError('eq attend 2 arguments');
    final x = _real(a[0], 'eq'), y = _real(a[1], 'eq');
    return Complex((x - y).abs() <= 1e-9 * math.max(1.0, math.max(x.abs(), y.abs())) ? 1 : 0);
  },
  // binomiale : C(n, k)
  'C': (a) {
    if (a.length != 2) throw ExprError('C attend 2 arguments');
    final n = _real(a[0], 'C').round(), k = _real(a[1], 'C').round();
    if (k < 0 || k > n) return Complex.zero;
    var r = 1.0;
    for (var i = 1; i <= k; i++) {
      r = r * (n - k + i) / i;
    }
    return Complex(r.roundToDouble());
  },
};

enum _T { num, ident, op, lpar, rpar, sep, end }

class _Tok {
  _Tok(this.t, this.s, this.pos, [this.v]);
  final _T t;
  final String s;
  final int pos;
  final Complex? v;
}

/// Analyse une expression.
///
/// [userInput] : saisie d'un étudiant. La virgule est alors le séparateur
/// décimal (« 12,5 ») et le point-virgule sépare les arguments ; sinon (contenu
/// rédigé), le point est décimal et la virgule sépare les arguments.
Expr parseExpr(String src, {bool userInput = false}) {
  if (userInput) src = normalizeUserInput(src);
  final toks = _tokenize(src, userInput);
  final p = _Parser(toks, user: userInput);
  final e = p.parseTop();
  if (p.peek.t != _T.end) throw ExprError('Symbole inattendu : « ${p.peek.s} »');
  return e;
}

const _sup = {'⁰': '0', '¹': '1', '²': '2', '³': '3', '⁴': '4', '⁵': '5', '⁶': '6', '⁷': '7', '⁸': '8', '⁹': '9', '⁻': '-', '⁺': '+'};

/// Réécrit les écritures courantes d'un étudiant en syntaxe d'expression :
/// exposants (10⁻³ → 10^(-3)), « 4,7x10^3 » ou « 4,7 X 10^3 » (× écrit avec x).
/// L'angle polaire sans unité (5∠30) est lu en degrés par l'analyseur.
String normalizeUserInput(String src) {
  var s = src.trim();
  // exposants en exposant typographique
  s = s.replaceAllMapped(RegExp('[⁰¹²³⁴⁵⁶⁷⁸⁹⁻⁺]+'), (m) => '^(${m.group(0)!.split('').map((c) => _sup[c]).join()})');
  // « x » ou « X » utilisé comme signe multiplier entre deux nombres
  s = s.replaceAllMapped(RegExp(r'(\d|\))\s*[xX]\s*(?=\d|\()'), (m) => '${m.group(1)}*');
  // « 2 pi », « 2π » ok ; « Ans » reste une variable
  return s;
}

/// Raccourci : analyse puis évalue.
Complex evalExpr(String src, [Map<String, Complex> env = const {}, bool userInput = false]) =>
    parseExpr(src, userInput: userInput).eval(env);

bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
bool _isIdStart(String c) => RegExp(r'[A-Za-z_αβγδεθλμρστφψωΩπΔ]').hasMatch(c);
bool _isId(String c) => _isIdStart(c) || _isDigit(c);

List<_Tok> _tokenize(String src, bool user) {
  final out = <_Tok>[];
  var s0 = src;
  if (user) {
    // séparateurs de milliers : « 12 345 » → 12345
    s0 = s0.replaceAllMapped(RegExp(r'(\d)[ \u202f\u00a0](?=\d{3}(?!\d))'), (m) => m.group(1)!);
  }
  s0 = s0.replaceAllMapped(RegExp('[⁰¹²³⁴⁵⁶⁷⁸⁹⁻⁺]+'), (m) => '^(${m.group(0)!.split('').map((c) => _sup[c]).join()})');
  final s = s0
      .replaceAll('−', '-')
      .replaceAll('–', '-')
      .replaceAll('×', '*')
      .replaceAll('·', '*')
      .replaceAll('÷', '/')
      .replaceAll(' ', ' ')
      .replaceAll(' ', ' ');
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c == ' ' || c == '\t' || c == '\n') {
      i++;
      continue;
    }
    final decimalSep = user ? ',' : '.';
    final altDecimal = user ? '.' : null; // un étudiant peut aussi taper un point
    if (_isDigit(c) || ((c == decimalSep || c == altDecimal) && i + 1 < s.length && _isDigit(s[i + 1]))) {
      final start = i;
      final b = StringBuffer();
      var seenDot = false;
      while (i < s.length) {
        final d = s[i];
        if (_isDigit(d)) {
          b.write(d);
          i++;
        } else if ((d == decimalSep || d == altDecimal) && !seenDot) {
          seenDot = true;
          b.write('.');
          i++;
        } else {
          break;
        }
      }
      // exposant : 1e3, 4,7E-6
      if (i < s.length && (s[i] == 'e' || s[i] == 'E')) {
        var k = i + 1;
        if (k < s.length && (s[k] == '+' || s[k] == '-')) k++;
        if (k < s.length && _isDigit(s[k])) {
          b.write('e');
          b.write(s.substring(i + 1, k));
          i = k;
          while (i < s.length && _isDigit(s[i])) {
            b.write(s[i]);
            i++;
          }
        }
      }
      final v = double.parse(b.toString());
      // nombre imaginaire collé : 4j, 4i
      if (i < s.length && (s[i] == 'j' || s[i] == 'i') && (i + 1 >= s.length || !_isId(s[i + 1]))) {
        i++;
        out.add(_Tok(_T.num, s.substring(start, i), start, Complex(0, v)));
      } else {
        out.add(_Tok(_T.num, s.substring(start, i), start, Complex(v)));
      }
      continue;
    }
    if (_isIdStart(c)) {
      final start = i;
      while (i < s.length && _isId(s[i])) {
        i++;
      }
      // « j4 », « j2,5 » : unité imaginaire suivie d'un nombre → j × nombre
      if ((c == 'j' || c == 'i') && start + 1 < s.length && (_isDigit(s[start + 1]) || ((s[start + 1] == ',' || s[start + 1] == '.') && start + 2 < s.length && _isDigit(s[start + 2])))) {
        out.add(_Tok(_T.ident, c, start));
        i = start + 1;
        continue;
      }
      out.add(_Tok(_T.ident, s.substring(start, i), start));
      continue;
    }
    if (c == '√') {
      out.add(_Tok(_T.ident, 'sqrt', i));
      i++;
      continue;
    }
    if ('+-*/^∠°'.contains(c)) {
      out.add(_Tok(_T.op, c, i));
      i++;
      continue;
    }
    if (c == '(') {
      out.add(_Tok(_T.lpar, c, i));
      i++;
      continue;
    }
    if (c == ')') {
      out.add(_Tok(_T.rpar, c, i));
      i++;
      continue;
    }
    if ((user && c == ';') || (!user && c == ',')) {
      out.add(_Tok(_T.sep, c, i));
      i++;
      continue;
    }
    throw ExprError('Caractère non reconnu : « $c »');
  }
  out.add(_Tok(_T.end, '', s.length));
  return out;
}

class _Parser {
  _Parser(this.toks, {this.user = false});
  final List<_Tok> toks;

  /// Saisie d'étudiant : angle polaire sans unité lu en degrés.
  final bool user;
  var i = 0;

  _Tok get peek => toks[i];
  _Tok next() => toks[i++];

  bool _isOp(String s) => peek.t == _T.op && peek.s == s;

  Expr parseTop() => parseAdd();

  static bool _hasDegree(Expr e) {
    if (e is _Neg) return _hasDegree(e.a);
    return e is _Bin && e.op == '*' && e.b is _Num && ((e.b as _Num).v.re - math.pi / 180).abs() < 1e-15;
  }

  /// Angle après ∠ : nombre signé, parenthèse, avec « ° » ou « rad » facultatif.
  Expr parseAngle() {
    var a = parseUnary();
    if (peek.t == _T.ident && peek.s == 'rad') {
      next();
      return a;
    }
    if (user && !_hasDegree(a) && !a.variables.any((v) => v == 'pi' || v == 'π') && !_mentionsPi(a)) {
      a = _Bin('*', a, _Num(const Complex(math.pi / 180)));
    }
    return a;
  }

  static bool _mentionsPi(Expr e) => e.tex().contains(r'\pi');

  Expr parseAdd() {
    var a = parseMul();
    while (_isOp('+') || _isOp('-')) {
      final op = next().s;
      a = _Bin(op, a, parseMul());
    }
    return a;
  }

  bool _startsPrimary() =>
      peek.t == _T.num || peek.t == _T.ident || peek.t == _T.lpar;

  Expr parseMul() {
    var a = parseUnary();
    while (true) {
      if (_isOp('*') || _isOp('/')) {
        final op = next().s;
        a = _Bin(op, a, parseUnary());
      } else if (_startsPrimary()) {
        // multiplication implicite : 2pi, 3(x+1), 2 R
        a = _Bin('*', a, parsePow());
      } else {
        return a;
      }
    }
  }

  Expr parseUnary() {
    if (_isOp('-')) {
      next();
      return _Neg(parseUnary());
    }
    if (_isOp('+')) {
      next();
      return parseUnary();
    }
    return parsePow();
  }

  Expr parsePow() {
    final base = parsePostfix();
    if (_isOp('^')) {
      next();
      return _Bin('^', base, parseUnary());
    }
    return base;
  }

  Expr parsePostfix() {
    var e = parsePrimary();
    while (_isOp('°')) {
      next();
      e = _Bin('*', e, _Num(const Complex(math.pi / 180)));
    }
    // forme polaire : module ∠ angle (le ∠ s'applique au seul terme qui précède)
    if (_isOp('∠')) {
      next();
      e = _Bin('∠', e, parseAngle());
    }
    return e;
  }

  Expr parsePrimary() {
    final t = next();
    switch (t.t) {
      case _T.num:
        return _Num(t.v!);
      case _T.ident:
        if (peek.t == _T.lpar) {
          next();
          final args = <Expr>[];
          if (peek.t != _T.rpar) {
            args.add(parseTop());
            while (peek.t == _T.sep) {
              next();
              args.add(parseTop());
            }
          }
          if (next().t != _T.rpar) throw ExprError('Parenthèse fermante manquante après ${t.s}(');
          return _Call(t.s, args);
        }
        if (t.s == 'sqrt') return _Call('sqrt', [parsePow()]);
        return _Var(t.s);
      case _T.lpar:
        final e = parseTop();
        if (next().t != _T.rpar) throw ExprError('Parenthèse fermante manquante');
        return e;
      case _T.end:
        throw ExprError('Expression incomplète');
      default:
        throw ExprError('Symbole inattendu : « ${t.s} »');
    }
  }
}
