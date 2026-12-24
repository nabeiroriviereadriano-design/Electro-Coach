/// Noyau de BTS Électro Coach : référentiel, contenu, moteur d'exercices,
/// couverture du programme et progression. Pur Dart, testable sans Flutter.
library;

export 'src/complex.dart';
export 'src/calculator.dart';
export 'src/coverage.dart';
export 'src/exam.dart';
export 'src/game.dart';
export 'src/expr.dart' show Expr, ExprError, parseExpr, evalExpr, normalizeUserInput, texName, texNumber, withDegrees;
export 'src/generator.dart';
export 'src/lesson.dart';
export 'src/models.dart';
export 'src/progress.dart';
export 'src/units.dart';
export 'src/update.dart';
export 'src/validator.dart';
