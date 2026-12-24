import 'dart:math' as math;

import 'package:coach_core/coach_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../render/blocks.dart';
import '../render/rich_content.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/calculator_sheet.dart';
import '../widgets/common.dart';
import '../widgets/game_widgets.dart';

const _praise = ['Bravo !', 'Exact !', 'Bien vu !', 'Excellent !', 'Parfait !', 'Juste !'];

/// Leçon façon Duolingo : une question à la fois, correction immédiate.
class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, required this.plan, this.title});
  final LessonPlan plan;
  final String? title;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  LessonSession? _session;
  final ctrl = TextEditingController();
  int? choice;
  bool outOfHearts = false;
  bool finishing = false;

  LessonSession get session => _session!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _session ??= LessonSession(widget.plan, startedAt: AppScope.of(context).clock());
  }

  @override
  void initState() {
    super.initState();
    ctrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  bool get _canCheck => session.current.question.kind == 'choice' ? choice != null : ctrl.text.trim().isNotEmpty;

  void _check() {
    if (!_canCheck || session.answered) return;
    final s = AppScope.of(context);
    final q = session.current.question;
    final v = s.answerLesson(session, q.kind == 'choice' ? '$choice' : ctrl.text);
    if (v.invalid) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(v.message), duration: const Duration(seconds: 3)));
      return;
    }
    v.correct ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact();
    setState(() {});
  }

  Future<void> _continue() async {
    final s = AppScope.of(context);
    if (widget.plan.kind == LessonKind.lesson && s.outOfHearts) {
      setState(() => outOfHearts = true);
      return;
    }
    session.next();
    ctrl.clear();
    choice = null;
    if (session.finished || session.failed) {
      await _finish();
      return;
    }
    setState(() {});
  }

  Future<void> _finish() async {
    if (finishing) return;
    finishing = true;
    final s = AppScope.of(context);
    final r = await s.finishLesson(session);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => LessonResultScreen(result: r, session: session, endedAt: s.clock()),
    ));
  }

  Future<void> _quit() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Quitter la leçon ?'),
        content: const Text('Ta progression dans cette leçon sera perdue.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Continuer la leçon')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Quitter')),
        ],
      ),
    );
    if (go == true && mounted) Navigator.of(context).pop();
  }

  String get _kindLabel => switch (widget.plan.kind) {
        LessonKind.lesson => 'Leçon · niveau ${widget.plan.targetLevel}',
        LessonKind.practice => 'Entraînement',
        LessonKind.checkpoint => 'Test de passage · ${math.max(0, (widget.plan.maxErrors ?? 0) - session.errors)} erreur(s) encore permise(s)',
      };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final n = context.nn;
    if (outOfHearts) return _OutOfHearts(onQuit: () => Navigator.of(context).pop());
    if (session.finished && session.total > 0) {
      // fin de leçon en cours d'enregistrement, avant le bilan
      return const Scaffold(body: SizedBox.expand());
    }
    if (session.total == 0) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Rien à travailler ici pour l\'instant.')));
    }
    final it = session.current;
    final q = it.question;
    final v = session.last;
    final showHearts = widget.plan.kind == LessonKind.lesson && s.game.heartsEnabled;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _quit();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(children: [
                IconButton(tooltip: 'Quitter', icon: const Icon(Icons.close_rounded), onPressed: _quit),
                Expanded(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: session.progress),
                    duration: const Duration(milliseconds: 350),
                    builder: (context, value, child) => ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(key: const Key('lesson-progress'), value: value, minHeight: 14, backgroundColor: n.line, color: GameColors.ok),
                    ),
                  ),
                ),
                if (showHearts) ...[
                  const SizedBox(width: 6),
                  StatChip(icon: Icons.favorite_rounded, value: '${s.hearts}', color: NColors.red),
                ],
                const CalculatorButton(),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                children: [
                  Row(children: [
                    Expanded(child: Text(_kindLabel.toUpperCase(), style: TextStyle(color: n.mid, fontSize: 11.5, letterSpacing: 1.1))),
                    if (it.retry) const Pill('À revoir', color: GameColors.flame),
                  ]),
                  if (session.combo >= 3 && v == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        const Icon(Icons.local_fire_department_rounded, color: GameColors.flame, size: 20),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text('${session.combo} bonnes réponses d\'affilée',
                              style: const TextStyle(color: GameColors.flame, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 10),
                  Text(it.inst.exercise.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                  const SizedBox(height: 10),
                  if (it.inst.exercise.statement.isNotEmpty)
                    AppCard(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: BlockList(it.inst.exercise.statement, render: it.inst.render, env: it.inst.env)),
                  const SizedBox(height: 14),
                  RichContent(it.inst.render(q.prompt), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.35)),
                  const SizedBox(height: 12),
                  if (q.kind == 'choice')
                    for (final (k, c) in choiceOrder(it.inst, q).indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ChoiceTile(
                          key: Key('choice-$c'),
                          letter: String.fromCharCode(65 + k),
                          text: it.inst.render(q.choices[c]),
                          selected: choice == c,
                          state: v == null ? null : (it.inst.expected[q.id]!.re.round() == c ? true : (choice == c ? false : null)),
                          onTap: v == null ? () => setState(() => choice = c) : null,
                        ),
                      )
                  else
                    TextField(
                      key: const Key('lesson-input'),
                      controller: ctrl,
                      enabled: v == null,
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if (v == null) {
                          _check();
                        } else {
                          _continue();
                        }
                      },
                      style: const TextStyle(fontFamily: kFontMono, fontSize: 19),
                      decoration: InputDecoration(
                        hintText: switch (q.kind) {
                          'complex' => 'ex. 3 + j4  ou  5∠53',
                          'base' => q.base == 2 ? 'ex. 101101' : 'ex. 3F',
                          _ => q.unit.isEmpty ? 'ta réponse' : 'ex. 12,5 ${q.unit}',
                        },
                        suffixText: q.unit.isEmpty ? null : q.unit,
                      ),
                    ),
                ],
              ),
            ),
            _BottomPanel(
              verdict: v,
              item: it,
              praise: _praise[(session.pos + session.correctFirstTry) % _praise.length],
              combo: session.combo,
              willReturn: widget.plan.kind != LessonKind.checkpoint && it.tries + 1 < LessonSession.maxTries,
              canCheck: _canCheck,
              onCheck: _check,
              onContinue: _continue,
            ),
          ]),
        ),
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({super.key, required this.letter, required this.text, required this.selected, required this.state, required this.onTap});
  final String letter;
  final String text;
  final bool selected;

  /// null : neutre ; true : bonne réponse ; false : choix faux.
  final bool? state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final n = context.nn;
    final color = state == true ? GameColors.ok : (state == false ? NColors.red : (selected ? NColors.red : n.line));
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color, width: selected || state != null ? 2 : 1.2),
          color: (state == true ? GameColors.ok : (selected || state == false ? NColors.red : Colors.transparent)).withValues(alpha: 0.08),
        ),
        child: Row(children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color)),
            child: Text(letter, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          const SizedBox(width: 12),
          Expanded(child: RichContent(text, style: const TextStyle(fontSize: 15))),
        ]),
      ),
    );
  }
}

class _BottomPanel extends StatefulWidget {
  const _BottomPanel({
    required this.verdict,
    required this.item,
    required this.praise,
    required this.combo,
    required this.willReturn,
    required this.canCheck,
    required this.onCheck,
    required this.onContinue,
  });
  final Verdict? verdict;
  final LessonItem item;
  final String praise;
  final int combo;
  final bool willReturn;
  final bool canCheck;
  final VoidCallback onCheck;
  final VoidCallback onContinue;

  @override
  State<_BottomPanel> createState() => _BottomPanelState();
}

class _BottomPanelState extends State<_BottomPanel> {
  bool showSteps = false;

  @override
  void didUpdateWidget(covariant _BottomPanel old) {
    super.didUpdateWidget(old);
    if (old.verdict == null && widget.verdict != null) showSteps = false;
  }

  @override
  Widget build(BuildContext context) {
    final n = context.nn;
    final v = widget.verdict;
    if (v == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
        child: FilledButton(
          key: const Key('lesson-check'),
          style: FilledButton.styleFrom(backgroundColor: NColors.red, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
          onPressed: widget.canCheck ? widget.onCheck : null,
          child: const Text('VÉRIFIER', style: TextStyle(letterSpacing: 1.2, fontWeight: FontWeight.w800)),
        ),
      );
    }
    final ok = v.correct;
    final color = ok ? GameColors.ok : NColors.red;
    final it = widget.item;
    final steps = ok ? const <String>[] : explain(it.question, it.inst);
    return Container(
      key: Key(ok ? 'feedback-ok' : 'feedback-ko'),
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), border: Border(top: BorderSide(color: color, width: 2))),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded, color: color, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Text(ok ? (widget.combo >= 5 ? '${widget.praise} ${widget.combo} d\'affilée !' : widget.praise) : 'Pas tout à fait',
                  style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 19)),
            ),
          ]),
          if (!ok) ...[
            const SizedBox(height: 8),
            Text('Réponse attendue :', style: TextStyle(color: n.mid, fontSize: 12.5)),
            RichContent(it.inst.render(formatExpected(it.question, it.inst.expected[it.question.id]!)),
                style: const TextStyle(fontFamily: kFontMono, fontSize: 16, fontWeight: FontWeight.w600)),
            if (v.hint != null) ...[
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.lightbulb_outline, size: 18, color: GameColors.flame),
                const SizedBox(width: 6),
                Expanded(child: Text(v.hint!, key: const Key('lesson-hint'), style: const TextStyle(fontSize: 13, height: 1.35))),
              ]),
            ] else if (v.message.isNotEmpty && !v.message.startsWith('Ce n\'est pas')) ...[
              const SizedBox(height: 6),
              Text(v.message, style: TextStyle(fontSize: 13, color: n.mid)),
            ],
            if (steps.isNotEmpty) ...[
              TextButton.icon(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft, padding: EdgeInsets.zero),
                onPressed: () => setState(() => showSteps = !showSteps),
                icon: Icon(showSteps ? Icons.expand_less : Icons.expand_more, size: 18),
                label: Text(showSteps ? 'Masquer le calcul' : 'Voir le calcul détaillé'),
              ),
              if (showSteps)
                for (final t in steps)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Math.tex(t,
                        textStyle: TextStyle(fontSize: 15, color: n.fg),
                        onErrorFallback: (e) => Text(t, style: TextStyle(fontFamily: kFontMono, fontSize: 12, color: n.mid))),
                  ),
            ],
            if (widget.willReturn)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Cette question reviendra à la fin de la leçon.', style: TextStyle(color: n.mid, fontSize: 12)),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('lesson-continue'),
            style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
            onPressed: widget.onContinue,
            child: const Text('CONTINUER', style: TextStyle(letterSpacing: 1.2, fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    );
  }
}

class _OutOfHearts extends StatelessWidget {
  const _OutOfHearts({required this.onQuit});
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final next = s.game.nextHeartIn(s.clock());
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.heart_broken_rounded, size: 84, color: NColors.red),
            const SizedBox(height: 16),
            const Text('Plus de vies', textAlign: TextAlign.center, style: TextStyle(fontFamily: kFontDot, fontWeight: FontWeight.w900, fontSize: 30)),
            const SizedBox(height: 10),
            Text(
              'La leçon s\'arrête ici. Une vie revient toutes les 30 minutes${next == null ? '' : ' (prochaine dans ${formatDurationShort(next)})'}. '
              'Un entraînement sur tes erreurs te rend une vie tout de suite.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.nn.mid, height: 1.4),
            ),
            const SizedBox(height: 28),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: NColors.red, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LessonScreen(plan: s.practicePlan(), title: 'Entraînement'))),
              child: const Text('S\'ENTRAÎNER'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: onQuit, child: const Text('Quitter')),
          ]),
        ),
      ),
    );
  }
}

/// Bilan de fin de leçon.
class LessonResultScreen extends StatelessWidget {
  const LessonResultScreen({super.key, required this.result, required this.session, required this.endedAt});
  final LessonResult result;
  final LessonSession session;
  final DateTime endedAt;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final n = context.nn;
    final g = s.game;
    final now = s.clock();
    final kind = session.plan.kind;
    final d = endedAt.difference(session.startedAt);
    final title = result.failed
        ? 'Test non réussi'
        : kind == LessonKind.checkpoint
            ? 'Unité débloquée !'
            : kind == LessonKind.practice
                ? 'Entraînement terminé !'
                : session.perfect
                    ? 'Leçon parfaite !'
                    : 'Leçon terminée !';
    final celebrate = !result.failed && (session.perfect || result.goalJustReached || result.achievements.isNotEmpty);
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          ListView(padding: const EdgeInsets.fromLTRB(20, 28, 20, 24), children: [
            Icon(
              result.failed ? Icons.heart_broken_rounded : (session.perfect ? Icons.star_rounded : Icons.emoji_events_rounded),
              size: 76,
              color: result.failed ? NColors.red : GameColors.gold,
            ),
            const SizedBox(height: 10),
            Text(title, key: const Key('result-title'), textAlign: TextAlign.center, style: const TextStyle(fontFamily: kFontDot, fontWeight: FontWeight.w900, fontSize: 30)),
            const SizedBox(height: 18),
            if (result.failed)
              Text(
                '${session.errors} erreurs pour ${session.plan.maxErrors} permises. Les notions de l\'unité restent accessibles une à une dans le chemin.',
                textAlign: TextAlign.center,
                style: TextStyle(color: n.mid, height: 1.4),
              )
            else
              Row(children: [
                _Stat(label: 'XP', value: '+${result.xp}', color: GameColors.gold),
                const SizedBox(width: 10),
                _Stat(label: 'Précision', value: '${(session.accuracy * 100).round()} %', color: GameColors.ok),
                const SizedBox(width: 10),
                _Stat(label: 'Temps', value: '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}', color: n.fg),
              ]),
            const SizedBox(height: 14),
            if (result.streakExtended)
              _Line(
                icon: Icons.local_fire_department_rounded,
                color: GameColors.flame,
                text: result.streak == 1 ? 'Série lancée : 1 jour !' : '${result.streak} jours de série !',
                sub: 'Reviens demain pour la prolonger.',
              ),
            if (!result.failed)
              AppCard(
                child: Row(children: [
                  DailyGoalRing(xp: g.todayXp(now), goal: g.dailyGoalXp, size: 58),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(result.goalJustReached ? 'Objectif du jour atteint !' : 'Objectif du jour',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      Text('${g.todayXp(now)} / ${g.dailyGoalXp} XP aujourd\'hui', style: TextStyle(color: n.mid, fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
            if (result.newLevel != null) ...[
              const SizedBox(height: 10),
              AppCard(
                child: Row(children: [
                  const Icon(Icons.workspace_premium_rounded, color: GameColors.gold, size: 30),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Niveau ${result.newLevel} atteint', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                  LevelDots(level: result.newLevel!),
                ]),
              ),
            ],
            if (result.heartsGained > 0) _Line(icon: Icons.favorite_rounded, color: NColors.red, text: '+${result.heartsGained} vie'),
            if (result.unitCompleted) _Line(icon: Icons.grid_view_rounded, color: GameColors.gold, text: 'Unité terminée : toutes ses notions sont au niveau 1'),
            if (result.unitUnlocked) _Line(icon: Icons.lock_open_rounded, color: GameColors.ok, text: 'Toutes les notions de l\'unité sont ouvertes'),
            if (result.achievements.isNotEmpty) ...[
              const SectionLabel('Nouveaux succès'),
              for (final a in result.achievements)
                Padding(padding: const EdgeInsets.only(bottom: 8), child: AchievementTile(achievement: a, unlockedOn: g.unlocked[a.id])),
            ],
            if (session.missed.isNotEmpty) ...[
              const SectionLabel('À retenir'),
              for (final m in session.missed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      RichContent(m.inst.render(m.question.prompt), style: const TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 4),
                      RichContent('→ ${m.inst.render(formatExpected(m.question, m.inst.expected[m.question.id]!))}',
                          style: const TextStyle(fontFamily: kFontMono, fontSize: 13, color: GameColors.ok)),
                    ]),
                  ),
                ),
              Text('Ces questions sont ajoutées à ton entraînement.', style: TextStyle(color: n.mid, fontSize: 12.5)),
            ],
          ]),
          if (celebrate) const Positioned.fill(child: Confetti()),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: FilledButton(
            key: const Key('result-continue'),
            style: FilledButton.styleFrom(backgroundColor: NColors.red, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('CONTINUER', style: TextStyle(letterSpacing: 1.2, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: color, width: 1.6)),
          child: Column(children: [
            Text(label.toUpperCase(), style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontFamily: kFontDot, fontWeight: FontWeight.w900, fontSize: 22)),
          ]),
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text, this.sub});
  final IconData icon;
  final Color color;
  final String text;
  final String? sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          child: Row(children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (sub != null) Text(sub!, style: TextStyle(color: context.nn.mid, fontSize: 12.5)),
              ]),
            ),
          ]),
        ),
      );
}
