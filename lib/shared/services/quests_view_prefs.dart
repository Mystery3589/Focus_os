import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'quest_sorting_service.dart';

/// Per-device persisted view preferences for the Missions (Quests) screen.
///
/// Stored in [SharedPreferences] so each device can keep its own layout/view
/// configuration without affecting cloud sync.
class QuestsViewPrefs {
  // v2 defaults the Missions screen to "All" and allows migration from older
  // persisted view prefs.
  static const String prefsKey = 'quests_view_prefs_v2';
  static const String _legacyPrefsKeyV1 = 'quests_view_prefs_v1';

  final List<QuestSortRule> sortRules;
  final String domainView; // body | mind | all

  final String? skillFilterId;
  final String statusFilter; // all | none | running | paused | abandoned
  final String difficultyFilter; // all | S | A | B | C | D | E
  final String priorityFilter; // all | S | A | B | C | D
  final String typeFilter; // all | one-time | daily | weekly | monthly | yearly

  // Quick filters
  final bool dueOnly; // due today / overdue
  final bool highPriorityOnly; // A/S

  const QuestsViewPrefs({
    required this.sortRules,
    required this.domainView,
    required this.skillFilterId,
    required this.statusFilter,
    required this.difficultyFilter,
    required this.priorityFilter,
    required this.typeFilter,
    required this.dueOnly,
    required this.highPriorityOnly,
  });

  factory QuestsViewPrefs.defaults() {
    return const QuestsViewPrefs(
      sortRules: [QuestSortRule('latest', false)],
      domainView: 'all',
      skillFilterId: null,
      statusFilter: 'all',
      difficultyFilter: 'all',
      priorityFilter: 'all',
      typeFilter: 'all',
      dueOnly: false,
      highPriorityOnly: false,
    );
  }

  QuestsViewPrefs copyWith({
    List<QuestSortRule>? sortRules,
    String? domainView,
    String? skillFilterId,
    bool skillFilterIdSet = false,
    String? statusFilter,
    String? difficultyFilter,
    String? priorityFilter,
    String? typeFilter,
    bool? dueOnly,
    bool? highPriorityOnly,
  }) {
    return QuestsViewPrefs(
      sortRules: sortRules ?? this.sortRules,
      domainView: domainView ?? this.domainView,
      skillFilterId: skillFilterIdSet ? skillFilterId : this.skillFilterId,
      statusFilter: statusFilter ?? this.statusFilter,
      difficultyFilter: difficultyFilter ?? this.difficultyFilter,
      priorityFilter: priorityFilter ?? this.priorityFilter,
      typeFilter: typeFilter ?? this.typeFilter,
      dueOnly: dueOnly ?? this.dueOnly,
      highPriorityOnly: highPriorityOnly ?? this.highPriorityOnly,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'sortRules': sortRules
          .map((r) => {
                'field': r.field,
                'asc': r.ascending,
              })
          .toList(growable: false),
      'domainView': domainView,
      'skillFilterId': skillFilterId,
      'statusFilter': statusFilter,
      'difficultyFilter': difficultyFilter,
      'priorityFilter': priorityFilter,
      'typeFilter': typeFilter,
      'dueOnly': dueOnly,
      'highPriorityOnly': highPriorityOnly,
    };
  }

  static bool _isAllowed(String v, Set<String> allowed) => allowed.contains(v);

  static QuestsViewPrefs fromJson(Map<String, dynamic> json) {
    final defaults = QuestsViewPrefs.defaults();

    final domainView = (json['domainView'] as String?)?.trim().toLowerCase();
    final safeDomain = _isAllowed(domainView ?? '', const {'body', 'mind', 'all'}) ? domainView! : defaults.domainView;

    final skillFilterId = (json['skillFilterId'] as String?)?.trim();
    final safeSkill = (skillFilterId != null && skillFilterId.isNotEmpty) ? skillFilterId : null;

    final status = (json['statusFilter'] as String?)?.trim().toLowerCase();
    final safeStatus = _isAllowed(status ?? '', const {'all', 'none', 'running', 'paused', 'abandoned'}) ? status! : defaults.statusFilter;

    final diff = (json['difficultyFilter'] as String?)?.trim().toUpperCase();
    final safeDiff = _isAllowed(diff ?? '', const {'ALL', 'S', 'A', 'B', 'C', 'D', 'E'}) ? (diff == 'ALL' ? 'all' : diff!) : defaults.difficultyFilter;

    final pr = (json['priorityFilter'] as String?)?.trim().toUpperCase();
    final safePr = _isAllowed(pr ?? '', const {'ALL', 'S', 'A', 'B', 'C', 'D'}) ? (pr == 'ALL' ? 'all' : pr!) : defaults.priorityFilter;

    final type = (json['typeFilter'] as String?)?.trim().toLowerCase();
    final safeType = _isAllowed(type ?? '', const {'all', 'one-time', 'daily', 'weekly', 'monthly', 'yearly'}) ? type! : defaults.typeFilter;

    final dueOnly = json['dueOnly'] == true;
    final high = json['highPriorityOnly'] == true;

    final rawRules = json['sortRules'];
    final rules = <QuestSortRule>[];
    if (rawRules is List) {
      final allowedFields = const {'latest', 'priority', 'due', 'difficulty', 'length', 'type'};
      for (final entry in rawRules) {
        if (entry is! Map) continue;
        final field = (entry['field'] as String?)?.trim().toLowerCase();
        if (field == null || !allowedFields.contains(field)) continue;
        final asc = entry['asc'] == true;
        rules.add(QuestSortRule(field, asc));
      }
    }

    final List<QuestSortRule> safeRules =
      rules.isNotEmpty ? List<QuestSortRule>.unmodifiable(rules) : defaults.sortRules;

    return QuestsViewPrefs(
      sortRules: safeRules,
      domainView: safeDomain,
      skillFilterId: safeSkill,
      statusFilter: safeStatus,
      difficultyFilter: safeDiff,
      priorityFilter: safePr,
      typeFilter: safeType,
      dueOnly: dueOnly,
      highPriorityOnly: high,
    );
  }

  static Future<QuestsViewPrefs> load() async {
    final prefs = await SharedPreferences.getInstance();

    QuestsViewPrefs? tryParse(String? raw) {
      if (raw == null || raw.trim().isEmpty) return null;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return QuestsViewPrefs.fromJson(decoded);
        }
        if (decoded is Map) {
          return QuestsViewPrefs.fromJson(decoded.cast<String, dynamic>());
        }
        return null;
      } catch (_) {
        return null;
      }
    }

    // Prefer current version.
    final current = tryParse(prefs.getString(prefsKey));
    if (current != null) return current;

    // Migrate legacy v1 prefs once, but ensure the default domain is "all"
    // (older versions could get stuck on "body").
    final legacy = tryParse(prefs.getString(_legacyPrefsKeyV1));
    if (legacy != null) {
      final migrated = legacy.copyWith(domainView: 'all');
      await save(migrated);
      return migrated;
    }

    return QuestsViewPrefs.defaults();
  }

  static Future<void> save(QuestsViewPrefs prefsObj) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(prefsObj.toJson()));
  }
}
