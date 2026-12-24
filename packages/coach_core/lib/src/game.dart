import 'dart:math' as math;

/// Jour local au format AAAA-MM-JJ.
String dayKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

DateTime _dayOf(String key) {
  final p = key.split('-');
  return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// Nombre de jours calendaires entre deux jours (b − a), sans piège d'heure d'été.
int daysBetween(String a, String b) => _dayOf(b).difference(_dayOf(a)).inDays;

/// Objectif quotidien d'XP.
enum DailyGoal {
  detente(10, 'Détente', '1 leçon par jour'),
  normal(20, 'Normal', '2 leçons par jour'),
  serieux(30, 'Sérieux', '3 leçons par jour'),
  intense(50, 'Intense', '5 leçons par jour');

  const DailyGoal(this.xp, this.label, this.hint);
  final int xp;
  final String label;
  final String hint;

  static DailyGoal byXp(int xp) => DailyGoal.values.firstWhere((g) => g.xp == xp, orElse: () => DailyGoal.normal);
}

/// Règles de jeu.
class GameRules {
  static const maxHearts = 5;
  static const heartRegen = Duration(minutes: 30);
  static const maxLevel = 5;
  static const maxFreezes = 2;
  static const lessonXp = 10;
  static const perCorrectXp = 1;
  static const perfectXp = 5;
  static const practiceXp = 10;
  static const checkpointXp = 20;
  static const maxMistakes = 100;
}

/// Une question manquée, à retravailler en entraînement.
class Mistake {
  Mistake(this.exerciseId, this.questionId, this.seed, this.day);
  final String exerciseId;
  final String questionId;
  final int seed;
  final String day;

  String get key => '$exerciseId/$questionId';

  Map<String, dynamic> toJson() => {'e': exerciseId, 'q': questionId, 's': seed, 'd': day};
  factory Mistake.fromJson(Map<String, dynamic> j) => Mistake(j['e'] as String, j['q'] as String, j['s'] as int, j['d'] as String);
}

/// Succès à débloquer.
class Achievement {
  const Achievement(this.id, this.title, this.description, this.icon);
  final String id;
  final String title;
  final String description;

  /// Nom d'icône Material (résolu côté application).
  final String icon;
}

const achievements = <Achievement>[
  Achievement('premiere_lecon', 'Premier pas', 'Terminer une première leçon', 'flag'),
  Achievement('serie_3', 'Ça chauffe', 'Série de 3 jours', 'flame'),
  Achievement('serie_7', 'Une semaine sous tension', 'Série de 7 jours', 'flame'),
  Achievement('serie_30', 'Régime permanent', 'Série de 30 jours', 'flame'),
  Achievement('serie_100', 'Centrale nucléaire', 'Série de 100 jours', 'flame'),
  Achievement('xp_100', 'Étincelle', 'Gagner 100 XP', 'bolt'),
  Achievement('xp_1000', 'Haute tension', 'Gagner 1 000 XP', 'bolt'),
  Achievement('xp_5000', 'Très haute tension', 'Gagner 5 000 XP', 'bolt'),
  Achievement('parfait_10', 'Sans court-circuit', '10 leçons parfaites', 'star'),
  Achievement('combo_10', 'Courant continu', '10 bonnes réponses d\'affilée', 'combo'),
  Achievement('niveau_max', 'Légende', 'Une notion au niveau 5', 'crown'),
  Achievement('unite', 'Unité maîtrisée', 'Toutes les notions d\'une unité au niveau 1', 'unit'),
  Achievement('erreurs_10', 'Rien ne se perd', 'Corriger 10 erreurs en entraînement', 'refresh'),
  Achievement('examen_15', 'Prêt pour l\'épreuve', 'Obtenir 15/20 à un examen blanc', 'school'),
  Achievement('leve_tot', 'Lève-tôt', 'Terminer une leçon avant 8 h', 'sun'),
  Achievement('noctambule', 'Service de nuit', 'Terminer une leçon après 22 h', 'moon'),
];

/// État de jeu façon Duolingo : XP, série, vies, niveaux par notion, succès.
class GameState {
  GameState();

  int totalXp = 0;

  /// XP gagnée par jour (AAAA-MM-JJ).
  final Map<String, int> xpByDay = {};

  int streak = 0;
  int bestStreak = 0;
  String? lastActiveDay;

  /// Gels de série : un jour manqué est pardonné (1 gagné tous les 7 jours de série).
  int freezes = 0;
  int freezesUsed = 0;

  int hearts = GameRules.maxHearts;
  DateTime? heartsAt;

  /// Niveau (0 à 5) atteint par notion.
  final Map<String, int> levels = {};

  /// Unités débloquées par un test de passage (clé d'unité).
  final Set<String> unlockedUnits = {};

  /// Succès obtenus : id → jour.
  final Map<String, String> unlocked = {};

  int lessonsDone = 0;
  int perfectLessons = 0;
  int bestCombo = 0;
  int mistakesFixed = 0;

  final List<Mistake> mistakes = [];

  int dailyGoalXp = DailyGoal.normal.xp;
  bool heartsEnabled = true;

  // ---------- XP ----------

  int xpOn(String day) => xpByDay[day] ?? 0;
  int todayXp(DateTime now) => xpOn(dayKey(now));
  bool goalReached(DateTime now) => todayXp(now) >= dailyGoalXp;

  /// XP des 7 derniers jours, du plus ancien à aujourd'hui.
  List<int> week(DateTime now) => [for (var i = 6; i >= 0; i--) xpOn(dayKey(now.subtract(Duration(days: i))))];

  int weekTotal(DateTime now) => week(now).fold(0, (a, b) => a + b);

  /// XP de la semaine précédente (jours −13 à −7) : l'adversaire du défi hebdomadaire.
  int previousWeekTotal(DateTime now) {
    var s = 0;
    for (var i = 13; i >= 7; i--) {
      s += xpOn(dayKey(now.subtract(Duration(days: i))));
    }
    return s;
  }

  void addXp(int xp, DateTime now) {
    if (xp <= 0) return;
    totalXp += xp;
    final d = dayKey(now);
    xpByDay[d] = xpOn(d) + xp;
    // on garde un peu plus d'un an d'historique
    if (xpByDay.length > 400) {
      final keys = xpByDay.keys.toList()..sort();
      for (final k in keys.take(xpByDay.length - 400)) {
        xpByDay.remove(k);
      }
    }
  }

  // ---------- Série ----------

  /// Met la série à jour au jour [now] : utilise les gels pour les jours
  /// manqués, sinon remet la série à zéro. Renvoie le nombre de gels utilisés.
  int refresh(DateTime now) {
    final last = lastActiveDay;
    if (last == null || streak == 0) return 0;
    final gap = daysBetween(last, dayKey(now));
    if (gap <= 1) return 0;
    final missed = gap - 1;
    if (freezes >= missed) {
      freezes -= missed;
      freezesUsed += missed;
      // la série continue : on fait comme si hier avait été joué
      lastActiveDay = dayKey(now.subtract(const Duration(days: 1)));
      return missed;
    }
    streak = 0;
    return 0;
  }

  /// Série visible : 0 si elle est déjà perdue.
  int currentStreak(DateTime now) {
    final last = lastActiveDay;
    if (last == null) return 0;
    final gap = daysBetween(last, dayKey(now));
    if (gap <= 1) return streak;
    return freezes >= gap - 1 ? streak : 0;
  }

  bool activeToday(DateTime now) => lastActiveDay == dayKey(now);

  /// Une leçon (ou un entraînement) a été terminée : prolonge la série.
  /// Renvoie vrai si la série a progressé aujourd'hui.
  bool markActive(DateTime now) {
    refresh(now);
    final today = dayKey(now);
    if (lastActiveDay == today) return false;
    final yesterday = dayKey(now.subtract(const Duration(days: 1)));
    streak = lastActiveDay == yesterday ? streak + 1 : 1;
    lastActiveDay = today;
    bestStreak = math.max(bestStreak, streak);
    if (streak % 7 == 0 && freezes < GameRules.maxFreezes) freezes++;
    return true;
  }

  // ---------- Vies ----------

  /// Vies disponibles, régénération comprise (1 toutes les 30 min).
  int currentHearts(DateTime now) {
    if (!heartsEnabled) return GameRules.maxHearts;
    if (hearts >= GameRules.maxHearts || heartsAt == null) return math.min(hearts, GameRules.maxHearts);
    final gained = now.difference(heartsAt!).inMinutes ~/ GameRules.heartRegen.inMinutes;
    return math.min(GameRules.maxHearts, hearts + math.max(0, gained));
  }

  /// Délai avant la prochaine vie (null si toutes sont là).
  Duration? nextHeartIn(DateTime now) {
    final h = currentHearts(now);
    if (h >= GameRules.maxHearts || heartsAt == null) return null;
    final elapsed = now.difference(heartsAt!).inMinutes % GameRules.heartRegen.inMinutes;
    return Duration(minutes: GameRules.heartRegen.inMinutes - elapsed);
  }

  void _settleHearts(DateTime now) {
    final h = currentHearts(now);
    if (heartsAt != null && h > hearts) {
      final gained = h - hearts;
      heartsAt = heartsAt!.add(GameRules.heartRegen * gained);
    }
    hearts = h;
    if (hearts >= GameRules.maxHearts) heartsAt = null;
  }

  void loseHeart(DateTime now) {
    if (!heartsEnabled) return;
    _settleHearts(now);
    if (hearts <= 0) return;
    if (hearts == GameRules.maxHearts) heartsAt = now;
    hearts--;
  }

  void gainHeart(DateTime now, [int n = 1]) {
    _settleHearts(now);
    hearts = math.min(GameRules.maxHearts, hearts + n);
    if (hearts >= GameRules.maxHearts) heartsAt = null;
  }

  // ---------- Niveaux ----------

  int levelOf(String notionId) => levels[notionId] ?? 0;

  void levelUp(String notionId) => levels[notionId] = math.min(GameRules.maxLevel, levelOf(notionId) + 1);

  // ---------- Erreurs ----------

  void addMistake(String exerciseId, String questionId, int seed, DateTime now) {
    mistakes.removeWhere((m) => m.exerciseId == exerciseId && m.questionId == questionId);
    mistakes.insert(0, Mistake(exerciseId, questionId, seed, dayKey(now)));
    if (mistakes.length > GameRules.maxMistakes) mistakes.removeRange(GameRules.maxMistakes, mistakes.length);
  }

  bool fixMistake(String exerciseId, String questionId) {
    final before = mistakes.length;
    mistakes.removeWhere((m) => m.exerciseId == exerciseId && m.questionId == questionId);
    final fixed = mistakes.length < before;
    if (fixed) mistakesFixed++;
    return fixed;
  }

  // ---------- Succès ----------

  /// Débloque les succès atteints ; renvoie les nouveaux.
  List<Achievement> checkAchievements(DateTime now, {double? bestExam, bool unitDone = false, bool lessonJustDone = false}) {
    final got = <Achievement>[];
    void unlock(String id, bool cond) {
      if (cond && !unlocked.containsKey(id)) {
        unlocked[id] = dayKey(now);
        got.add(achievements.firstWhere((a) => a.id == id));
      }
    }

    unlock('premiere_lecon', lessonsDone >= 1);
    unlock('serie_3', bestStreak >= 3);
    unlock('serie_7', bestStreak >= 7);
    unlock('serie_30', bestStreak >= 30);
    unlock('serie_100', bestStreak >= 100);
    unlock('xp_100', totalXp >= 100);
    unlock('xp_1000', totalXp >= 1000);
    unlock('xp_5000', totalXp >= 5000);
    unlock('parfait_10', perfectLessons >= 10);
    unlock('combo_10', bestCombo >= 10);
    unlock('niveau_max', levels.values.any((l) => l >= GameRules.maxLevel));
    unlock('unite', unitDone);
    unlock('erreurs_10', mistakesFixed >= 10);
    unlock('examen_15', (bestExam ?? 0) >= 15);
    unlock('leve_tot', lessonJustDone && now.hour < 8);
    unlock('noctambule', lessonJustDone && now.hour >= 22);
    return got;
  }

  // ---------- Sérialisation ----------

  Map<String, dynamic> toJson() => {
        'xp': totalXp,
        'xpByDay': xpByDay,
        'streak': streak,
        'bestStreak': bestStreak,
        'last': lastActiveDay,
        'freezes': freezes,
        'freezesUsed': freezesUsed,
        'hearts': hearts,
        'heartsAt': heartsAt?.toIso8601String(),
        'levels': levels,
        'units': unlockedUnits.toList(),
        'achievements': unlocked,
        'lessons': lessonsDone,
        'perfect': perfectLessons,
        'bestCombo': bestCombo,
        'fixed': mistakesFixed,
        'mistakes': [for (final m in mistakes) m.toJson()],
        'goal': dailyGoalXp,
        'heartsOn': heartsEnabled,
      };

  factory GameState.fromJson(Map<String, dynamic> j) {
    final g = GameState();
    g.totalXp = (j['xp'] ?? 0) as int;
    (j['xpByDay'] as Map<String, dynamic>? ?? const {}).forEach((k, v) => g.xpByDay[k] = v as int);
    g.streak = (j['streak'] ?? 0) as int;
    g.bestStreak = (j['bestStreak'] ?? 0) as int;
    g.lastActiveDay = j['last'] as String?;
    g.freezes = (j['freezes'] ?? 0) as int;
    g.freezesUsed = (j['freezesUsed'] ?? 0) as int;
    g.hearts = (j['hearts'] ?? GameRules.maxHearts) as int;
    g.heartsAt = DateTime.tryParse(j['heartsAt'] as String? ?? '');
    (j['levels'] as Map<String, dynamic>? ?? const {}).forEach((k, v) => g.levels[k] = v as int);
    g.unlockedUnits.addAll([for (final u in (j['units'] as List? ?? const [])) u as String]);
    (j['achievements'] as Map<String, dynamic>? ?? const {}).forEach((k, v) => g.unlocked[k] = v as String);
    g.lessonsDone = (j['lessons'] ?? 0) as int;
    g.perfectLessons = (j['perfect'] ?? 0) as int;
    g.bestCombo = (j['bestCombo'] ?? 0) as int;
    g.mistakesFixed = (j['fixed'] ?? 0) as int;
    g.mistakes.addAll([for (final m in (j['mistakes'] as List? ?? const [])) Mistake.fromJson(m as Map<String, dynamic>)]);
    g.dailyGoalXp = (j['goal'] ?? DailyGoal.normal.xp) as int;
    g.heartsEnabled = (j['heartsOn'] ?? true) as bool;
    return g;
  }
}
