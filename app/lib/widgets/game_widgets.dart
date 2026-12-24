import 'dart:math' as math;

import 'package:coach_core/coach_core.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// Couleurs du jeu (en plus de la palette Nothing).
class GameColors {
  static const flame = Color(0xFFFF9500);
  static const ok = Color(0xFF2FBF71);
  static const gold = Color(0xFFFFC233);
  static const ice = Color(0xFF5AC8FA);
}

IconData achievementIcon(String name) => switch (name) {
      'flag' => Icons.flag_rounded,
      'flame' => Icons.local_fire_department_rounded,
      'bolt' => Icons.bolt_rounded,
      'star' => Icons.star_rounded,
      'combo' => Icons.trending_up_rounded,
      'crown' => Icons.workspace_premium_rounded,
      'unit' => Icons.grid_view_rounded,
      'refresh' => Icons.replay_rounded,
      'school' => Icons.school_rounded,
      'sun' => Icons.wb_sunny_rounded,
      'moon' => Icons.nightlight_round,
      _ => Icons.emoji_events_rounded,
    };

String formatDurationShort(Duration d) {
  if (d.inHours > 0) return '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  return '${d.inMinutes} min';
}

/// Pastille compacte : icône + nombre.
class StatChip extends StatelessWidget {
  const StatChip({super.key, required this.icon, required this.value, required this.color, this.tooltip, this.onTap});
  final IconData icon;
  final String value;
  final Color color;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final chip = InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 4),
          Text(value, style: TextStyle(fontFamily: kFontDot, fontWeight: FontWeight.w900, fontSize: 18, color: color)),
        ]),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip!, child: chip);
  }
}

/// Barre d'état du jeu : série, XP du jour / objectif, vies.
class GameStatusBar extends StatelessWidget {
  const GameStatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final n = context.nn;
    final now = s.clock();
    final g = s.game;
    final streak = g.currentStreak(now);
    final active = g.activeToday(now);
    return Row(children: [
      StatChip(
        key: const Key('streak-chip'),
        icon: Icons.local_fire_department_rounded,
        value: '$streak',
        color: active ? GameColors.flame : n.mid,
        tooltip: active ? 'Série de $streak jour(s) : bravo pour aujourd\'hui' : 'Fais une leçon aujourd\'hui pour garder ta série',
        onTap: () => _showStreak(context),
      ),
      if (g.freezes > 0) StatChip(icon: Icons.ac_unit_rounded, value: '${g.freezes}', color: GameColors.ice, tooltip: 'Gels de série : un jour manqué pardonné'),
      StatChip(
        icon: Icons.bolt_rounded,
        value: '${g.todayXp(now)}/${g.dailyGoalXp}',
        color: g.goalReached(now) ? GameColors.gold : n.fg,
        tooltip: 'XP du jour / objectif',
      ),
      const Spacer(),
      if (g.heartsEnabled)
        StatChip(
          key: const Key('hearts-chip'),
          icon: Icons.favorite_rounded,
          value: '${s.hearts}',
          color: s.hearts > 0 ? NColors.red : n.mid,
          tooltip: s.hearts >= GameRules.maxHearts
              ? 'Vies au maximum'
              : 'Prochaine vie dans ${formatDurationShort(g.nextHeartIn(now) ?? Duration.zero)} — ou fais un entraînement',
        ),
    ]);
  }

  void _showStreak(BuildContext context) {
    final s = AppScope.of(context);
    final g = s.game;
    final now = s.clock();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.local_fire_department_rounded, color: g.activeToday(now) ? GameColors.flame : context.nn.mid, size: 40),
            const SizedBox(width: 10),
            Text('${g.currentStreak(now)} jour(s) de série',
                style: const TextStyle(fontFamily: kFontDot, fontWeight: FontWeight.w900, fontSize: 24)),
          ]),
          const SizedBox(height: 10),
          Text(
            g.activeToday(now)
                ? 'Leçon du jour faite. Reviens demain pour prolonger ta série.'
                : 'Termine une leçon ou un entraînement aujourd\'hui pour prolonger ta série.',
            style: TextStyle(color: context.nn.mid, height: 1.4),
          ),
          const SizedBox(height: 14),
          WeekChart(values: g.week(now), goal: g.dailyGoalXp, today: now),
          const SizedBox(height: 12),
          Text('Record : ${g.bestStreak} jour(s) · gels disponibles : ${g.freezes}/${GameRules.maxFreezes} (1 gagné tous les 7 jours de série)',
              style: TextStyle(color: context.nn.mid, fontSize: 12.5)),
        ]),
      ),
    );
  }
}

/// XP des 7 derniers jours (barres), objectif en pointillé.
class WeekChart extends StatelessWidget {
  const WeekChart({super.key, required this.values, required this.goal, required this.today, this.height = 110});
  final List<int> values;
  final int goal;
  final DateTime today;
  final double height;

  static const _days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    final n = context.nn;
    final maxV = math.max(goal, values.fold<int>(0, (a, b) => math.max(a, b))).toDouble();
    return SizedBox(
      height: height,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (values[i] > 0) Text('${values[i]}', style: TextStyle(fontSize: 10.5, color: n.mid, fontFamily: kFontMono)),
              const SizedBox(height: 2),
              Container(
                height: maxV == 0 ? 2 : math.max(2, (height - 34) * values[i] / maxV),
                margin: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: values[i] >= goal && goal > 0 ? GameColors.gold : (i == 6 ? NColors.red : n.fg.withValues(alpha: 0.55)),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 4),
              Text(_days[today.subtract(Duration(days: 6 - i)).weekday - 1],
                  style: TextStyle(fontSize: 11.5, fontWeight: i == 6 ? FontWeight.w700 : FontWeight.w400, color: i == 6 ? n.fg : n.mid)),
            ]),
          ),
      ]),
    );
  }
}

/// Anneau de l'objectif du jour.
class DailyGoalRing extends StatelessWidget {
  const DailyGoalRing({super.key, required this.xp, required this.goal, this.size = 78});
  final int xp;
  final int goal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final n = context.nn;
    final v = goal == 0 ? 1.0 : (xp / goal).clamp(0, 1).toDouble();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            value: v,
            strokeWidth: 7,
            backgroundColor: n.line,
            color: v >= 1 ? GameColors.gold : NColors.red,
            strokeCap: StrokeCap.round,
          ),
        ),
        Icon(v >= 1 ? Icons.emoji_events_rounded : Icons.bolt_rounded, color: v >= 1 ? GameColors.gold : n.fg, size: size * 0.38),
      ]),
    );
  }
}

/// Niveau d'une notion : 5 crans.
class LevelDots extends StatelessWidget {
  const LevelDots({super.key, required this.level, this.size = 9});
  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final n = context.nn;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < GameRules.maxLevel; i++)
        Container(
          width: size,
          height: size,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < level ? GameColors.gold : Colors.transparent,
            border: Border.all(color: i < level ? GameColors.gold : n.line, width: 1.4),
          ),
        ),
    ]);
  }
}

/// Tuile de succès (obtenu ou à débloquer).
class AchievementTile extends StatelessWidget {
  const AchievementTile({super.key, required this.achievement, required this.unlockedOn});
  final Achievement achievement;
  final String? unlockedOn;

  @override
  Widget build(BuildContext context) {
    final n = context.nn;
    final ok = unlockedOn != null;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ok ? GameColors.gold.withValues(alpha: 0.7) : n.line),
        color: ok ? GameColors.gold.withValues(alpha: 0.08) : null,
      ),
      child: Row(children: [
        Icon(ok ? achievementIcon(achievement.icon) : Icons.lock_outline_rounded, color: ok ? GameColors.gold : n.mid, size: 26),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(achievement.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: ok ? n.fg : n.mid)),
            Text(achievement.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: n.mid)),
          ]),
        ),
      ]),
    );
  }
}

/// Pluie de confettis (une fois), pour une leçon parfaite ou un objectif atteint.
class Confetti extends StatefulWidget {
  const Confetti({super.key, this.count = 60});
  final int count;

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();
  late final List<_Bit> bits;

  @override
  void initState() {
    super.initState();
    final r = math.Random(7);
    const colors = [NColors.red, GameColors.gold, GameColors.ok, GameColors.ice, GameColors.flame];
    bits = [
      for (var i = 0; i < widget.count; i++)
        _Bit(r.nextDouble(), -0.1 - r.nextDouble() * 0.4, (r.nextDouble() - 0.5) * 0.3, 0.6 + r.nextDouble() * 0.8, colors[i % colors.length], r.nextDouble() * math.pi),
    ];
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(animation: c, builder: (context, child) => CustomPaint(painter: _ConfettiPainter(bits, c.value), size: Size.infinite)),
      );
}

class _Bit {
  _Bit(this.x, this.y, this.vx, this.vy, this.color, this.angle);
  final double x, y, vx, vy, angle;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.bits, this.t);
  final List<_Bit> bits;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final p = Paint();
    for (final b in bits) {
      final x = (b.x + b.vx * t) * size.width;
      final y = (b.y + b.vy * t * 1.4) * size.height;
      p.color = b.color.withValues(alpha: (1 - t).clamp(0, 1).toDouble());
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(b.angle + t * 8);
      canvas.drawRect(const Rect.fromLTWH(-4, -2, 8, 4), p);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
