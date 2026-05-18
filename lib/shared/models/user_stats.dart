
import 'quest.dart';
import 'focus_session.dart';
import 'skill.dart';
import 'user_event.dart';
import 'habit.dart';
import 'habit_intent.dart';
import 'focus_event.dart';
import 'workout.dart';
import 'principle.dart';
import 'principle_event.dart';
import 'wellbeing_state.dart';
import 'finance.dart';

class _Unset {
  const _Unset();
}

const _unset = _Unset();

class AiInboxMessage {
  final String id;
  final String text;
  final int createdAtMs;
  final bool read;

  const AiInboxMessage({
    required this.id,
    required this.text,
    required this.createdAtMs,
    required this.read,
  });

  factory AiInboxMessage.fromJson(Map<String, dynamic> json) {
    return AiInboxMessage(
      id: (json['id'] ?? '') as String,
      text: (json['text'] ?? '') as String,
      createdAtMs: (json['createdAtMs'] ?? 0) as int,
      read: (json['read'] ?? false) as bool,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'createdAtMs': createdAtMs,
      'read': read,
    };
  }

  AiInboxMessage copyWith({
    String? id,
    String? text,
    int? createdAtMs,
    bool? read,
  }) {
    return AiInboxMessage(
      id: id ?? this.id,
      text: text ?? this.text,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      read: read ?? this.read,
    );
  }
}

class Reward {
  final int xp;
  final int gold;

  const Reward({
    required this.xp,
    required this.gold,
  });

  static const Reward none = Reward(xp: 0, gold: 0);

  factory Reward.fromJson(Map<String, dynamic> json) {
    final rawXp = json['xp'];
    final rawGold = json['gold'];
    return Reward(
      xp: (rawXp is num ? rawXp.toInt() : 0).clamp(0, 1 << 30),
      gold: (rawGold is num ? rawGold.toInt() : 0).clamp(0, 1 << 30),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'xp': xp,
      'gold': gold,
    };
  }
}

class NoteEntry {
  final String id;
  final String title;
  final String body;
  final int createdAtMs;
  final int updatedAtMs;

  const NoteEntry({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  factory NoteEntry.fromJson(Map<String, dynamic> json) {
    return NoteEntry(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      body: (json['body'] ?? '') as String,
      createdAtMs: (json['createdAtMs'] ?? 0) as int,
      updatedAtMs: (json['updatedAtMs'] ?? json['createdAtMs'] ?? 0) as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'createdAtMs': createdAtMs,
      'updatedAtMs': updatedAtMs,
    };
  }

  NoteEntry copyWith({
    String? title,
    String? body,
    int? updatedAtMs,
  }) {
    return NoteEntry(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

class DiaryEntry {
  final String id;
  /// ISO date string: yyyy-mm-dd
  final String date;
  final String body;
  final int createdAtMs;
  final int updatedAtMs;

  const DiaryEntry({
    required this.id,
    required this.date,
    required this.body,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    return DiaryEntry(
      id: (json['id'] ?? '') as String,
      date: (json['date'] ?? '') as String,
      body: (json['body'] ?? '') as String,
      createdAtMs: (json['createdAtMs'] ?? 0) as int,
      updatedAtMs: (json['updatedAtMs'] ?? json['createdAtMs'] ?? 0) as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date,
      'body': body,
      'createdAtMs': createdAtMs,
      'updatedAtMs': updatedAtMs,
    };
  }

  DiaryEntry copyWith({
    String? date,
    String? body,
    int? updatedAtMs,
  }) {
    return DiaryEntry(
      id: id,
      date: date ?? this.date,
      body: body ?? this.body,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

class CustomAchievement {
  final String id;
  final String title;
  final String description;
  final Reward reward;
  final int createdAtMs;
  final int? completedAtMs;
  final int? rewardClaimedAtMs;

  const CustomAchievement({
    required this.id,
    required this.title,
    required this.description,
    required this.reward,
    required this.createdAtMs,
    required this.completedAtMs,
    required this.rewardClaimedAtMs,
  });

  bool get isCompleted => completedAtMs != null;
  bool get isRewardClaimed => rewardClaimedAtMs != null;

  factory CustomAchievement.fromJson(Map<String, dynamic> json) {
    return CustomAchievement(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      reward: json['reward'] != null
          ? Reward.fromJson(Map<String, dynamic>.from(json['reward'] as Map))
          : Reward.none,
      createdAtMs: (json['createdAtMs'] ?? 0) as int,
      completedAtMs: json['completedAtMs'] as int?,
      rewardClaimedAtMs: json['rewardClaimedAtMs'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'reward': reward.toJson(),
      'createdAtMs': createdAtMs,
      'completedAtMs': completedAtMs,
      'rewardClaimedAtMs': rewardClaimedAtMs,
    };
  }

  CustomAchievement copyWith({
    String? title,
    String? description,
    Reward? reward,
    int? completedAtMs,
    int? rewardClaimedAtMs,
  }) {
    return CustomAchievement(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      reward: reward ?? this.reward,
      createdAtMs: createdAtMs,
      completedAtMs: completedAtMs ?? this.completedAtMs,
      rewardClaimedAtMs: rewardClaimedAtMs ?? this.rewardClaimedAtMs,
    );
  }
}

class UiSettings {
  final bool fullscreen;
  /// When enabled, the app disables non-essential motion/animations.
  ///
  /// This is applied by overriding MediaQuery.disableAnimations at the app shell.
  final bool reduceMotion;

  /// When enabled, the app increases contrast for key UI surfaces.
  ///
  /// This is applied by overriding MediaQuery.highContrast at the app shell and
  /// by letting core shared widgets adjust borders/glows accordingly.
  final bool highContrast;

  /// When enabled, key actions (start/pause/complete) trigger haptic feedback
  /// on supported devices.
  final bool hapticsEnabled;

  /// Dev-only: shows performance diagnostics overlay.
  ///
  /// In debug builds this enables Flutter's built-in performance overlay (FPS)
  /// and an additional small rebuild counter HUD.
  ///
  /// Ignored in release/profile builds.
  final bool devPerfOverlay;

  /// Global UI density preference.
  ///
  /// Values:
  /// - comfortable: default spacing
  /// - compact: tighter spacing for desktop/large screens
  final String density;

  /// Adds a subtle static noise/grain overlay to the entire app.
  ///
  /// Keep this extremely low alpha to avoid looking “dirty”.
  final bool noiseOverlay;
  /// Desktop/web navigation style preference.
  ///
  /// Values:
  /// - auto: sidebar on wide desktop/web, bottom nav otherwise
  /// - sidebar: always sidebar on desktop/web (when wide enough)
  /// - bottom: always bottom navigation
  final String desktopNav;
  /// Optional selected font family for the app theme. When null, the app
  /// falls back to the bundled default (Inter).
  final String? fontFamily;

  const UiSettings({
    required this.fullscreen,
    this.reduceMotion = false,
    this.highContrast = false,
    this.hapticsEnabled = false,
    this.devPerfOverlay = false,
    this.density = 'comfortable',
    this.noiseOverlay = false,
    this.desktopNav = 'auto',
    this.fontFamily,
  });

  static const UiSettings defaults = UiSettings(
    fullscreen: false,
    reduceMotion: false,
    highContrast: false,
    hapticsEnabled: false,
    devPerfOverlay: false,
    density: 'comfortable',
    noiseOverlay: false,
  );

  static String _sanitizeDensity(dynamic raw) {
    final v = (raw is String ? raw : '').trim().toLowerCase();
    switch (v) {
      case 'comfortable':
      case 'compact':
        return v;
    }
    return 'comfortable';
  }

  static String _sanitizeDesktopNav(dynamic raw) {
    final v = (raw is String ? raw : '').trim().toLowerCase();
    switch (v) {
      case 'auto':
      case 'sidebar':
      case 'bottom':
        return v;
    }
    return 'auto';
  }

  factory UiSettings.fromJson(Map<String, dynamic> json) {
    return UiSettings(
      fullscreen: json['fullscreen'] ?? false,
      reduceMotion: json['reduceMotion'] ?? false,
      highContrast: json['highContrast'] ?? false,
      hapticsEnabled: json['hapticsEnabled'] ?? false,
      devPerfOverlay: json['devPerfOverlay'] ?? false,
      density: _sanitizeDensity(json['density']),
      noiseOverlay: json['noiseOverlay'] ?? false,
      desktopNav: _sanitizeDesktopNav(json['desktopNav']),
      fontFamily: (json['fontFamily'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'fullscreen': fullscreen,
      'reduceMotion': reduceMotion,
      'highContrast': highContrast,
      'hapticsEnabled': hapticsEnabled,
      'devPerfOverlay': devPerfOverlay,
      'density': density,
      'noiseOverlay': noiseOverlay,
      'desktopNav': desktopNav,
      'fontFamily': fontFamily,
    };
  }

  UiSettings copyWith({
    bool? fullscreen,
    bool? reduceMotion,
    bool? highContrast,
    bool? hapticsEnabled,
    bool? devPerfOverlay,
    String? density,
    bool? noiseOverlay,
    String? desktopNav,
    String? fontFamily,
  }) {
    return UiSettings(
      fullscreen: fullscreen ?? this.fullscreen,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      highContrast: highContrast ?? this.highContrast,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      devPerfOverlay: devPerfOverlay ?? this.devPerfOverlay,
      density: density ?? this.density,
      noiseOverlay: noiseOverlay ?? this.noiseOverlay,
      desktopNav: desktopNav ?? this.desktopNav,
      fontFamily: fontFamily ?? this.fontFamily,
    );
  }
}

class DistractionControlSettings {
  /// Master toggle.
  final bool enabled;
  /// When focus is active, cancel notifications from these packages.
  final bool blockNotificationsDuringFocus;
  /// Android package names.
  final List<String> blockedNotificationPackages;

  /// When focus is active, attempt to block/redirect non-allowed apps.
  /// Android-only (requires special permissions).
  final bool blockAppsDuringFocus;
  /// Android package names.
  final List<String> allowedAppPackages;

  const DistractionControlSettings({
    required this.enabled,
    required this.blockNotificationsDuringFocus,
    required this.blockedNotificationPackages,
    required this.blockAppsDuringFocus,
    required this.allowedAppPackages,
  });

  static const DistractionControlSettings defaults = DistractionControlSettings(
    enabled: false,
    blockNotificationsDuringFocus: true,
    blockedNotificationPackages: <String>[],
    blockAppsDuringFocus: false,
    allowedAppPackages: <String>[],
  );

  factory DistractionControlSettings.fromJson(Map<String, dynamic> json) {
    final blocked = (json['blockedNotificationPackages'] as List?)
            ?.whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList() ??
        <String>[];
    blocked.sort();

    final allowed = (json['allowedAppPackages'] as List?)
            ?.whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList() ??
        <String>[];
    allowed.sort();

    return DistractionControlSettings(
      enabled: json['enabled'] ?? false,
      blockNotificationsDuringFocus: json['blockNotificationsDuringFocus'] ?? true,
      blockedNotificationPackages: blocked,
      blockAppsDuringFocus: json['blockAppsDuringFocus'] ?? false,
      allowedAppPackages: allowed,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      'blockNotificationsDuringFocus': blockNotificationsDuringFocus,
      'blockedNotificationPackages': blockedNotificationPackages,
      'blockAppsDuringFocus': blockAppsDuringFocus,
      'allowedAppPackages': allowedAppPackages,
    };
  }

  DistractionControlSettings copyWith({
    bool? enabled,
    bool? blockNotificationsDuringFocus,
    List<String>? blockedNotificationPackages,
    bool? blockAppsDuringFocus,
    List<String>? allowedAppPackages,
  }) {
    return DistractionControlSettings(
      enabled: enabled ?? this.enabled,
      blockNotificationsDuringFocus: blockNotificationsDuringFocus ?? this.blockNotificationsDuringFocus,
      blockedNotificationPackages: blockedNotificationPackages ?? this.blockedNotificationPackages,
      blockAppsDuringFocus: blockAppsDuringFocus ?? this.blockAppsDuringFocus,
      allowedAppPackages: allowedAppPackages ?? this.allowedAppPackages,
    );
  }
}

class UserStats {
  final String name;
  final int level;
  final int exp;
  final int expToNextLevel;
  final String? job;
  final String? title;
  final List<String> unlockedJobs;
  final List<String> unlockedTitles;
  final int? nextJobTitleGrantAtMs;
  final String? pendingAiMessage;
  final int? pendingAiMessageAtMs;
  final List<AiInboxMessage> aiInbox;
  final int hp;
  final int maxHp;
  final int mp;
  final int maxMp;
  final int fatigue;
  final int maxFatigue;
  final WellbeingState wellbeing;
  final int gold;
  final Stats stats;
  final int statPoints;
  final List<Quest> quests;
  final List<String> completedQuests;
  final FocusState focus;
  final Stats levelTaskWeights;
  final int? lastLevelUpAt;
  final List<SkillGoal> skills;
  final List<UserEvent> userEvents;
  final List<Habit> habits;
  final List<HabitIntent> habitIntents;
  final List<FocusEvent> focusEvents;
  final List<Principle> principles;
  final List<PrincipleEvent> principleEvents;
  final WorkoutState workout;

  final FinanceState finance;

  final List<NoteEntry> notes;
  final List<DiaryEntry> diary;
  final List<CustomAchievement> customAchievements;
  final DistractionControlSettings distractionControls;
  final UiSettings ui;

  UserStats({
    required this.name,
    required this.level,
    required this.exp,
    required this.expToNextLevel,
    this.job,
    this.title,
    required this.unlockedJobs,
    required this.unlockedTitles,
    this.nextJobTitleGrantAtMs,
    this.pendingAiMessage,
    this.pendingAiMessageAtMs,
    required this.aiInbox,
    required this.hp,
    required this.maxHp,
    required this.mp,
    required this.maxMp,
    required this.fatigue,
    required this.maxFatigue,
    this.wellbeing = WellbeingState.initial,
    required this.gold,
    required this.stats,
    required this.statPoints,
    required this.quests,
    required this.completedQuests,
    required this.focus,
    required this.levelTaskWeights,
    this.lastLevelUpAt,
    required this.skills,
    required this.userEvents,
    required this.habits,
    required this.habitIntents,
    required this.focusEvents,
    required this.principles,
    required this.principleEvents,
    required this.workout,

    required this.finance,
    required this.notes,
    required this.diary,
    required this.customAchievements,
    required this.distractionControls,
    required this.ui,
  });

  factory UserStats.initial() {
    return UserStats(
      name: "",
      level: 1,
      exp: 0,
      expToNextLevel: 100,
      job: 'Novice',
      title: 'Rookie',
      unlockedJobs: const ['Novice'],
      unlockedTitles: const ['Rookie'],
      // Legacy field (random/time-based unlocking) no longer used.
      nextJobTitleGrantAtMs: null,
      pendingAiMessage: null,
      pendingAiMessageAtMs: null,
      aiInbox: const [],
      hp: 100,
      maxHp: 100,
      mp: 10,
      maxMp: 10,
      fatigue: 0,
      maxFatigue: 100,
      gold: 0,
      stats: Stats(str: 10, agi: 10, per: 10, intStat: 10, vit: 10),
      statPoints: 0,
      quests: [],
      completedQuests: [],
      focus: FocusState(
        openSessions: [],
        history: [],
        settings: FocusSettings.defaultSettings(),
      ),
      levelTaskWeights: Stats(str: 1, agi: 1, per: 1, intStat: 1, vit: 1),
      lastLevelUpAt: null,
      skills: [],
      userEvents: const [],
      habits: const [],
      habitIntents: const [],
      focusEvents: const [],
      principles: const [],
      principleEvents: const [],
      workout: WorkoutState.initial(),

      finance: FinanceState.initial(),
      notes: const [],
      diary: const [],
      customAchievements: const [],
      distractionControls: DistractionControlSettings.defaults,
      ui: UiSettings.defaults,
    );
  }

  factory UserStats.fromJson(Map<String, dynamic> json) {
    final legacyJob = json['job'] as String?;
    final legacyTitle = json['title'] as String?;

    final unlockedJobs = (json['unlockedJobs'] as List?)
            ?.map((e) => e as String)
            .where((e) => e.trim().isNotEmpty)
            .toList() ??
        <String>[];
    if (legacyJob != null && legacyJob.trim().isNotEmpty && !unlockedJobs.contains(legacyJob)) {
      unlockedJobs.add(legacyJob);
    }
    if (unlockedJobs.isEmpty) {
      unlockedJobs.add('Novice');
    }

    final unlockedTitles = (json['unlockedTitles'] as List?)
            ?.map((e) => e as String)
            .where((e) => e.trim().isNotEmpty)
            .toList() ??
        <String>[];
    if (legacyTitle != null && legacyTitle.trim().isNotEmpty && !unlockedTitles.contains(legacyTitle)) {
      unlockedTitles.add(legacyTitle);
    }
    if (unlockedTitles.isEmpty) {
      unlockedTitles.add('Rookie');
    }

    final aiInbox = (json['aiInbox'] as List?)
        ?.whereType<Map>()
        .map((m) => AiInboxMessage.fromJson(Map<String, dynamic>.from(m)))
        .toList() ??
      <AiInboxMessage>[];

    final userEvents = (json['userEvents'] as List?)
        ?.whereType<Map>()
        .map((e) => UserEvent.fromJson(Map<String, dynamic>.from(e)))
        .toList() ??
      <UserEvent>[];

    final habits = (json['habits'] as List?)
        ?.whereType<Map>()
        .map((h) => Habit.fromJson(Map<String, dynamic>.from(h)))
        .toList() ??
      <Habit>[];

    final habitIntents = (json['habitIntents'] as List?)
        ?.whereType<Map>()
        .map((h) => HabitIntent.fromJson(Map<String, dynamic>.from(h)))
        .toList() ??
      <HabitIntent>[];

    final focusEvents = (json['focusEvents'] as List?)
        ?.whereType<Map>()
        .map((e) => FocusEvent.fromJson(Map<String, dynamic>.from(e)))
        .toList() ??
      <FocusEvent>[];

    final principles = (json['principles'] as List?)
        ?.whereType<Map>()
        .map((p) => Principle.fromJson(Map<String, dynamic>.from(p)))
        .toList() ??
      <Principle>[];

    final principleEvents = (json['principleEvents'] as List?)
        ?.whereType<Map>()
        .map((e) => PrincipleEvent.fromJson(Map<String, dynamic>.from(e)))
        .toList() ??
      <PrincipleEvent>[];

    final workout = json['workout'] != null
      ? WorkoutState.fromJson(Map<String, dynamic>.from(json['workout'] as Map))
      : WorkoutState.initial();

    final notes = (json['notes'] as List?)
        ?.whereType<Map>()
        .map((e) => NoteEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList() ??
      <NoteEntry>[];

    final diary = (json['diary'] as List?)
        ?.whereType<Map>()
        .map((e) => DiaryEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList() ??
      <DiaryEntry>[];

    final customAchievements = (json['customAchievements'] as List?)
        ?.whereType<Map>()
        .map((e) => CustomAchievement.fromJson(Map<String, dynamic>.from(e)))
        .toList() ??
      <CustomAchievement>[];

    final distractionControls = json['distractionControls'] != null
        ? DistractionControlSettings.fromJson(
            Map<String, dynamic>.from(json['distractionControls'] as Map),
          )
        : DistractionControlSettings.defaults;

    final ui = json['ui'] != null
        ? UiSettings.fromJson(Map<String, dynamic>.from(json['ui'] as Map))
        : UiSettings.defaults;

    final finance = json['finance'] is Map
      ? FinanceState.fromJson(Map<String, dynamic>.from(json['finance'] as Map))
      : FinanceState.initial();

    final loadedMaxFatigue = (json['maxFatigue'] is num
        ? (json['maxFatigue'] as num).toInt()
        : (json['maxFatigue'] as int?)) ??
      100;

    final loadedFatigueRaw = (json['fatigue'] is num
        ? (json['fatigue'] as num).toInt()
        : (json['fatigue'] as int?)) ??
      0;
    final loadedFatigue = loadedFatigueRaw.clamp(0, loadedMaxFatigue);

    final wellbeing = json['wellbeing'] != null
      ? WellbeingState.fromJson(Map<String, dynamic>.from(json['wellbeing'] as Map))
      : WellbeingState.initial;

    return UserStats(
      name: json['name'] ?? "",
      level: json['level'] ?? 1,
      exp: json['exp'] ?? 0,
      expToNextLevel: json['expToNextLevel'] ?? 100,
      job: legacyJob ?? unlockedJobs.first,
      title: legacyTitle ?? unlockedTitles.first,
      unlockedJobs: unlockedJobs,
      unlockedTitles: unlockedTitles,
      nextJobTitleGrantAtMs: json['nextJobTitleGrantAtMs'],
      pendingAiMessage: json['pendingAiMessage'],
      pendingAiMessageAtMs: json['pendingAiMessageAtMs'],
      aiInbox: aiInbox,
      hp: json['hp'] ?? 100,
      maxHp: json['maxHp'] ?? 100,
      mp: json['mp'] ?? 10,
      maxMp: json['maxMp'] ?? 10,
      fatigue: loadedFatigue,
      maxFatigue: loadedMaxFatigue,
      wellbeing: wellbeing,
      gold: json['gold'] ?? 0,
      stats: Stats.fromJson(json['stats'] ?? {}),
      statPoints: json['statPoints'] ?? 0,
      quests: (json['quests'] as List?)?.map((q) => Quest.fromJson(q)).toList() ?? [],
      completedQuests: (json['completedQuests'] as List?)?.map((q) => q as String).toList() ?? [],
      focus: json['focus'] != null ? FocusState.fromJson(json['focus']) : FocusState(openSessions: [], history: [], settings: FocusSettings.defaultSettings()),
      levelTaskWeights: json['levelTaskWeights'] != null ? Stats.fromJson(json['levelTaskWeights']) : Stats(str: 1, agi: 1, per: 1, intStat: 1, vit: 1),
      lastLevelUpAt: json['lastLevelUpAt'],
      skills: (json['skills'] as List?)?.map((s) => SkillGoal.fromJson(s)).toList() ?? [],
      userEvents: userEvents,
      habits: habits,
      habitIntents: habitIntents,
      focusEvents: focusEvents,
      principles: principles,
      principleEvents: principleEvents,
      workout: workout,
      finance: finance,
      notes: notes,
      diary: diary,
      customAchievements: customAchievements,
      distractionControls: distractionControls,
      ui: ui,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'level': level,
      'exp': exp,
      'expToNextLevel': expToNextLevel,
      'job': job,
      'title': title,
      'unlockedJobs': unlockedJobs,
      'unlockedTitles': unlockedTitles,
      'nextJobTitleGrantAtMs': nextJobTitleGrantAtMs,
      'pendingAiMessage': pendingAiMessage,
      'pendingAiMessageAtMs': pendingAiMessageAtMs,
      'aiInbox': aiInbox.map((m) => m.toJson()).toList(),
      'hp': hp,
      'maxHp': maxHp,
      'mp': mp,
      'maxMp': maxMp,
      'fatigue': fatigue,
      'maxFatigue': maxFatigue,
      'wellbeing': wellbeing.toJson(),
      'gold': gold,
      'stats': stats.toJson(),
      'statPoints': statPoints,
      'quests': quests.map((q) => q.toJson()).toList(),
      'completedQuests': completedQuests,
      'focus': focus.toJson(),
      'levelTaskWeights': levelTaskWeights.toJson(),
      'lastLevelUpAt': lastLevelUpAt,
      'skills': skills.map((s) => s.toJson()).toList(),
      'userEvents': userEvents.map((e) => e.toJson()).toList(),
      'habits': habits.map((h) => h.toJson()).toList(),
      'habitIntents': habitIntents.map((h) => h.toJson()).toList(),
      'focusEvents': focusEvents.map((e) => e.toJson()).toList(),
      'principles': principles.map((p) => p.toJson()).toList(),
      'principleEvents': principleEvents.map((e) => e.toJson()).toList(),
      'workout': workout.toJson(),
      'finance': finance.toJson(),
      'notes': notes.map((n) => n.toJson()).toList(),
      'diary': diary.map((d) => d.toJson()).toList(),
      'customAchievements': customAchievements.map((a) => a.toJson()).toList(),
      'distractionControls': distractionControls.toJson(),
      'ui': ui.toJson(),
    };
  }

  UserStats copyWith({
    String? name,
    int? level,
    int? exp,
    int? expToNextLevel,
    String? job,
    String? title,
    List<String>? unlockedJobs,
    List<String>? unlockedTitles,
    int? nextJobTitleGrantAtMs,
    Object? pendingAiMessage = _unset,
    Object? pendingAiMessageAtMs = _unset,
    List<AiInboxMessage>? aiInbox,
    int? hp,
    int? maxHp,
    int? mp,
    int? maxMp,
    int? fatigue,
    int? maxFatigue,
    WellbeingState? wellbeing,
    int? gold,
    Stats? stats,
    int? statPoints,
    List<Quest>? quests,
    List<String>? completedQuests,
    FocusState? focus,
    Stats? levelTaskWeights,
    int? lastLevelUpAt,
    List<SkillGoal>? skills,
    List<UserEvent>? userEvents,
    List<Habit>? habits,
    List<HabitIntent>? habitIntents,
    List<FocusEvent>? focusEvents,
    List<Principle>? principles,
    List<PrincipleEvent>? principleEvents,
    WorkoutState? workout,
    FinanceState? finance,
    List<NoteEntry>? notes,
    List<DiaryEntry>? diary,
    List<CustomAchievement>? customAchievements,
    DistractionControlSettings? distractionControls,
    UiSettings? ui,
  }) {
    return UserStats(
      name: name ?? this.name,
      level: level ?? this.level,
      exp: exp ?? this.exp,
      expToNextLevel: expToNextLevel ?? this.expToNextLevel,
      job: job ?? this.job,
      title: title ?? this.title,
      unlockedJobs: unlockedJobs ?? this.unlockedJobs,
      unlockedTitles: unlockedTitles ?? this.unlockedTitles,
      nextJobTitleGrantAtMs: nextJobTitleGrantAtMs ?? this.nextJobTitleGrantAtMs,
      pendingAiMessage: pendingAiMessage is _Unset ? this.pendingAiMessage : pendingAiMessage as String?,
      pendingAiMessageAtMs: pendingAiMessageAtMs is _Unset ? this.pendingAiMessageAtMs : pendingAiMessageAtMs as int?,
      aiInbox: aiInbox ?? this.aiInbox,
      hp: hp ?? this.hp,
      maxHp: maxHp ?? this.maxHp,
      mp: mp ?? this.mp,
      maxMp: maxMp ?? this.maxMp,
      fatigue: fatigue ?? this.fatigue,
      maxFatigue: maxFatigue ?? this.maxFatigue,
      wellbeing: wellbeing ?? this.wellbeing,
      gold: gold ?? this.gold,
      stats: stats ?? this.stats,
      statPoints: statPoints ?? this.statPoints,
      quests: quests ?? this.quests,
      completedQuests: completedQuests ?? this.completedQuests,
      focus: focus ?? this.focus,
      levelTaskWeights: levelTaskWeights ?? this.levelTaskWeights,
      lastLevelUpAt: lastLevelUpAt ?? this.lastLevelUpAt,
      skills: skills ?? this.skills,
      userEvents: userEvents ?? this.userEvents,
      habits: habits ?? this.habits,
      habitIntents: habitIntents ?? this.habitIntents,
      focusEvents: focusEvents ?? this.focusEvents,
      principles: principles ?? this.principles,
      principleEvents: principleEvents ?? this.principleEvents,
      workout: workout ?? this.workout,
      finance: finance ?? this.finance,
      notes: notes ?? this.notes,
      diary: diary ?? this.diary,
      customAchievements: customAchievements ?? this.customAchievements,
      distractionControls: distractionControls ?? this.distractionControls,
      ui: ui ?? this.ui,
    );
  }
}

class Stats {
  final int str;
  final int agi;
  final int per;
  final int intStat;
  final int vit;

  Stats({
    required this.str,
    required this.agi,
    required this.per,
    required this.intStat,
    required this.vit,
  });

  factory Stats.fromJson(Map<String, dynamic> json) {
    return Stats(
      str: json['str'] ?? 0,
      agi: json['agi'] ?? 0,
      per: json['per'] ?? 0,
      intStat: json['int'] ?? 0,
      vit: json['vit'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'str': str,
      'agi': agi,
      'per': per,
      'int': intStat,
      'vit': vit,
    };
  }

  Stats copyWith({
    int? str,
    int? agi,
    int? per,
    int? intStat,
    int? vit,
  }) {
    return Stats(
      str: str ?? this.str,
      agi: agi ?? this.agi,
      per: per ?? this.per,
      intStat: intStat ?? this.intStat,
      vit: vit ?? this.vit,
    );
  }
}

