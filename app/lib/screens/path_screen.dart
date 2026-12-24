import 'dart:math' as math;

import 'package:coach_core/coach_core.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/game_widgets.dart';
import 'lesson_screen.dart';
import 'notion_screen.dart';

/// Chemin d'apprentissage façon Duolingo : unités et notions à débloquer.
class PathScreen extends StatefulWidget {
  const PathScreen({super.key});

  @override
  State<PathScreen> createState() => _PathScreenState();
}

class _PathScreenState extends State<PathScreen> {
  String subject = Library.subjects.first;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final n = context.nn;
    final g = s.game;
    final path = s.path(subject);
    final current = path.current(g);
    final rows = <Widget Function()>[
      () => const Padding(padding: EdgeInsets.only(bottom: 6), child: GameStatusBar()),
      () => Row(children: [
            const DotTitle('Mon parcours', size: 26),
            const Spacer(),
            Text('${(path.progress(g) * 100).round()} %', style: TextStyle(fontFamily: kFontMono, color: n.mid, fontSize: 13)),
          ]),
      () => const SizedBox(height: 10),
      () => SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Mathématiques', label: Text('Maths'), icon: Icon(Icons.functions)),
              ButtonSegment(value: 'Sciences appliquées', label: Text('Sciences'), icon: Icon(Icons.bolt)),
            ],
            selected: {subject},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => subject = v.first),
          ),
      () => const SizedBox(height: 8),
      () => SegmentedButton<int>(
            segments: const [ButtonSegment(value: 1, label: Text('1re année')), ButtonSegment(value: 2, label: Text('2e année'))],
            selected: {s.year},
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            onSelectionChanged: (v) => s.setYear(v.first),
          ),
      () => const SizedBox(height: 12),
      () => _PracticeCard(count: g.mistakes.length),
    ];
    var index = 0;
    for (final u in path.units) {
      rows.add(() => _UnitBanner(unit: u, path: path));
      for (final x in u.notions) {
        final i = index++;
        rows.add(() => _NodeRow(notion: x, path: path, index: i, current: current?.id == x.id));
      }
    }
    if (path.units.isEmpty) {
      rows.add(() => Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Text('Aucune notion de cette matière dans cette année. Vérifie la répartition dans les réglages.',
                textAlign: TextAlign.center, style: TextStyle(color: n.mid)),
          ));
    }
    rows.add(() => const SizedBox(height: 40));
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      itemCount: rows.length,
      itemBuilder: (_, i) => rows[i](),
    );
  }
}

/// Démarre une leçon (en vérifiant les vies).
Future<void> startLesson(BuildContext context, LessonPlan plan, {String? title}) async {
  final s = AppScope.of(context);
  if (plan.isEmpty) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Rien à travailler ici pour l\'instant.')));
    return;
  }
  if (plan.kind == LessonKind.lesson && s.outOfHearts) {
    await showOutOfHearts(context);
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LessonScreen(plan: plan, title: title)));
}

Future<void> showOutOfHearts(BuildContext context) {
  final s = AppScope.of(context);
  final next = s.game.nextHeartIn(s.clock());
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.heart_broken_rounded, color: NColors.red, size: 40),
      title: const Text('Plus de vies'),
      content: Text(
        'Une vie revient toutes les 30 minutes${next == null ? '' : ' (prochaine dans ${formatDurationShort(next)})'}. '
        'Un entraînement sur tes erreurs te rend une vie tout de suite.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Plus tard')),
        FilledButton(
          onPressed: () {
            Navigator.pop(c);
            startLesson(context, s.practicePlan(), title: 'Entraînement');
          },
          child: const Text('S\'entraîner'),
        ),
      ],
    ),
  );
}

class _PracticeCard extends StatelessWidget {
  const _PracticeCard({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final n = context.nn;
    return AppCard(
      onTap: () => startLesson(context, s.practicePlan(), title: 'Entraînement'),
      child: Row(children: [
        const Icon(Icons.fitness_center_rounded, size: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Entraînement', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            Text(
              count == 0 ? 'Révise tes notions les plus fragiles · rend une vie' : '$count question(s) ratée(s) à retravailler · rend une vie',
              style: TextStyle(color: n.mid, fontSize: 12.5),
            ),
          ]),
        ),
        Icon(Icons.chevron_right, color: n.mid),
      ]),
    );
  }
}

class _UnitBanner extends StatelessWidget {
  const _UnitBanner({required this.unit, required this.path});
  final PathUnit unit;
  final LearningPath path;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = s.game;
    final n = context.nn;
    final open = path.unitUnlocked(g, unit);
    final done = unit.notions.where((x) => g.levelOf(x.id) > 0).length;
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          color: open ? n.invertedBg : n.card,
          borderRadius: BorderRadius.circular(18),
          border: open ? null : Border.all(color: n.line),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('UNITÉ ${unit.index + 1}', style: TextStyle(color: open ? n.invertedFg.withValues(alpha: 0.7) : n.mid, fontSize: 11.5, letterSpacing: 1.2)),
              const SizedBox(height: 2),
              Text(unit.domain, style: TextStyle(color: open ? n.invertedFg : n.fg, fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 4),
              Text('$done / ${unit.notions.length} notions', style: TextStyle(color: open ? n.invertedFg.withValues(alpha: 0.7) : n.mid, fontSize: 12)),
            ]),
          ),
          if (!open)
            OutlinedButton.icon(
              onPressed: () => startLesson(context, s.checkpointPlan(unit), title: 'Test de passage · ${unit.domain}'),
              icon: const Icon(Icons.fast_forward_rounded, size: 18),
              label: const Text('Passer'),
            )
          else
            Icon(path.unitComplete(g, unit) ? Icons.workspace_premium_rounded : Icons.menu_book_rounded,
                color: path.unitComplete(g, unit) ? GameColors.gold : n.invertedFg),
        ]),
      ),
    );
  }
}

class _NodeRow extends StatelessWidget {
  const _NodeRow({required this.notion, required this.path, required this.index, required this.current});
  final Notion notion;
  final LearningPath path;
  final int index;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = s.game;
    final n = context.nn;
    final level = g.levelOf(notion.id);
    final open = path.isUnlocked(g, notion);
    final dx = math.sin(index * 0.95) * 78;
    final size = current ? 78.0 : 66.0;
    final color = !open ? n.card : (level >= GameRules.maxLevel ? GameColors.gold : (level > 0 || current ? NColors.red : n.fg));
    final icon = !open
        ? Icons.lock_rounded
        : level >= GameRules.maxLevel
            ? Icons.workspace_premium_rounded
            : level > 0
                ? Icons.check_rounded
                : Icons.star_rounded;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(children: [
        if (current)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: n.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: NColors.red)),
            transform: Matrix4.translationValues(dx, 0, 0),
            child: Text(level == 0 ? 'COMMENCER' : 'CONTINUER', style: const TextStyle(color: NColors.red, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1)),
          ),
        Transform.translate(
          offset: Offset(dx, 0),
          child: Semantics(
            button: true,
            label: '${notion.title}, niveau $level sur ${GameRules.maxLevel}${open ? '' : ', verrouillé'}',
            child: GestureDetector(
              key: Key('node-${notion.id}'),
              onTap: () => _openSheet(context, open),
              child: SizedBox(
                width: size + 14,
                height: size + 14,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox(
                    width: size + 12,
                    height: size + 12,
                    child: CircularProgressIndicator(
                      value: level / GameRules.maxLevel,
                      strokeWidth: 5,
                      backgroundColor: n.line,
                      color: GameColors.gold,
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      border: open ? null : Border.all(color: n.line, width: 2),
                      boxShadow: open ? [BoxShadow(color: color.withValues(alpha: 0.35), offset: const Offset(0, 5))] : null,
                    ),
                    child: Icon(icon, size: size * 0.45, color: !open ? n.mid : (color == n.fg ? n.bg : Colors.white)),
                  ),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Transform.translate(
          offset: Offset(dx, 0),
          child: SizedBox(
            width: 170,
            child: Text(notion.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: open ? n.fg : n.mid, height: 1.25)),
          ),
        ),
      ]),
    );
  }

  void _openSheet(BuildContext context, bool open) {
    final s = AppScope.of(context);
    final g = s.game;
    final level = g.levelOf(notion.id);
    final u = path.unitOf(notion);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(notion.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
          const SizedBox(height: 6),
          Row(children: [
            LevelDots(level: level),
            const SizedBox(width: 8),
            Text('Niveau $level / ${GameRules.maxLevel}', style: TextStyle(color: context.nn.mid, fontSize: 13)),
          ]),
          const SizedBox(height: 16),
          if (open)
            FilledButton(
              key: const Key('start-lesson'),
              style: FilledButton.styleFrom(backgroundColor: NColors.red, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)),
              onPressed: () {
                Navigator.pop(c);
                startLesson(context, s.lessonFor(notion), title: notion.title);
              },
              child: Text(level >= GameRules.maxLevel ? 'Leçon de révision' : (level == 0 ? 'Commencer · niveau 1' : 'Leçon · niveau ${level + 1}')),
            )
          else ...[
            Text('Termine la notion précédente pour ouvrir celle-ci, ou passe le test de l\'unité si tu la maîtrises déjà.',
                style: TextStyle(color: context.nn.mid, height: 1.4)),
            const SizedBox(height: 12),
            if (u != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () {
                  Navigator.pop(c);
                  startLesson(context, s.checkpointPlan(u), title: 'Test de passage · ${u.domain}');
                },
                icon: const Icon(Icons.fast_forward_rounded),
                label: const Text('Test de passage de l\'unité'),
              ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            onPressed: () {
              Navigator.pop(c);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => NotionScreen(notion: notion)));
            },
            icon: const Icon(Icons.menu_book_rounded),
            label: const Text('Cours et exercices libres'),
          ),
        ]),
      ),
    );
  }
}
