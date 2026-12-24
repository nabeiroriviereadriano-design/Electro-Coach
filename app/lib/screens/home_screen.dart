import 'package:coach_core/coach_core.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/game_widgets.dart';
import '../widgets/update_banner.dart';
import 'exam_screen.dart';
import 'path_screen.dart';
import 'settings_screen.dart';
import 'subjects_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenTab});
  final void Function(int) onOpenTab;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final n = context.nn;
    final lib = s.library;
    final yearNotions = s.notionsOfYear(s.year);
    final mastery = s.progress.masteryOf(yearNotions, lib);
    final solved = s.progress.solvedCount();
    final g = s.game;
    final now = s.clock();
    // notion à travailler : matière de la dernière notion vue, sinon l'autre
    final lastSubject = s.progress.lastNotion == null ? null : lib.byId[s.progress.lastNotion!]?.subject;
    final order = [if (lastSubject != null) lastSubject, ...Library.subjects.where((x) => x != lastSubject)];
    Notion? found;
    for (final subject in order) {
      found = s.path(subject).current(g);
      if (found != null) break;
    }
    final next = found;
    return PageBody(children: [
      Row(children: [
        const DotTitle('Accueil', size: 26),
        const SizedBox(width: 6),
        const RedDot(),
        const Spacer(),
        IconButton(
          tooltip: 'Réglages',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
        ),
      ]),
      const SizedBox(height: 4),
      const GameStatusBar(),
      const SizedBox(height: 10),
      UpdateBanner(updater: s.updater),
      AppCard(
        child: Row(children: [
          DailyGoalRing(xp: g.todayXp(now), goal: g.dailyGoalXp),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g.goalReached(now) ? 'Objectif du jour atteint' : 'Objectif du jour', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text('${g.todayXp(now)} / ${g.dailyGoalXp} XP · ${DailyGoal.byXp(g.dailyGoalXp).label}', style: TextStyle(color: n.mid, fontSize: 13)),
              const SizedBox(height: 6),
              Text(
                g.activeToday(now)
                    ? 'Série de ${g.currentStreak(now)} jour(s) assurée aujourd\'hui.'
                    : (g.currentStreak(now) > 0 ? 'Une leçon aujourd\'hui pour garder ta série de ${g.currentStreak(now)} jour(s).' : 'Une leçon par jour lance ta série.'),
                style: TextStyle(color: g.activeToday(now) ? GameColors.flame : n.mid, fontSize: 12.5),
              ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Row(children: [
          ProgressRing(value: mastery, size: 112, caption: s.year == 1 ? 'maîtrise\n1re année' : 'maîtrise\n2e année'),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Exercices réussis', style: TextStyle(color: n.mid, fontSize: 13)),
              Text('$solved', style: const TextStyle(fontFamily: kFontDot, fontWeight: FontWeight.w900, fontSize: 34)),
              const SizedBox(height: 6),
              Text('${yearNotions.length} notions au programme cette année', style: TextStyle(color: n.mid, fontSize: 13)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      if (next != null)
        AppCard(
          highlight: true,
          onTap: () => startLesson(context, s.lessonFor(next), title: next.title),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: NColors.red, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Reprendre mon parcours', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
                const SizedBox(height: 2),
                Text(next.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: n.mid, fontSize: 13)),
                const SizedBox(height: 8),
                Row(children: [
                  LevelDots(level: g.levelOf(next.id), size: 8),
                  const SizedBox(width: 6),
                  Text(g.levelOf(next.id) == 0 ? 'Leçon de niveau 1' : 'Leçon de niveau ${g.levelOf(next.id) + 1}',
                      style: TextStyle(color: n.mid, fontSize: 12)),
                ]),
              ]),
            ),
          ]),
        ),
      const SizedBox(height: 12),
      AppCard(
        onTap: () => startLesson(context, s.practicePlan(), title: 'Entraînement'),
        child: Row(children: [
          const Icon(Icons.fitness_center_rounded, size: 26),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Entraînement', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
              Text(g.mistakes.isEmpty ? 'Révise tes notions fragiles' : '${g.mistakes.length} erreur(s) à retravailler',
                  style: TextStyle(color: n.mid, fontSize: 13)),
            ]),
          ),
          Icon(Icons.chevron_right, color: n.mid),
        ]),
      ),
      const SectionLabel('Matières'),
      Row(children: [
        for (final subject in Library.subjects) ...[
          Expanded(
            child: AppCard(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SubjectScreen(subject: subject))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(subject == 'Mathématiques' ? Icons.functions : Icons.bolt, size: 30),
                const SizedBox(height: 18),
                Text(subject == 'Mathématiques' ? 'Maths' : 'Sciences\nappliquées',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16, height: 1.2)),
                const SizedBox(height: 10),
                ThinBar(value: s.progress.masteryOf(lib.notions.where((x) => x.subject == subject && x.inProgramme), lib)),
              ]),
            ),
          ),
          if (subject != Library.subjects.last) const SizedBox(width: 12),
        ],
      ]),
      const SizedBox(height: 12),
      AppCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ExamHomeScreen())),
        child: Row(children: [
          const Icon(Icons.timer_outlined, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Examen blanc', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text('Sujet complet de maths ou de sciences appliquées, chronométré et noté sur 20',
                  style: TextStyle(color: n.mid, fontSize: 13)),
            ]),
          ),
          Icon(Icons.chevron_right, color: n.mid),
        ]),
      ),
      const SizedBox(height: 18),
      AppCard(
        onTap: () => onOpenTab(3),
        child: Row(children: [
          Icon(Icons.fact_check_outlined, color: n.mid),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${lib.courses.length} cours et ${lib.exercises.length} exercices couvrent le programme. '
              'Voir la couverture et les points en attente de relecture.',
              style: TextStyle(color: n.mid, fontSize: 13),
            ),
          ),
          Icon(Icons.chevron_right, color: n.mid),
        ]),
      ),
    ]);
  }
}
