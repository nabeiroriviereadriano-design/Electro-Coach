// Captures d'écran de l'interface réelle (polices, icônes et formules chargées),
// générées en CI : flutter test --update-goldens screenshot_test/
import 'package:coach_core/coach_core.dart';
import 'package:electro_coach/screens/exam_screen.dart';
import 'package:electro_coach/screens/exercise_screen.dart';
import 'package:electro_coach/screens/home_shell.dart';
import 'package:electro_coach/screens/lesson_screen.dart';
import 'package:electro_coach/screens/notion_screen.dart';
import 'package:electro_coach/screens/settings_screen.dart';
import 'package:electro_coach/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support.dart';

const phone = Size(412, 915);
const desktop = Size(1366, 860);

Future<void> shot(WidgetTester t, String name, Size size, Widget home, AppState s,
    {Brightness b = Brightness.dark, Future<void> Function(WidgetTester)? before}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(wrap(s, home, b: b));
  await t.pumpAndSettle();
  if (before != null) await before(t);
  await t.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  late AppState s;
  setUpAll(loadFonts);
  setUp(() async {
    s = await realState();
    // un peu de progression pour des écrans vivants
    final ex = s.library.exercise('X-NC-01-a')!;
    s.progress.recordAttempt(ex, 1, true);
    s.progress.recordAttempt(ex, 2, true);
    s.progress.recordAttempt(s.library.exercise('X-NC-04-a')!, 1, true);
    // et un peu de jeu : série, XP de la semaine, notions validées, succès
    final now = DateTime.now();
    final g = s.game;
    for (var i = 4; i >= 1; i--) {
      final day = now.subtract(Duration(days: i));
      g.addXp([22, 15, 31, 18][i - 1], day);
      g.markActive(day);
    }
    g.addXp(12, now);
    g.markActive(now);
    g.bestStreak = 9;
    g.lessonsDone = 11;
    g.perfectLessons = 4;
    final ns = s.path('Mathématiques').notions;
    for (var i = 0; i < 4; i++) {
      for (var k = 0; k < 4 - i; k++) {
        g.levelUp(ns[i].id);
      }
    }
    g.loseHeart(now);
    g.checkAchievements(now);
  });

  testWidgets('01-accueil', (t) => shot(t, '01-accueil', phone, const HomeShell(), s));
  testWidgets('02-parcours', (t) => shot(t, '02-parcours', phone, const HomeShell(), s, before: (t) async {
        await t.tap(find.text('Parcours').last);
      }));
  testWidgets('03-cours-complexes', (t) => shot(t, '03-cours-complexes', phone, NotionScreen(notion: s.library.byId['M-NC-01']!), s));
  testWidgets('04-cours-impedances', (t) => shot(t, '04-cours-impedances', phone, NotionScreen(notion: s.library.byId['S-EL-10']!), s,
          before: (t) async {
        await t.drag(find.byType(ListView).first, const Offset(0, -900));
      }));
  testWidgets('05-exercice', (t) => shot(t, '05-exercice', phone, ExerciseScreen(exercise: s.library.exercise('X-EL-10-a')!, seed: 3), s));
  testWidgets('06-exercice-corrige', (t) {
    final ex = s.library.exercise('X-NC-01-a')!;
    final inst = generate(ex, 5);
    return shot(t, '06-exercice-corrige', phone, ExerciseScreen(exercise: ex, seed: 5), s, before: (t) async {
      await t.enterText(find.byType(TextField).at(0), formatExpected(ex.questions[0], inst.expected['q1']!));
      await t.enterText(find.byType(TextField).at(1), '1 + j');
      await reveal(t, find.text('Valider ma réponse'));
      await t.tap(find.text('Valider ma réponse'));
      await t.pumpAndSettle();
      await reveal(t, find.text('Voir le corrigé'));
      await t.tap(find.text('Voir le corrigé'));
    });
  });
  testWidgets('07-progression', (t) => shot(t, '07-progression', phone, const HomeShell(), s, before: (t) async {
        await t.tap(find.text('Progression').last);
      }));
  testWidgets('08-reglages', (t) => shot(t, '08-reglages', phone, const SettingsScreen(), s));
  testWidgets('14-lecon', (t) {
    final plan = buildLesson(s.library, s.library.byId['S-EL-10']!, 2, 4);
    return shot(t, '14-lecon', phone, LessonScreen(plan: plan), s);
  });
  testWidgets('15-lecon-erreur', (t) {
    final plan = buildLesson(s.library, s.library.byId['S-EL-14']!, 1, 3);
    return shot(t, '15-lecon-erreur', phone, LessonScreen(plan: plan), s, before: (t) async {
      await t.enterText(find.byKey(const Key('lesson-input')), '0,0012');
      await t.pump();
      await t.tap(find.byKey(const Key('lesson-check')));
      await t.pumpAndSettle();
      final more = find.text('Voir le calcul détaillé');
      if (more.evaluate().isNotEmpty) await t.tap(more);
    });
  });
  testWidgets('16-bilan', (t) {
    final plan = buildLesson(s.library, s.library.byId['M-NC-01']!, 1, 2);
    final session = LessonSession(plan, startedAt: DateTime.now().subtract(const Duration(minutes: 3, seconds: 12)));
    while (!session.finished) {
      final it = session.current;
      final v = it.inst.expected[it.question.id]!;
      session.answer(it.question.kind == 'choice' ? '${v.re.round()}' : formatExpected(it.question, v));
      session.next();
    }
    final r = completeLesson(s.game, session, DateTime.now(), path: s.path('Mathématiques'));
    return shot(t, '16-bilan', phone, LessonResultScreen(result: r, session: session, endedAt: DateTime.now()), s);
  });
  testWidgets('09-windows-cours', (t) => shot(t, '09-windows-cours', desktop, NotionScreen(notion: s.library.byId['S-EL-10']!), s));
  testWidgets('10-accueil-clair', (t) => shot(t, '10-accueil-clair', phone, const HomeShell(), s, b: Brightness.light));
  testWidgets('11-examen-blanc', (t) => shot(t, '11-examen-blanc', phone, const ExamHomeScreen(), s));
  testWidgets('12-examen-sujet', (t) => shot(t, '12-examen-sujet', phone, const ExamRunScreen(kind: ExamKind.sciences, seed: 4, timed: false), s));
  testWidgets('13-examen-corrige', (t) => shot(t, '13-examen-corrige', phone, const ExamRunScreen(kind: ExamKind.maths, seed: 4, timed: false), s,
          before: (t) async {
        await reveal(t, find.text('Rendre ma copie'));
        await t.tap(find.text('Rendre ma copie'));
        await t.pumpAndSettle();
        await t.tap(find.text('Rendre'));
        await t.pumpAndSettle();
        await t.drag(find.byType(ListView).first, const Offset(0, 30000));
      }));
}
