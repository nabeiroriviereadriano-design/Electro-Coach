import 'dart:math' as math;

import 'game.dart';
import 'generator.dart';
import 'models.dart';
import 'progress.dart';

/// Unité du chemin : un domaine d'une matière, dans l'ordre du programme.
class PathUnit {
  PathUnit(this.subject, this.domain, this.notions, this.index);
  final String subject;
  final String domain;
  final List<Notion> notions;
  final int index;

  String get key => '$subject / $domain';
}

/// Exercices utilisables en leçon (les problèmes longs sont réservés à l'examen blanc).
List<Exercise> lessonExercises(Library lib, String notionId) =>
    lib.exercisesFor(notionId).where((e) => !e.id.startsWith('PB-') && e.questions.isNotEmpty).toList();

/// Chemin d'apprentissage façon Duolingo : une suite de notions par matière,
/// groupées en unités, à débloquer dans l'ordre.
class LearningPath {
  LearningPath(this.subject, this.units);
  final String subject;
  final List<PathUnit> units;

  List<Notion> get notions => [for (final u in units) ...u.notions];

  static LearningPath build(Library lib, Parcours parcours, int year, String subject) {
    final ns = parcours.notionsForYear(lib, year).where((n) => n.subject == subject && lessonExercises(lib, n.id).isNotEmpty);
    final units = <PathUnit>[];
    for (final n in ns) {
      if (units.isEmpty || units.last.domain != n.domain) {
        units.add(PathUnit(subject, n.domain, [], units.length));
      }
      units.last.notions.add(n);
    }
    return LearningPath(subject, units);
  }

  PathUnit? unitOf(Notion n) {
    for (final u in units) {
      if (u.notions.any((x) => x.id == n.id)) return u;
    }
    return null;
  }

  /// Une notion est ouverte si la précédente a au moins le niveau 1, si son
  /// unité a été débloquée par un test de passage, ou si elle a déjà été commencée.
  bool isUnlocked(GameState g, Notion n) {
    final list = notions;
    final i = list.indexWhere((x) => x.id == n.id);
    if (i <= 0) return i == 0;
    if (g.levelOf(n.id) > 0) return true;
    final u = unitOf(n);
    if (u != null && g.unlockedUnits.contains(u.key)) return true;
    return g.levelOf(list[i - 1].id) > 0;
  }

  bool unitUnlocked(GameState g, PathUnit u) => u.notions.isNotEmpty && isUnlocked(g, u.notions.first);

  bool unitComplete(GameState g, PathUnit u) => u.notions.every((n) => g.levelOf(n.id) > 0);

  /// Notion à travailler maintenant : première ouverte encore au niveau 0,
  /// sinon la moins avancée.
  Notion? current(GameState g) {
    final list = notions;
    if (list.isEmpty) return null;
    for (final n in list) {
      if (g.levelOf(n.id) == 0 && isUnlocked(g, n)) return n;
    }
    final open = list.where((n) => isUnlocked(g, n)).toList()..sort((a, b) => g.levelOf(a.id).compareTo(g.levelOf(b.id)));
    final best = open.isEmpty ? list.first : open.first;
    return g.levelOf(best.id) >= GameRules.maxLevel ? null : best;
  }

  /// Avancement : notions au niveau ≥ 1.
  double progress(GameState g) => notions.isEmpty ? 0 : notions.where((n) => g.levelOf(n.id) > 0).length / notions.length;
}

enum LessonKind { lesson, practice, checkpoint }

/// Une question à poser pendant une leçon.
class LessonItem {
  LessonItem(this.inst, this.question, {this.tries = 0});
  final ExerciseInstance inst;
  final Question question;

  /// Nombre de fois où la question a déjà été posée (0 = première fois).
  final int tries;

  bool get retry => tries > 0;
  String get key => '${inst.exercise.id}/${question.id}';
}

class LessonPlan {
  LessonPlan(this.kind, this.items, {this.notionId, this.unitKey, this.targetLevel = 0, this.maxErrors});
  final LessonKind kind;
  final List<LessonItem> items;
  final String? notionId;
  final String? unitKey;

  /// Niveau visé par la leçon (1 à 5).
  final int targetLevel;

  /// Test de passage : nombre d'erreurs tolérées.
  final int? maxErrors;

  bool get isEmpty => items.isEmpty;
}

ExerciseInstance? _gen(Exercise e, int seed) {
  try {
    return generate(e, seed);
  } on Object {
    return null;
  }
}

/// Difficulté visée selon le niveau : 1-2 → faciles, 3 → jusqu'à moyen, 4-5 → tout (5 : plutôt difficile).
List<Exercise> _poolFor(List<Exercise> exs, int level) {
  final maxD = level <= 2 ? 1 : (level == 3 ? 2 : 3);
  final minD = level >= 5 ? 2 : 1;
  var pool = exs.where((e) => e.difficulty >= minD && e.difficulty <= maxD).toList();
  if (pool.length < 2) pool = exs.where((e) => e.difficulty <= maxD).toList();
  if (pool.length < 2) pool = List.of(exs);
  return pool;
}

/// Leçon d'une notion pour atteindre [targetLevel] : [size] questions tirées
/// d'exercices variés, énoncés renouvelés par la graine.
LessonPlan buildLesson(Library lib, Notion n, int targetLevel, int seed, {int size = 6}) {
  final exs = lessonExercises(lib, n.id);
  if (exs.isEmpty) return LessonPlan(LessonKind.lesson, const [], notionId: n.id, targetLevel: targetLevel);
  final rnd = math.Random(seed);
  final pool = _poolFor(exs, targetLevel)..shuffle(rnd);
  final items = <LessonItem>[];
  final used = <String>{};
  for (var i = 0; items.length < size && i < size * 4; i++) {
    final e = pool[i % pool.length];
    final round = i ~/ pool.length;
    final inst = _gen(e, seed * 13 + round * 7919 + e.id.hashCode % 1000);
    if (inst == null) continue;
    final qs = e.questions;
    final q = qs[(rnd.nextInt(qs.length) + round) % qs.length];
    if (!used.add('${e.id}/${q.id}/$round')) continue;
    items.add(LessonItem(inst, q));
  }
  return LessonPlan(LessonKind.lesson, items, notionId: n.id, targetLevel: math.min(targetLevel, GameRules.maxLevel));
}

/// Entraînement personnalisé : d'abord les questions manquées (même énoncé),
/// puis des questions des notions les plus fragiles.
LessonPlan buildPractice(Library lib, GameState g, ProgressState p, int seed, {int size = 6}) {
  final items = <LessonItem>[];
  final seen = <String>{};
  for (final m in g.mistakes) {
    if (items.length >= size) break;
    final e = lib.exercise(m.exerciseId);
    if (e == null) continue;
    final q = e.questions.where((q) => q.id == m.questionId).firstOrNull;
    if (q == null) continue;
    final inst = _gen(e, m.seed);
    if (inst == null || !seen.add(m.key)) continue;
    items.add(LessonItem(inst, q));
  }
  if (items.length < size) {
    final rnd = math.Random(seed);
    final weak = p.boxes.entries.where((e) => e.value < 3 && lessonExercises(lib, e.key).isNotEmpty).map((e) => e.key).toList()
      ..addAll(g.levels.keys.where((k) => !p.boxes.containsKey(k) && lessonExercises(lib, k).isNotEmpty))
      ..sort();
    weak.shuffle(rnd);
    for (var i = 0; items.length < size && i < weak.length * 2; i++) {
      final exs = lessonExercises(lib, weak[i % weak.length]);
      final e = exs[rnd.nextInt(exs.length)];
      final inst = _gen(e, seed + i * 101);
      if (inst == null) continue;
      final q = e.questions[rnd.nextInt(e.questions.length)];
      if (!seen.add('${e.id}/${q.id}')) continue;
      items.add(LessonItem(inst, q));
    }
  }
  return LessonPlan(LessonKind.practice, items);
}

/// Test de passage d'une unité : questions de toutes ses notions, 2 erreurs tolérées.
LessonPlan buildCheckpoint(Library lib, PathUnit u, int seed, {int size = 8}) {
  final rnd = math.Random(seed);
  final items = <LessonItem>[];
  final ns = List.of(u.notions)..shuffle(rnd);
  for (var i = 0; items.length < size && i < size * 3 && ns.isNotEmpty; i++) {
    final exs = lessonExercises(lib, ns[i % ns.length].id);
    if (exs.isEmpty) continue;
    final e = exs[rnd.nextInt(exs.length)];
    final inst = _gen(e, seed + i * 37);
    if (inst == null) continue;
    items.add(LessonItem(inst, e.questions[rnd.nextInt(e.questions.length)]));
  }
  return LessonPlan(LessonKind.checkpoint, items, unitKey: u.key, maxErrors: 2);
}

/// Déroulé d'une leçon : une question à la fois, les erreurs reviennent en fin
/// de leçon (jusqu'à 3 essais), série de bonnes réponses, XP.
class LessonSession {
  LessonSession(this.plan, {DateTime? startedAt})
      : queue = List.of(plan.items),
        total = plan.items.length,
        startedAt = startedAt ?? DateTime.now();

  final LessonPlan plan;
  final List<LessonItem> queue;
  final int total;
  final DateTime startedAt;

  int pos = 0;
  int correctFirstTry = 0;
  int correctAfterRetry = 0;
  int givenUp = 0;
  int errors = 0;
  int combo = 0;
  int bestCombo = 0;
  Verdict? last;

  /// Questions ratées au premier essai (pour la liste des erreurs).
  final List<LessonItem> missed = [];

  static const maxTries = 3;

  LessonItem get current => queue[pos];
  bool get answered => last != null;
  bool get finished => pos >= queue.length;
  int get done => correctFirstTry + correctAfterRetry + givenUp;
  double get progress => total == 0 ? 1 : done / total;
  bool get perfect => errors == 0;

  /// Test de passage échoué (trop d'erreurs).
  bool get failed => plan.maxErrors != null && errors > plan.maxErrors!;

  Verdict answer(String input) {
    final it = current;
    final v = check(it.question, it.inst.expected[it.question.id]!, input);
    if (v.invalid) return v; // saisie mal formée : on laisse corriger sans pénalité
    last = v;
    if (v.correct) {
      combo++;
      bestCombo = math.max(bestCombo, combo);
      if (it.retry) {
        correctAfterRetry++;
      } else {
        correctFirstTry++;
      }
    } else {
      errors++;
      combo = 0;
      if (!it.retry) missed.add(it);
      if (plan.kind == LessonKind.checkpoint || it.tries + 1 >= maxTries) {
        givenUp++;
      } else {
        queue.add(LessonItem(it.inst, it.question, tries: it.tries + 1));
      }
    }
    return v;
  }

  void next() {
    pos++;
    last = null;
  }

  /// XP gagnée en terminant la leçon.
  int get xp {
    if (failed) return 0;
    final base = switch (plan.kind) {
      LessonKind.lesson => GameRules.lessonXp,
      LessonKind.practice => GameRules.practiceXp,
      LessonKind.checkpoint => GameRules.checkpointXp,
    };
    return base + correctFirstTry * GameRules.perCorrectXp + (perfect ? GameRules.perfectXp : 0);
  }

  /// Part des questions réussies du premier coup.
  double get accuracy => total == 0 ? 0 : correctFirstTry / total;
}

/// Bilan d'une leçon terminée.
class LessonResult {
  LessonResult({
    required this.xp,
    required this.failed,
    this.streakExtended = false,
    this.streak = 0,
    this.goalJustReached = false,
    this.newLevel,
    this.unitCompleted = false,
    this.unitUnlocked = false,
    this.heartsGained = 0,
    this.achievements = const [],
  });
  final int xp;
  final bool failed;
  final bool streakExtended;
  final int streak;
  final bool goalJustReached;

  /// Nouveau niveau de la notion (leçon réussie).
  final int? newLevel;
  final bool unitCompleted;
  final bool unitUnlocked;
  final int heartsGained;
  final List<Achievement> achievements;
}

/// Applique une leçon terminée à l'état de jeu.
LessonResult completeLesson(GameState g, LessonSession s, DateTime now, {LearningPath? path, double? bestExam}) {
  if (s.failed) return LessonResult(xp: 0, failed: true);
  final goalBefore = g.goalReached(now);
  g.addXp(s.xp, now);
  final extended = g.markActive(now);
  g.lessonsDone++;
  if (s.perfect) g.perfectLessons++;
  g.bestCombo = math.max(g.bestCombo, s.bestCombo);
  int? level;
  var unitDone = false, unitOpened = false, hearts = 0;
  switch (s.plan.kind) {
    case LessonKind.lesson:
      final id = s.plan.notionId!;
      g.levelUp(id);
      level = g.levelOf(id);
      final n = path?.notions.where((x) => x.id == id).firstOrNull;
      final u = n == null ? null : path!.unitOf(n);
      unitDone = u != null && level == 1 && path!.unitComplete(g, u);
    case LessonKind.practice:
      final before = g.currentHearts(now);
      g.gainHeart(now);
      hearts = g.currentHearts(now) - before;
    case LessonKind.checkpoint:
      unitOpened = g.unlockedUnits.add(s.plan.unitKey!);
  }
  final got = g.checkAchievements(now, bestExam: bestExam, unitDone: unitDone, lessonJustDone: true);
  return LessonResult(
    xp: s.xp,
    failed: false,
    streakExtended: extended,
    streak: g.streak,
    goalJustReached: !goalBefore && g.goalReached(now),
    newLevel: level,
    unitCompleted: unitDone,
    unitUnlocked: unitOpened,
    heartsGained: hearts,
    achievements: got,
  );
}
