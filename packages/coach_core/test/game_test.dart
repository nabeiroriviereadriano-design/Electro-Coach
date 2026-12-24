import 'package:coach_core/coach_core.dart';
import 'package:test/test.dart';

import 'content_test.dart' show loadReal;

DateTime d(int day, [int h = 12]) => DateTime(2026, 12, day, h);

String _answer(LessonItem it) {
  final v = it.inst.expected[it.question.id]!;
  return it.question.kind == 'choice' ? '${v.re.round()}' : formatExpected(it.question, v);
}

String _wrong(LessonItem it) => it.question.kind == 'choice' ? '${(it.inst.expected[it.question.id]!.re.round() + 1) % it.question.choices.length}' : '123456789';

void main() {
  group('série', () {
    test('jours consécutifs, puis rupture', () {
      final g = GameState();
      expect(g.markActive(d(1)), isTrue);
      expect(g.markActive(d(1, 20)), isFalse, reason: 'une seule progression par jour');
      g.markActive(d(2));
      g.markActive(d(3));
      expect(g.streak, 3);
      expect(g.currentStreak(d(4)), 3, reason: 'pas encore perdue le lendemain');
      expect(g.currentStreak(d(5)), 0, reason: 'un jour manqué sans gel');
      g.markActive(d(5));
      expect(g.streak, 1);
      expect(g.bestStreak, 3);
    });
    test('gel gagné à 7 jours et utilisé pour un jour manqué', () {
      final g = GameState();
      for (var i = 1; i <= 7; i++) {
        g.markActive(d(i));
      }
      expect(g.freezes, 1);
      expect(g.currentStreak(d(9)), 7, reason: 'le gel couvre le 8');
      g.markActive(d(9));
      expect(g.streak, 8);
      expect(g.freezes, 0);
      expect(g.freezesUsed, 1);
    });
    test('passage à l\'heure d\'hiver sans faux jour manqué', () {
      final g = GameState();
      g.markActive(DateTime(2026, 10, 24, 23));
      g.markActive(DateTime(2026, 10, 25, 23));
      g.markActive(DateTime(2026, 10, 26, 8));
      expect(g.streak, 3);
    });
  });

  group('vies et XP', () {
    test('perte puis régénération toutes les 30 min', () {
      final g = GameState();
      final t = d(1, 10);
      g.loseHeart(t);
      g.loseHeart(t);
      expect(g.currentHearts(t), 3);
      expect(g.currentHearts(t.add(const Duration(minutes: 31))), 4);
      expect(g.currentHearts(t.add(const Duration(hours: 2))), 5);
      expect(g.nextHeartIn(t.add(const Duration(minutes: 10))), const Duration(minutes: 20));
      g.heartsEnabled = false;
      expect(g.currentHearts(t), GameRules.maxHearts);
    });
    test('XP du jour, de la semaine et objectif', () {
      final g = GameState()..dailyGoalXp = 20;
      g.addXp(15, d(10));
      expect(g.goalReached(d(10)), isFalse);
      g.addXp(10, d(10));
      expect(g.goalReached(d(10)), isTrue);
      g.addXp(30, d(4));
      expect(g.week(d(10)), [30, 0, 0, 0, 0, 0, 25]);
      expect(g.totalXp, 55);
      expect(g.previousWeekTotal(d(17)), 55);
    });
    test('erreurs à retravailler et succès', () {
      final g = GameState();
      g.addMistake('X-A', 'q1', 3, d(1));
      g.addMistake('X-A', 'q1', 4, d(2));
      expect(g.mistakes.length, 1);
      expect(g.fixMistake('X-A', 'q1'), isTrue);
      expect(g.mistakesFixed, 1);
      g.lessonsDone = 1;
      g.totalXp = 120;
      final got = g.checkAchievements(d(1, 7), lessonJustDone: true).map((a) => a.id);
      expect(got, containsAll(['premiere_lecon', 'xp_100', 'leve_tot']));
      expect(g.checkAchievements(d(1, 7)), isEmpty, reason: 'pas deux fois');
    });
    test('sauvegarde et relecture', () {
      final p = ProgressState();
      p.game
        ..addXp(42, d(3))
        ..markActive(d(3))
        ..levelUp('M-CN-01')
        ..addMistake('X-B', 'q2', 7, d(3))
        ..dailyGoalXp = 30;
      final back = ProgressState.decode(p.encode()).game;
      expect(back.totalXp, 42);
      expect(back.streak, 1);
      expect(back.levelOf('M-CN-01'), 1);
      expect(back.mistakes.single.seed, 7);
      expect(back.dailyGoalXp, 30);
    });
  });

  group('chemin et leçons', () {
    final lib = loadReal();
    final parcours = Parcours(defaults: {'Énergie et électricité': 1});
    test('chemin par matière, déblocage dans l\'ordre', () {
      final path = LearningPath.build(lib, parcours, 1, 'Mathématiques');
      expect(path.units, isNotEmpty);
      final g = GameState();
      final ns = path.notions;
      expect(path.isUnlocked(g, ns[0]), isTrue);
      expect(path.isUnlocked(g, ns[1]), isFalse);
      expect(path.current(g)!.id, ns[0].id);
      g.levelUp(ns[0].id);
      expect(path.isUnlocked(g, ns[1]), isTrue);
      expect(path.current(g)!.id, ns[1].id);
      final u2 = path.units[1];
      g.unlockedUnits.add(u2.key);
      expect(path.isUnlocked(g, u2.notions.first), isTrue);
    });
    test('leçon : 6 questions, reproductible, difficulté selon le niveau', () {
      final n = lib.byId['S-EL-14']!;
      final a = buildLesson(lib, n, 1, 5);
      final b = buildLesson(lib, n, 1, 5);
      expect(a.items.length, 6);
      expect(a.items.map((i) => i.key), b.items.map((i) => i.key));
      for (final it in a.items) {
        expect(it.inst.exercise.id.startsWith('PB-'), isFalse);
      }
      final hard = buildLesson(lib, n, 5, 5);
      expect(hard.items.map((i) => i.inst.exercise.difficulty).reduce((x, y) => x + y),
          greaterThanOrEqualTo(a.items.map((i) => i.inst.exercise.difficulty).reduce((x, y) => x + y)));
    });
    test('toutes les notions des chemins ont une leçon complète', () {
      for (final y in [1, 2]) {
        for (final s in Library.subjects) {
          for (final n in LearningPath.build(lib, parcours, y, s).notions) {
            expect(buildLesson(lib, n, 1, 1).items.length, greaterThanOrEqualTo(4), reason: n.id);
          }
        }
      }
    });
    test('déroulé : une erreur revient en fin de leçon', () {
      final plan = buildLesson(lib, lib.byId['M-NC-04']!, 1, 9);
      final s = LessonSession(plan);
      expect(s.answer(_wrong(s.current)).correct, isFalse);
      s.next();
      while (!s.finished) {
        expect(s.answer(_answer(s.current)).correct, isTrue, reason: s.current.key);
        s.next();
      }
      expect(s.total, 6);
      expect(s.correctFirstTry, 5);
      expect(s.correctAfterRetry, 1);
      expect(s.perfect, isFalse);
      expect(s.missed.length, 1);
      expect(s.xp, GameRules.lessonXp + 5);
      expect(s.progress, 1);
    });
    test('saisie illisible : ni erreur ni vie perdue', () {
      final plan = buildLesson(lib, lib.byId['S-EL-14']!, 1, 3);
      final s = LessonSession(plan);
      while (s.current.question.kind == 'choice') {
        s.answer(_answer(s.current));
        s.next();
      }
      final before = s.pos;
      final v = s.answer('3 ++* (');
      expect(v.invalid, isTrue);
      expect(s.answered, isFalse);
      expect(s.errors, 0);
      expect(s.pos, before);
      expect(s.answer('').invalid, isTrue);
      expect(s.answer(_answer(s.current)).correct, isTrue);
    });
    test('leçon parfaite et test de passage', () {
      final s = LessonSession(buildLesson(lib, lib.byId['M-CN-01']!, 1, 2));
      while (!s.finished) {
        s.answer(_answer(s.current));
        s.next();
      }
      expect(s.perfect, isTrue);
      expect(s.xp, GameRules.lessonXp + 6 + GameRules.perfectXp);
      final unit = LearningPath.build(lib, parcours, 1, 'Mathématiques').units.first;
      final c = LessonSession(buildCheckpoint(lib, unit, 4));
      for (var i = 0; i < 3; i++) {
        c.answer(_wrong(c.current));
        c.next();
      }
      expect(c.failed, isTrue);
      expect(c.xp, 0);
    });
    test('entraînement sur les erreurs', () {
      final g = GameState();
      final ex = lib.exercise('X-NC-04-a')!;
      g.addMistake(ex.id, ex.questions.first.id, 12, d(1));
      final p = ProgressState()..boxes['M-CN-03'] = 1;
      final plan = buildPractice(lib, g, p, 3);
      expect(plan.items.first.key, '${ex.id}/${ex.questions.first.id}');
      expect(plan.items.first.inst.seed, 12, reason: 'même énoncé que l\'erreur');
      expect(plan.items.length, greaterThan(1));
    });
  });

  group('fin de leçon', () {
    final lib = loadReal();
    test('XP, série, niveau, objectif, succès', () {
      final g = GameState()..dailyGoalXp = 10;
      final n = lib.byId['M-CN-01']!;
      final s = LessonSession(buildLesson(lib, n, 1, 3));
      while (!s.finished) {
        s.answer(_answer(s.current));
        s.next();
      }
      final r = completeLesson(g, s, d(5, 21));
      expect(r.failed, isFalse);
      expect(r.xp, 21);
      expect(r.streakExtended, isTrue);
      expect(r.streak, 1);
      expect(r.goalJustReached, isTrue);
      expect(r.newLevel, 1);
      expect(g.levelOf('M-CN-01'), 1);
      expect(r.achievements.map((a) => a.id), contains('premiere_lecon'));
      expect(g.todayXp(d(5)), 21);
    });
    test('entraînement : une vie regagnée', () {
      final g = GameState();
      g.loseHeart(d(5, 10));
      g.loseHeart(d(5, 10));
      g.addMistake('X-NC-04-a', lib.exercise('X-NC-04-a')!.questions.first.id, 1, d(5));
      final s = LessonSession(buildPractice(lib, g, ProgressState(), 1));
      while (!s.finished) {
        s.answer(_answer(s.current));
        s.next();
      }
      final r = completeLesson(g, s, d(5, 10));
      expect(r.heartsGained, 1);
      expect(g.currentHearts(d(5, 10)), 4);
    });
  });
}
