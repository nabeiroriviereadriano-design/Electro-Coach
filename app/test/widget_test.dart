import 'package:coach_core/coach_core.dart';
import 'package:electro_coach/screens/exam_screen.dart';
import 'package:electro_coach/screens/exercise_screen.dart';
import 'package:electro_coach/screens/home_shell.dart';
import 'package:electro_coach/screens/lesson_screen.dart';
import 'package:electro_coach/screens/path_screen.dart';
import 'package:electro_coach/screens/notion_screen.dart';
import 'package:electro_coach/screens/settings_screen.dart';
import 'package:electro_coach/state/app_state.dart';
import 'package:electro_coach/widgets/calculator_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late AppState s;
  setUp(() async => s = await realState());

  Future<void> phone(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(412, 915);
    addTearDown(t.view.reset);
  }

  testWidgets('accueil : reprise du parcours et matières', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const HomeShell()));
    await t.pumpAndSettle();
    expect(find.text('Reprendre mon parcours'), findsOneWidget);
    expect(find.text('Objectif du jour'), findsOneWidget);
    expect(find.byKey(const Key('streak-chip')), findsWidgets);
    expect(find.text('Maths'), findsWidgets);
    expect(find.textContaining('Sciences'), findsWidgets);
  });

  testWidgets('les quatre onglets s\'affichent sans erreur', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const HomeShell()));
    await t.pumpAndSettle();
    for (final tab in ['Parcours', 'Cours', 'Progression', 'Accueil']) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: tab);
    }
    await t.tap(find.text('Progression').last);
    await t.pumpAndSettle();
    final label = find.text('Couverture du programme officiel'.toUpperCase());
    await t.scrollUntilVisible(label, 200, scrollable: find.byType(Scrollable).hitTestable().first, maxScrolls: 60);
    expect(label, findsOneWidget);
  });

  testWidgets('parcours : changement d\'année', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const HomeShell()));
    await t.pumpAndSettle();
    await t.tap(find.text('Parcours').last);
    await t.pumpAndSettle();
    await t.tap(find.text('2e année').first);
    await t.pumpAndSettle();
    expect(s.year, 2);
    final first = s.path('Mathématiques').notions.first;
    expect(find.byKey(Key('node-${first.id}')), findsOneWidget);
    expect(find.text('COMMENCER'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(PathScreen), matching: find.text('Sciences')));
    await t.pumpAndSettle();
    expect(find.byKey(Key('node-${s.path('Sciences appliquées').notions.first.id}')), findsOneWidget);
  });

  /// Répond à la question en cours de la leçon, juste ou faux.
  Future<bool> answerCurrent(WidgetTester t, {required bool right}) async {
    final st = t.state(find.byType(LessonScreen)) as dynamic;
    final LessonItem it = st.session.current;
    final q = it.question;
    final v = it.inst.expected[q.id]!;
    if (q.kind == 'choice') {
      final c = right ? v.re.round() : (v.re.round() + 1) % q.choices.length;
      await reveal(t, find.byKey(Key('choice-$c')));
      await t.tap(find.byKey(Key('choice-$c')));
    } else {
      await reveal(t, find.byKey(const Key('lesson-input')));
      await t.enterText(find.byKey(const Key('lesson-input')), right ? formatExpected(q, v) : '123456789');
    }
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('lesson-check')));
    await t.pumpAndSettle();
    final ok = find.byKey(const Key('feedback-ok')).evaluate().isNotEmpty;
    await t.tap(find.byKey(const Key('lesson-continue')));
    await t.pumpAndSettle();
    return ok;
  }

  testWidgets('leçon depuis le chemin : erreur reprise en fin de leçon, bilan, niveau 1', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const HomeShell()));
    await t.pumpAndSettle();
    await t.tap(find.text('Parcours').last);
    await t.pumpAndSettle();
    final n = s.path('Mathématiques').notions.first;
    await t.tap(find.byKey(Key('node-${n.id}')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('start-lesson')));
    await t.pumpAndSettle();
    expect(find.byType(LessonScreen), findsOneWidget);

    expect(await answerCurrent(t, right: false), isFalse);
    expect(s.hearts, 4, reason: 'une vie perdue');
    expect(s.game.mistakes, isNotEmpty);
    var steps = 1;
    while (find.byType(LessonScreen).evaluate().isNotEmpty) {
      expect(await answerCurrent(t, right: true), isTrue, reason: 'étape $steps');
      steps++;
      expect(steps, lessThan(12));
    }
    expect(steps, 7, reason: '6 questions + la question ratée reprise');
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('result-title')), findsOneWidget);
    expect(find.text('Leçon terminée !'), findsOneWidget);
    expect(s.game.levelOf(n.id), 1);
    expect(s.game.lessonsDone, 1);
    expect(s.game.totalXp, greaterThanOrEqualTo(GameRules.lessonXp + 5));
    expect(s.game.currentStreak(DateTime.now()), 1);
    expect(s.game.unlocked.containsKey('premiere_lecon'), isTrue);
    expect(s.game.mistakes, isEmpty, reason: 'erreur corrigée à la reprise');

    await t.tap(find.byKey(const Key('result-continue')));
    await t.pumpAndSettle();
    expect(find.byType(LessonResultScreen), findsNothing);
    expect(find.text('COMMENCER'), findsOneWidget, reason: 'nœud suivant proposé');
    expect(s.path('Mathématiques').current(s.game)!.id, isNot(n.id));
  });

  testWidgets('leçon parfaite : bilan et confettis', (t) async {
    await phone(t);
    final plan = s.lessonFor(s.path('Sciences appliquées').notions.first);
    await t.pumpWidget(wrap(s, Builder(builder: (c) => Scaffold(body: Center(child: FilledButton(
        onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => LessonScreen(plan: plan))), child: const Text('go')))))));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    while (find.byType(LessonScreen).evaluate().isNotEmpty) {
      expect(await answerCurrent(t, right: true), isTrue);
    }
    expect(find.text('Leçon parfaite !'), findsOneWidget);
    expect(s.game.perfectLessons, 1);
    expect(s.hearts, 5);
  });

  testWidgets('leçon : saisie illisible signalée sans perte de vie', (t) async {
    await phone(t);
    final plan = buildLesson(s.library, s.library.byId['S-EL-14']!, 1, 3);
    await t.pumpWidget(wrap(s, LessonScreen(plan: plan)));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('lesson-input')), '3 ++* (');
    await t.pump();
    await t.tap(find.byKey(const Key('lesson-check')));
    await t.pump();
    expect(find.textContaining('Saisie illisible'), findsOneWidget);
    expect(find.byKey(const Key('feedback-ko')), findsNothing);
    expect(s.hearts, 5);
  });

  testWidgets('plus de vies : la leçon ne démarre pas, entraînement proposé', (t) async {
    await phone(t);
    s.game.hearts = 0;
    s.game.heartsAt = DateTime.now();
    await t.pumpWidget(wrap(s, const HomeShell()));
    await t.pumpAndSettle();
    await t.tap(find.text('Parcours').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key('node-${s.path('Mathématiques').notions.first.id}')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('start-lesson')));
    await t.pumpAndSettle();
    expect(find.text('Plus de vies'), findsOneWidget);
    expect(find.byType(LessonScreen), findsNothing);
  });

  testWidgets('réglages : objectif du jour et vies', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const SettingsScreen()));
    await t.pumpAndSettle();
    await reveal(t, find.byKey(const Key('goal-30')));
    await t.tap(find.byKey(const Key('goal-30')));
    await t.pumpAndSettle();
    expect(s.game.dailyGoalXp, 30);
    await reveal(t, find.text('Vies dans les leçons'));
    await t.tap(find.text('Vies dans les leçons'));
    await t.pumpAndSettle();
    expect(s.game.heartsEnabled, isFalse);
  });

  testWidgets('cours : tableau, schéma et courbe se dessinent', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, NotionScreen(notion: s.library.byId['S-EL-10']!)));
    await t.pumpAndSettle();
    expect(find.text('Impédances en régime sinusoïdal'), findsOneWidget);
    await t.drag(find.byType(ListView).first, const Offset(0, -2500));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(s.progress.coursesRead, contains('C-EL-10'));
  });

  testWidgets('notion hors programme : référentiel affiché sans cours', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, NotionScreen(notion: s.library.byId['M-CV-X1']!)));
    await t.pumpAndSettle();
    expect(find.text('Le cours de cette notion est en préparation.'), findsOneWidget);
    expect(find.text('Ce que demande le référentiel'), findsOneWidget);
  });

  testWidgets('toutes les notions au programme ont un cours qui s\'affiche', (t) async {
    await phone(t);
    for (final id in ['S-QE-03', 'S-PR-07', 'S-MO-06', 'S-CH-03', 'M-SF-03']) {
      await t.pumpWidget(wrap(s, NotionScreen(notion: s.library.byId[id]!)));
      await t.pumpAndSettle();
      expect(find.text('Le cours de cette notion est en préparation.'), findsNothing, reason: id);
      expect(t.takeException(), isNull, reason: id);
    }
  });

  testWidgets('examen blanc : accueil des épreuves', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const ExamHomeScreen()));
    await t.pumpAndSettle();
    expect(find.text('Mathématiques'), findsOneWidget);
    expect(find.text('Commencer l\'épreuve'), findsNWidgets(2));
  });

  testWidgets('examen blanc : copie parfaite → 20/20 enregistré', (t) async {
    await phone(t);
    final d = drawExam(s.library, ExamKind.maths, 7);
    await t.pumpWidget(wrap(s, const ExamRunScreen(kind: ExamKind.maths, seed: 7, timed: false)));
    await t.pumpAndSettle();
    // On remplit la copie par l'état de l'écran (la liste est paresseuse).
    final st = t.state(find.byType(ExamRunScreen)) as dynamic;
    for (final p in d.parts) {
      for (final q in p.exercise.questions) {
        final key = '${p.exercise.id}/${q.id}';
        final v = p.expected[q.id]!;
        if (q.kind == 'choice') {
          st.choices[key] = v.re.round();
        } else {
          (st.controllers[key] as TextEditingController).text = formatExpected(q, v);
        }
      }
    }
    await reveal(t, find.text('Rendre ma copie'));
    await t.tap(find.text('Rendre ma copie'));
    await t.pumpAndSettle();
    await t.tap(find.text('Rendre'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(s.examLast(ExamKind.maths), 20, reason: 'copie parfaite');
    expect(s.examCount(ExamKind.maths), 1);
    expect((st.score as ExamScore).on20, 20);
  });

  testWidgets('examen blanc : copie blanche → 0/20 et corrigés visibles', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const ExamRunScreen(kind: ExamKind.sciences, seed: 2, timed: false)));
    await t.pumpAndSettle();
    await reveal(t, find.text('Rendre ma copie'));
    await t.tap(find.text('Rendre ma copie'));
    await t.pumpAndSettle();
    expect(find.textContaining('sans réponse'), findsOneWidget);
    await t.tap(find.text('Rendre'));
    await t.pumpAndSettle();
    expect(s.examLast(ExamKind.sciences), 0);
    expect(find.textContaining('Réponse attendue'), findsWidgets);
  });

  testWidgets('examen blanc chronométré : le temps défile', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const ExamRunScreen(kind: ExamKind.maths, seed: 1)));
    await t.pump();
    expect(find.text('2:00:00'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('1:59:57'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('exercice : bonnes réponses saisies → réussite enregistrée', (t) async {
    await phone(t);
    final ex = s.library.exercise('X-EL-10-a')!;
    final inst = generate(ex, 3);
    await t.pumpWidget(wrap(s, ExerciseScreen(exercise: ex, seed: 3)));
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    for (final (i, q) in ex.questions.indexed) {
      await t.enterText(fields.at(i), formatExpected(q, inst.expected[q.id]!));
    }
    await reveal(t, find.text('Valider ma réponse'));
    await t.tap(find.text('Valider ma réponse'));
    await t.pumpAndSettle();
    final messages = [
      for (final w in t.widgetList<Text>(find.byType(Text)))
        if ((w.data ?? '').contains('réponse') || (w.data ?? '').contains('attendue') || (w.data ?? '').contains('Unité')) w.data
    ];
    final typed = [for (final w in t.widgetList<TextField>(find.byType(TextField))) w.controller?.text];
    expect(s.progress.attempts['X-EL-10-a']?.last.correct, isTrue, reason: 'saisies $typed → $messages');
    expect(s.progress.boxes['S-EL-10'], 1);
    await reveal(t, find.text('Bravo, tout est juste !'));
    expect(find.text('Bravo, tout est juste !'), findsOneWidget);
    await reveal(t, find.text('Voir le corrigé'));
    await t.tap(find.text('Voir le corrigé'));
    await t.pumpAndSettle();
    expect(find.textContaining('Réponse attendue'), findsWidgets);
  });

  testWidgets('exercice : mauvaise unité signalée', (t) async {
    await phone(t);
    final ex = s.library.exercise('X-EL-10-a')!;
    await t.pumpWidget(wrap(s, ExerciseScreen(exercise: ex, seed: 3)));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '12 V');
    await reveal(t, find.text('Valider ma réponse'));
    await t.tap(find.text('Valider ma réponse'));
    await t.pumpAndSettle();
    expect(find.textContaining('Unité incorrecte'), findsOneWidget);
    expect(s.progress.boxes['S-EL-10'] ?? 0, 0);
  });

  testWidgets('exercice : facteur 1000 expliqué, puis calcul détaillé dans le corrigé', (t) async {
    await phone(t);
    final ex = s.library.exercise('X-EL-10-a')!;
    final inst = generate(ex, 3);
    final q = ex.questions.firstWhere((q) => q.kind == 'numeric' && q.unit.isNotEmpty);
    final i = ex.questions.indexOf(q);
    await t.pumpWidget(wrap(s, ExerciseScreen(exercise: ex, seed: 3)));
    await t.pumpAndSettle();
    // valeur 1000 fois trop grande, sans unité
    await t.enterText(find.byType(TextField).at(i), '${inst.expected[q.id]!.re * 1000}');
    await reveal(t, find.text('Valider ma réponse'));
    await t.tap(find.text('Valider ma réponse'));
    await t.pumpAndSettle();
    await reveal(t, find.byKey(const Key('error-hint')));
    expect(find.textContaining('facteur 1000'), findsOneWidget);
    await reveal(t, find.text('Voir le corrigé'));
    await t.tap(find.text('Voir le corrigé'));
    await t.pumpAndSettle();
    await reveal(t, find.text('Calcul détaillé').first);
    expect(find.text('Calcul détaillé'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('calculatrice : calcul complexe et mode degrés', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, Builder(builder: (c) => Scaffold(appBar: AppBar(actions: const [CalculatorButton()]), body: const SizedBox()))));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Calculatrice'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('calc-input')), 'sin(30)');
    await t.tap(find.byKey(const Key('calc-equals')));
    await t.pumpAndSettle();
    expect(find.text('= 0,5'), findsOneWidget);
    await t.enterText(find.byKey(const Key('calc-input')), '10∠30 + 10∠-30');
    await t.tap(find.byKey(const Key('calc-equals')));
    await t.pumpAndSettle();
    expect(s.calculator.ans.re, closeTo(17.32, 0.01));
    expect(t.takeException(), isNull);
  });

  testWidgets('exercice à QCM : choix puis validation', (t) async {
    await phone(t);
    final ex = s.library.exercise('X-EL-10-b')!;
    await t.pumpWidget(wrap(s, ExerciseScreen(exercise: ex, seed: 1)));
    await t.pumpAndSettle();
    await reveal(t, find.text('en retard'));
    await t.tap(find.text('en retard'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('réglages : répartition modifiable', (t) async {
    await phone(t);
    await t.pumpWidget(wrap(s, const SplitScreen()));
    await t.pumpAndSettle();
    expect(find.text('Calcul et numération'), findsOneWidget);
    await s.setYearFor('Maîtrise des procédés', 1);
    expect(s.parcours.yearOf(s.library.byId['S-PR-01']!), 1);
  });
}
