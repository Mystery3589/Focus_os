
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:go_router/go_router.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/quest_card.dart';
import '../../shared/widgets/mission_dialog.dart';
import '../../shared/widgets/mission_details_panel.dart';
import '../../shared/widgets/premium_chip.dart';
import '../../shared/widgets/premium_empty_state.dart';
import '../../shared/widgets/hairline_gradient_divider.dart';
import '../../shared/models/quest.dart';
import '../../shared/models/skill.dart';
import '../../shared/models/focus_session.dart';
import '../../shared/services/quest_sorting_service.dart';
import '../../shared/services/haptics_service.dart';
import '../../shared/providers/device_identity_provider.dart';
import '../../shared/services/quests_view_prefs.dart';
import '../../shared/services/mission_action_resolver.dart';

class QuestsScreen extends ConsumerStatefulWidget {
  /// Optional initial domain view for deep-links.
  /// Allowed: 'body' | 'mind' | 'all'.
  final String? initialDomain;

  const QuestsScreen({super.key, this.initialDomain});

  @override
  ConsumerState<QuestsScreen> createState() => _QuestsScreenState();
}

class _QuestsScreenState extends ConsumerState<QuestsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  QuestsViewPrefs _viewPrefs = QuestsViewPrefs.defaults();

  List<QuestSortRule> _sortRules = const [
    QuestSortRule('latest', false),
  ];
  // Mission domain view: body | mind | all
  String _domainView = 'all';

  String? _skillFilterId; // null = all
  String _statusFilter = 'all'; // all | none | running | paused | abandoned
  String _difficultyFilter = 'all'; // all | S | A | B | C | D
  String _priorityFilter = 'all'; // all | S | A | B | C | D
  String _typeFilter = 'all'; // all | one-time | daily | weekly | monthly | yearly

  bool _dueOnly = false;
  bool _highPriorityOnly = false;

  bool _selectionMode = false;
  final Set<String> _selectedQuestIds = <String>{};

  void _exitSelectionMode() {
    if (!_selectionMode && _selectedQuestIds.isEmpty) return;
    setState(() {
      _selectionMode = false;
      _selectedQuestIds.clear();
    });
  }

  void _enterSelectionModeWith(String questId) {
    setState(() {
      _selectionMode = true;
      _selectedQuestIds
        ..clear()
        ..add(questId);
    });
  }

  void _toggleSelected(String questId) {
    setState(() {
      _selectionMode = true;
      if (_selectedQuestIds.contains(questId)) {
        _selectedQuestIds.remove(questId);
      } else {
        _selectedQuestIds.add(questId);
      }
      if (_selectedQuestIds.isEmpty) {
        _selectionMode = false;
      }
    });
  }

  List<Quest> _visibleByDomain(List<Quest> quests) {
    bool matchesDomain(Quest q, String domain) {
      final d = (q.domain ?? '').trim().toLowerCase();
      return d == domain;
    }

    switch (_domainView) {
      case 'body':
        return quests.where((q) => matchesDomain(q, 'body')).toList(growable: false);
      case 'mind':
        return quests.where((q) => matchesDomain(q, 'mind')).toList(growable: false);
      case 'all':
      default:
        return quests;
    }
  }

  Future<void> _bulkArchiveSelected(BuildContext context) async {
    if (_selectedQuestIds.isEmpty) return;

    final count = _selectedQuestIds.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text(
          'Archive missions',
          style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Archive $count selected mission${count == 1 ? '' : 's'}?\n\n'
          'Archived missions will be hidden from the Active list.',
          style: const TextStyle(color: AppTheme.textPrimary, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );

    if (!(ok ?? false)) return;
    if (!mounted) return;

    final user = ref.read(userProvider);
    final updated = user.quests
        .where((q) => _selectedQuestIds.contains(q.id))
        .map((q) => q.copyWith(active: false))
        .toList(growable: false);

    ref.read(userProvider.notifier).updateQuests(updated);
    _exitSelectionMode();
  }

  Future<void> _bulkChangeSkill(BuildContext context) async {
    if (_selectedQuestIds.isEmpty) return;

    final skills = ref.read(userProvider).skills;
    final selected = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: AppTheme.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.8)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              const Text(
                'Assign skill',
                style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(LucideIcons.x, color: AppTheme.textSecondary),
                title: const Text('Unassigned', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () => Navigator.pop(context, ''),
              ),
              for (final s in skills)
                ListTile(
                  leading: const Icon(LucideIcons.target, color: AppTheme.textSecondary),
                  title: Text(s.title, style: const TextStyle(color: AppTheme.textPrimary)),
                  onTap: () => Navigator.pop(context, s.id),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (selected == null) return;
    if (!mounted) return;

    final skillId = selected.isEmpty ? null : selected;
    final user = ref.read(userProvider);
    final updated = user.quests
        .where((q) => _selectedQuestIds.contains(q.id))
        .map((q) => q.copyWith(skillId: skillId))
        .toList(growable: false);

    ref.read(userProvider.notifier).updateQuests(updated);
    _exitSelectionMode();
  }

  Future<void> _bulkChangePriority(BuildContext context) async {
    if (_selectedQuestIds.isEmpty) return;

    final selected = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: AppTheme.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.8)),
      ),
      builder: (context) {
        Widget tile(String value, String label, {Color? color}) {
          return ListTile(
            leading: Icon(LucideIcons.flame, color: color ?? AppTheme.textSecondary),
            title: Text(label, style: const TextStyle(color: AppTheme.textPrimary)),
            onTap: () => Navigator.pop(context, value),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              const Text(
                'Set priority',
                style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              tile('S', 'S — Critical', color: Colors.redAccent),
              tile('A', 'A — High', color: Colors.orangeAccent),
              tile('B', 'B — Medium', color: Colors.amberAccent),
              tile('C', 'C — Low', color: Colors.greenAccent),
              tile('D', 'D — Minimal', color: Colors.lightBlueAccent),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (selected == null) return;
    if (!mounted) return;

    final user = ref.read(userProvider);
    final updated = user.quests
        .where((q) => _selectedQuestIds.contains(q.id))
        .map((q) => q.copyWith(priority: selected))
        .toList(growable: false);

    ref.read(userProvider.notifier).updateQuests(updated);
    _exitSelectionMode();
  }

  int get _activeFilterCount {
    int c = 0;
    if (_skillFilterId != null) c++;
    if (_statusFilter != 'all') c++;
    if (_difficultyFilter != 'all') c++;
    if (_priorityFilter != 'all') c++;
    if (_typeFilter != 'all') c++;
    if (_dueOnly) c++;
    if (_highPriorityOnly) c++;
    return c;
  }

  Future<void> _loadViewPrefs() async {
    final loaded = await QuestsViewPrefs.load();
    if (!mounted) return;

    // If the screen was deep-linked with an explicit domain, prefer it.
    final initialDomain = (widget.initialDomain ?? '').trim().toLowerCase();
    final hasInitialDomain = initialDomain == 'body' || initialDomain == 'mind' || initialDomain == 'all';

    setState(() {
      _viewPrefs = loaded;
      _sortRules = loaded.sortRules;
      if (!hasInitialDomain) {
        _domainView = loaded.domainView;
      }
      _skillFilterId = loaded.skillFilterId;
      _statusFilter = loaded.statusFilter;
      _difficultyFilter = loaded.difficultyFilter;
      _priorityFilter = loaded.priorityFilter;
      _typeFilter = loaded.typeFilter;
      _dueOnly = loaded.dueOnly;
      _highPriorityOnly = loaded.highPriorityOnly;
    });
  }

  Future<void> _persistViewPrefs() async {
    final next = _viewPrefs.copyWith(
      sortRules: List.unmodifiable(_sortRules.isNotEmpty ? _sortRules : const [QuestSortRule('latest', false)]),
      domainView: _domainView,
      skillFilterId: _skillFilterId,
      skillFilterIdSet: true,
      statusFilter: _statusFilter,
      difficultyFilter: _difficultyFilter,
      priorityFilter: _priorityFilter,
      typeFilter: _typeFilter,
      dueOnly: _dueOnly,
      highPriorityOnly: _highPriorityOnly,
    );
    _viewPrefs = next;
    await QuestsViewPrefs.save(next);
  }

  String get _sortByLabel {
    if (_sortRules.isEmpty) return 'Sort: Latest';

    String labelFor(String field) {
      switch (field) {
        case 'latest':
          return 'Latest';
        case 'priority':
          return 'Priority';
        case 'difficulty':
          return 'Difficulty';
        case 'due':
          return 'Due';
        case 'length':
          return 'Length';
        case 'type':
          return 'Type';
        default:
          return field;
      }
    }

    final parts = _sortRules
        .map((r) => '${labelFor(r.field)} ${r.ascending ? '↑' : '↓'}')
        .toList(growable: false);
    return 'Sort: ${parts.join(', ')}';
  }

  void _clearFilters() {
    setState(() {
      _skillFilterId = null;
      _statusFilter = 'all';
      _difficultyFilter = 'all';
      _priorityFilter = 'all';
      _typeFilter = 'all';
      _dueOnly = false;
      _highPriorityOnly = false;
    });
    unawaited(_persistViewPrefs());
  }

  Future<void> _openSortAndFilterDialog(List<SkillGoal> skills) async {
    // Multi-sort: up to 4 criteria.
    final currentRules = _sortRules.isNotEmpty ? _sortRules : const [QuestSortRule('latest', false)];
    final tmpSortFields = <String>['none', 'none', 'none', 'none'];
    final tmpSortAsc = <bool>[false, false, false, false];
    for (var i = 0; i < currentRules.length && i < 4; i++) {
      tmpSortFields[i] = currentRules[i].field;
      tmpSortAsc[i] = currentRules[i].ascending;
    }

    String? tmpSkillFilterId = _skillFilterId;
    var tmpStatusFilter = _statusFilter;
    var tmpDifficultyFilter = _difficultyFilter;
    var tmpPriorityFilter = _priorityFilter;
    var tmpTypeFilter = _typeFilter;

    final applied = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setLocalState) {
            final screenW = MediaQuery.sizeOf(dialogContext).width;
            final maxDialogW = screenW >= 900
                ? 660.0
                : screenW >= 720
                    ? 600.0
                    : 520.0;

            final fieldBorder = OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: AppTheme.borderColor, width: 1.35),
            );

            InputDecoration fieldDecoration(String label) {
              return InputDecoration(
                labelText: label,
                labelStyle: const TextStyle(color: AppTheme.textSecondary),
                filled: true,
                fillColor: AppTheme.background,
                border: fieldBorder,
                enabledBorder: fieldBorder,
                focusedBorder: fieldBorder.copyWith(
                  borderSide: BorderSide(color: AppTheme.primary, width: 1.55),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              );
            }

            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: AppTheme.borderColor, width: 1.35),
              ),
              title: const Text(
                'Sort & Filters',
                style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxDialogW),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Sort by', style: TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 8),
                      const Text(
                        'Choose up to 4 criteria (top = most important).',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      ...List.generate(4, (i) {
                        final idx = i;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: tmpSortFields[idx],
                                  dropdownColor: AppTheme.background,
                                  decoration: fieldDecoration(
                                    idx == 0 ? 'Primary' : (idx == 1 ? 'Secondary' : (idx == 2 ? 'Tertiary' : 'Quaternary')),
                                  ),
                                  style: const TextStyle(color: AppTheme.textPrimary),
                                  items: const [
                                    DropdownMenuItem(value: 'none', child: Text('None')),
                                    DropdownMenuItem(value: 'latest', child: Text('Latest')),
                                    DropdownMenuItem(value: 'priority', child: Text('Priority')),
                                    DropdownMenuItem(value: 'due', child: Text('Due date')),
                                    DropdownMenuItem(value: 'difficulty', child: Text('Difficulty')),
                                    DropdownMenuItem(value: 'length', child: Text('Expected length')),
                                    DropdownMenuItem(value: 'type', child: Text('Task type')),
                                  ],
                                  onChanged: (val) {
                                    if (val == null) return;
                                    setLocalState(() => tmpSortFields[idx] = val);
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              DropdownButton<bool>(
                                value: tmpSortAsc[idx],
                                dropdownColor: AppTheme.background,
                                underline: Container(height: 2, color: AppTheme.borderColor),
                                items: const [
                                  DropdownMenuItem(value: false, child: Text('Desc', style: TextStyle(color: AppTheme.textPrimary))),
                                  DropdownMenuItem(value: true, child: Text('Asc', style: TextStyle(color: AppTheme.textPrimary))),
                                ],
                                onChanged: (val) {
                                  if (val == null) return;
                                  setLocalState(() => tmpSortAsc[idx] = val);
                                },
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 12),
                      const HairlineGradientDivider(),
                      const SizedBox(height: 12),
                      const Text('Filters', style: TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        initialValue: tmpSkillFilterId,
                        dropdownColor: AppTheme.background,
                        decoration: fieldDecoration('Skill'),
                        style: const TextStyle(color: AppTheme.textPrimary),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('All skills')),
                          ...skills.map(
                            (s) => DropdownMenuItem<String?>(value: s.id, child: Text(s.title)),
                          )
                        ],
                        onChanged: (val) => setLocalState(() => tmpSkillFilterId = val),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: tmpStatusFilter,
                        dropdownColor: AppTheme.background,
                        decoration: fieldDecoration('Status (active tab)'),
                        style: const TextStyle(color: AppTheme.textPrimary),
                        items: const [
                          DropdownMenuItem(value: 'all', child: Text('All')),
                          DropdownMenuItem(value: 'none', child: Text('No session')),
                          DropdownMenuItem(value: 'running', child: Text('Running')),
                          DropdownMenuItem(value: 'paused', child: Text('Paused')),
                          DropdownMenuItem(value: 'abandoned', child: Text('Abandoned')),
                        ],
                        onChanged: (val) {
                          if (val == null) return;
                          setLocalState(() => tmpStatusFilter = val);
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: tmpTypeFilter,
                        dropdownColor: AppTheme.background,
                        decoration: fieldDecoration('Task type'),
                        style: const TextStyle(color: AppTheme.textPrimary),
                        items: const [
                          DropdownMenuItem(value: 'all', child: Text('All')),
                          DropdownMenuItem(value: 'one-time', child: Text('One-time')),
                          DropdownMenuItem(value: 'daily', child: Text('Daily')),
                          DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                          DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                          DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                        ],
                        onChanged: (val) {
                          if (val == null) return;
                          setLocalState(() => tmpTypeFilter = val);
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: tmpDifficultyFilter,
                              dropdownColor: AppTheme.background,
                              decoration: fieldDecoration('Difficulty'),
                              style: const TextStyle(color: AppTheme.textPrimary),
                              items: const [
                                DropdownMenuItem(value: 'all', child: Text('All')),
                                DropdownMenuItem(value: 'S', child: Text('S')),
                                DropdownMenuItem(value: 'A', child: Text('A')),
                                DropdownMenuItem(value: 'B', child: Text('B')),
                                DropdownMenuItem(value: 'C', child: Text('C')),
                                DropdownMenuItem(value: 'D', child: Text('D')),
                              ],
                              onChanged: (val) {
                                if (val == null) return;
                                setLocalState(() => tmpDifficultyFilter = val);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: tmpPriorityFilter,
                              dropdownColor: AppTheme.background,
                              decoration: fieldDecoration('Priority'),
                              style: const TextStyle(color: AppTheme.textPrimary),
                              items: const [
                                DropdownMenuItem(value: 'all', child: Text('All')),
                                DropdownMenuItem(value: 'S', child: Text('S')),
                                DropdownMenuItem(value: 'A', child: Text('A')),
                                DropdownMenuItem(value: 'B', child: Text('B')),
                                DropdownMenuItem(value: 'C', child: Text('C')),
                                DropdownMenuItem(value: 'D', child: Text('D')),
                              ],
                              onChanged: (val) {
                                if (val == null) return;
                                setLocalState(() => tmpPriorityFilter = val);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
              actions: [
                TextButton(
                  onPressed: () {
                    setLocalState(() {
                      tmpSortFields[0] = 'latest';
                      tmpSortFields[1] = 'none';
                      tmpSortFields[2] = 'none';
                      tmpSortFields[3] = 'none';
                      tmpSortAsc[0] = false;
                      tmpSortAsc[1] = false;
                      tmpSortAsc[2] = false;
                      tmpSortAsc[3] = false;
                      tmpSkillFilterId = null;
                      tmpStatusFilter = 'all';
                      tmpDifficultyFilter = 'all';
                      tmpPriorityFilter = 'all';
                      tmpTypeFilter = 'all';
                    });
                  },
                  child: const Text('Reset', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    if (applied != true) return;

    final nextRules = <QuestSortRule>[];
    final seen = <String>{};
    for (var i = 0; i < tmpSortFields.length; i++) {
      final f = tmpSortFields[i];
      if (f == 'none') continue;
      if (seen.contains(f)) continue;
      seen.add(f);
      nextRules.add(QuestSortRule(f, tmpSortAsc[i]));
    }
    if (nextRules.isEmpty) {
      nextRules.add(const QuestSortRule('latest', false));
    }

    setState(() {
      _sortRules = List.unmodifiable(nextRules);
      _skillFilterId = tmpSkillFilterId;
      _statusFilter = tmpStatusFilter;
      _difficultyFilter = tmpDifficultyFilter;
      _priorityFilter = tmpPriorityFilter;
      _typeFilter = tmpTypeFilter;
    });
    unawaited(_persistViewPrefs());
  }

  @override
  void initState() {
    super.initState();
    final initial = (widget.initialDomain ?? 'all').trim().toLowerCase();
    if (initial == 'body' || initial == 'mind' || initial == 'all') {
      _domainView = initial;
    }
    _tabController = TabController(length: 2, vsync: this);

    _tabController.addListener(() {
      // Exiting Active should drop selection mode to avoid confusing actions
      // on the Completed tab.
      if (_tabController.index != 0 && (_selectionMode || _selectedQuestIds.isNotEmpty)) {
        _exitSelectionMode();
      }
    });

    // Load persisted view settings (per device).
    unawaited(_loadViewPrefs());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<bool> _confirmCompleteWithoutStarting(BuildContext context, Quest quest) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text(
          'Complete Mission',
          style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Mark “${quest.title}” as completed without starting a focus session?',
          style: const TextStyle(color: AppTheme.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Complete'),
          ),
        ],
      ),
    );

    return res ?? false;
  }

  Future<void> _handleCompleteWithoutStarting({
    required BuildContext context,
    required Quest quest,
    required FocusOpenSession? session,
  }) async {
    // Match Focus page behavior: block while running/paused.
    if (session != null && (session.status == 'running' || session.status == 'paused')) {
      AppToast.show(
        context,
        message: 'Can\'t complete while this mission is running/paused.',
      );
      context.go('/focus?missionId=${quest.id}');
      return;
    }

    final ok = await _confirmCompleteWithoutStarting(context, quest);
    if (!context.mounted) return;
    if (!ok) return;

    unawaited(HapticsService.playComplete(enabled: ref.read(userProvider).ui.hapticsEnabled));
    final success = ref.read(userProvider.notifier).completeQuestWithoutStarting(quest.id);
    if (!success) {
      AppToast.show(
        context,
        message: 'Can\'t complete while this mission is running/paused.',
      );
      return;
    }

    AppToast.show(
      context,
      message: 'Completed “${quest.title}”.',
      duration: const Duration(seconds: 4),
    );
  }

  Future<bool> _confirmAbandonMission(
    BuildContext context, {
    required String missionTitle,
    String? ownedByDeviceLabel,
  }) async {
    final who = (ownedByDeviceLabel ?? '').trim();
    final hasWho = who.isNotEmpty;

    final res = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text(
          'Abandon mission?',
          style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'End the current focus session for “$missionTitle”.\n\n'
          'You can undo this for a short time.'
          '${hasWho ? "\n\nNote: this session is running on $who." : ""}',
          style: const TextStyle(color: AppTheme.textPrimary, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abandon'),
          ),
        ],
      ),
    );

    return res ?? false;
  }

  Future<void> _handleAbandonMission({
    required BuildContext context,
    required FocusOpenSession session,
    required String missionTitle,
    required String? beforeActiveSessionId,
    String? ownedByDeviceLabel,
    String toastMessage = 'Mission abandoned.',
  }) async {
    final ok = await _confirmAbandonMission(
      context,
      missionTitle: missionTitle,
      ownedByDeviceLabel: ownedByDeviceLabel,
    );
    if (!context.mounted) return;
    if (!ok) return;

    final before = session;
    ref.read(userProvider.notifier).abandonMission(before.id);

    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    AppToast.show(
      context,
      message: toastMessage,
      actionLabel: 'Undo',
      onAction: () {
        ref.read(userProvider.notifier).restoreOpenSession(
              before,
              activeSessionId: beforeActiveSessionId,
            );
      },
      duration: const Duration(seconds: 8),
    );
  }

  List<Quest> _filterAndSortQuests(List<Quest> quests, bool isCompleted, List<FocusOpenSession> openSessions) {
    return filterAndSortQuests(
      quests: quests,
      isCompleted: isCompleted,
      openSessions: openSessions,
      sortRules: _sortRules,
      nowMs: DateTime.now().millisecondsSinceEpoch,
      skillFilterId: _skillFilterId,
      statusFilter: _statusFilter,
      difficultyFilter: _difficultyFilter,
      priorityFilter: _priorityFilter,
      typeFilter: _typeFilter,
      dueOnly: _dueOnly,
      highPriorityOnly: _highPriorityOnly,
      searchTerm: _searchController.text,
    );
  }

  Widget _buildDomainSelector({required bool isWide}) {
    const options = [
      {'value': 'body', 'label': 'Body missions'},
      {'value': 'mind', 'label': 'Mind missions'},
      {'value': 'all', 'label': 'All'},
    ];

    Widget chip(String value, String label) {
      final selected = _domainView == value;
      return PremiumChoiceChip(
        selected: selected,
        label: label,
        onSelected: (v) {
          if (!v) return;
          setState(() => _domainView = value);
          unawaited(_persistViewPrefs());
        },
      );
    }

    return CyberCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          const Icon(LucideIcons.layers, size: 16, color: AppTheme.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in options) chip(o['value']!, o['label']!),
              ],
            ),
          ),
          if (isWide && _domainView == 'all') ...[
            const SizedBox(width: 10),
            const Tooltip(
              message: 'On wide screens, “All” shows Body and Mind side-by-side for faster logging.',
              child: Icon(LucideIcons.columns, size: 16, color: AppTheme.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final focus = ref.watch(userProvider.select((s) => s.focus));
    final quests = ref.watch(userProvider.select((s) => s.quests));
    final skills = ref.watch(userProvider.select((s) => s.skills));
    final openSessions = focus.openSessions;
    final activeQuests = _filterAndSortQuests(quests, false, openSessions);
    final completedQuests = _filterAndSortQuests(quests, true, openSessions);

    final inSelection = _selectionMode && _tabController.index == 0;
    final visibleActive = _visibleByDomain(activeQuests);

    // Keep the header compact and bounded so it doesn't steal space from the
    // missions list or leave large unused space at the bottom on desktop.
    final screenH = MediaQuery.sizeOf(context).height;
    final maxHeaderHeight = (screenH * 0.34).clamp(180.0, 320.0);

    return Scaffold(
      // When the keyboard opens (including from modal dialogs), the viewInsets
      // reduce available height. Keep this page layout resilient to those
      // changes so we don't trigger RenderFlex overflows behind dialogs.
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(inSelection ? LucideIcons.x : LucideIcons.chevronLeft),
          onPressed: () {
            if (inSelection) {
              _exitSelectionMode();
            } else {
              context.go('/');
            }
          },
        ),
        title: Text(
          inSelection ? '${_selectedQuestIds.length} selected' : 'Missions',
          style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
        actions: [
          if (!inSelection) ...[
            const AiInboxBellAction(),
            IconButton(
              tooltip: 'Analytics',
              onPressed: () => context.go('/quests/analytics'),
              icon: const Icon(LucideIcons.lineChart),
            ),
          ] else ...[
            IconButton(
              tooltip: 'Select all (visible)',
              onPressed: visibleActive.isEmpty
                  ? null
                  : () {
                      setState(() {
                        _selectionMode = true;
                        _selectedQuestIds
                          ..clear()
                          ..addAll(visibleActive.map((q) => q.id));
                      });
                    },
              icon: const Icon(LucideIcons.checkSquare),
            ),
            IconButton(
              tooltip: 'Clear selection',
              onPressed: _selectedQuestIds.isEmpty
                  ? null
                  : _exitSelectionMode,
              icon: const Icon(LucideIcons.square),
            ),
          ],
        ],
      ),
      body: PageEntrance(
        child: SafeArea(
          child: PageContainer(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                // Search / Sort / Filters can be tall. When the keyboard is
                // open, allow this section to scroll (bounded), without using
                // flex sizing (which can leave a big empty area at the bottom
                // and shrink the missions list viewport).
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeaderHeight),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        CyberCard(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.search, size: 16, color: AppTheme.textSecondary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  onChanged: (val) => setState(() {}),
                                  decoration: const InputDecoration(
                                    hintText: "Search missions...",
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                  style: const TextStyle(color: AppTheme.textPrimary),
                                ),
                              ),
                              if (_searchController.text.isNotEmpty)
                                IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(LucideIcons.x, size: 16, color: AppTheme.textSecondary),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        CyberCard(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final isNarrow = constraints.maxWidth < 520;

                              final sortButton = TextButton.icon(
                                onPressed: () => _openSortAndFilterDialog(skills),
                                icon: const Icon(LucideIcons.slidersHorizontal, size: 16, color: AppTheme.textSecondary),
                                label: Text(
                                  _activeFilterCount > 0 ? 'Sort & Filter ($_activeFilterCount)' : 'Sort & Filter',
                                  style: const TextStyle(color: AppTheme.textSecondary),
                                ),
                              );

                              final clearButton = TextButton.icon(
                                onPressed: _activeFilterCount == 0 ? null : _clearFilters,
                                icon: const Icon(LucideIcons.rotateCcw, size: 16, color: AppTheme.textSecondary),
                                label: const Text('Clear', style: TextStyle(color: AppTheme.textSecondary)),
                              );

                              final addButton = ElevatedButton.icon(
                                onPressed: () {
                                  final presetDomain = (_domainView == 'body' || _domainView == 'mind') ? _domainView : null;
                                  showMissionDialog(context, ref, presetDomain: presetDomain);
                                },
                                icon: const Icon(LucideIcons.plus, size: 16),
                                label: const Text('New'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primary,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                ),
                              );

                              final sortLabel = Text(
                                _activeFilterCount > 0
                                    ? '$_sortByLabel • $_activeFilterCount filter${_activeFilterCount == 1 ? '' : 's'}'
                                    : _sortByLabel,
                                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              );

                              if (isNarrow) {
                                return Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    sortButton,
                                    clearButton,
                                    addButton,
                                    sortLabel,
                                  ],
                                );
                              }

                              return Row(
                                children: [
                                  sortButton,
                                  clearButton,
                                  const SizedBox(width: 10),
                                  Expanded(child: sortLabel),
                                  const SizedBox(width: 10),
                                  addButton,
                                ],
                              );
                            },
                          ),
                        ),

                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 900;
                            return _buildDomainSelector(isWide: isWide);
                          },
                        ),

                        const SizedBox(height: 12),
                        _buildQuickFilterRow(),
                      ],
                    ),
                  ),
                ),

                // Tab Bar
                TabBar(
                  controller: _tabController,
                  indicatorColor: AppTheme.primary,
                  labelColor: AppTheme.primary,
                  unselectedLabelColor: AppTheme.textSecondary,
                  tabs: const [
                    Tab(text: "Active"),
                    Tab(text: "Completed"),
                  ],
                ),

                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildQuestList(activeQuests, isActive: true),
                      _buildQuestList(completedQuests, isActive: false),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: null,
      bottomNavigationBar: inSelection
          ? SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.cardBg.withValues(alpha: 0.98),
                  border: Border(
                    top: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 10,
                  spacing: 10,
                  children: [
                    Text(
                      '${_selectedQuestIds.length} selected',
                      style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w800),
                    ),
                    OutlinedButton.icon(
                      onPressed: _selectedQuestIds.isEmpty ? null : () => _bulkArchiveSelected(context),
                      icon: const Icon(LucideIcons.archive, size: 16),
                      label: const Text('Archive'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _selectedQuestIds.isEmpty ? null : () => _bulkChangeSkill(context),
                      icon: const Icon(LucideIcons.target, size: 16),
                      label: const Text('Skill'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _selectedQuestIds.isEmpty ? null : () => _bulkChangePriority(context),
                      icon: const Icon(LucideIcons.flame, size: 16),
                      label: const Text('Priority'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildQuickFilterRow() {
    final runningSelected = _statusFilter == 'running';
    final pausedSelected = _statusFilter == 'paused';

    return CyberCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          const Icon(LucideIcons.filter, size: 16, color: AppTheme.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PremiumFilterChip(
                  selected: runningSelected,
                  label: 'Running',
                  icon: LucideIcons.play,
                  tooltip: 'Show only missions with a running focus session.',
                  onSelected: (_) {
                    setState(() {
                      _statusFilter = runningSelected ? 'all' : 'running';
                    });
                    unawaited(_persistViewPrefs());
                  },
                ),
                PremiumFilterChip(
                  selected: pausedSelected,
                  label: 'Paused',
                  icon: LucideIcons.pause,
                  tooltip: 'Show only missions with a paused focus session.',
                  onSelected: (_) {
                    setState(() {
                      _statusFilter = pausedSelected ? 'all' : 'paused';
                    });
                    unawaited(_persistViewPrefs());
                  },
                ),
                PremiumFilterChip(
                  selected: _dueOnly,
                  label: 'Due',
                  icon: LucideIcons.calendarClock,
                  tooltip: 'Show missions due today (or overdue).',
                  onSelected: (_) {
                    setState(() => _dueOnly = !_dueOnly);
                    unawaited(_persistViewPrefs());
                  },
                ),
                PremiumFilterChip(
                  selected: _highPriorityOnly,
                  label: 'High priority',
                  icon: LucideIcons.flame,
                  tooltip: 'Show missions with priority A/S.',
                  onSelected: (_) {
                    setState(() => _highPriorityOnly = !_highPriorityOnly);
                    unawaited(_persistViewPrefs());
                  },
                ),
              ],
            ),
          ),
          if (_activeFilterCount > 0) ...[
            const SizedBox(width: 10),
            Text(
              '$_activeFilterCount',
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuestList(List<Quest> quests, {required bool isActive}) {
    final myDeviceId = ref.watch(deviceIdentityProvider).valueOrNull?.id;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;

        bool matchesDomain(Quest q, String domain) {
          final d = (q.domain ?? '').trim().toLowerCase();
          return d == domain;
        }

        final bodyQuests = quests.where((q) => matchesDomain(q, 'body')).toList(growable: false);
        final mindQuests = quests.where((q) => matchesDomain(q, 'mind')).toList(growable: false);
        final unassignedQuests = quests.where((q) {
          final d = (q.domain ?? '').trim().toLowerCase();
          return d.isEmpty || (d != 'body' && d != 'mind');
        }).toList(growable: false);

        List<Quest> displayQuests;
        switch (_domainView) {
          case 'body':
            displayQuests = bodyQuests;
            break;
          case 'mind':
            displayQuests = mindQuests;
            break;
          case 'all':
          default:
            displayQuests = quests;
            break;
        }

        if (displayQuests.isEmpty) {
          final emptyTitle = _domainView == 'body'
              ? 'No body missions found'
              : (_domainView == 'mind' ? 'No mind missions found' : 'No missions found');

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (constraints.maxHeight - 32).clamp(0.0, double.infinity)),
              child: Center(
                child: PremiumEmptyState(
                  icon: const Icon(LucideIcons.searchX),
                  title: emptyTitle,
                  message: 'Try clearing filters or adjusting your search.',
                  actions: [
                    OutlinedButton.icon(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _skillFilterId = null;
                          _statusFilter = 'all';
                          _difficultyFilter = 'all';
                          _priorityFilter = 'all';
                          _typeFilter = 'all';
                        });
                      },
                      icon: const Icon(LucideIcons.filterX, size: 16),
                      label: const Text('Clear filters'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        final presetDomain = (_domainView == 'body' || _domainView == 'mind') ? _domainView : null;
                        showMissionDialog(context, ref, presetDomain: presetDomain);
                      },
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('New mission'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.black,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final userStats = ref.read(userProvider);
        final focusState = userStats.focus;
        final questsById = <String, Quest>{
          for (final q in userStats.quests) q.id: q,
        };
        final blockingSession = focusState.openSessions.cast<FocusOpenSession?>().firstWhere(
          (s) => s != null && s.status != 'abandoned',
          orElse: () => null,
        );
        Quest? blockingQuest;
        if (blockingSession != null) {
          try {
            blockingQuest = userStats.quests.firstWhere((q) => q.id == blockingSession.questId);
          } catch (_) {}
        }

        final today = DateTime.now();

        ({List<Quest> today, List<Quest> extra}) splitByDate(List<Quest> source) {
          final todayList = <Quest>[];
          final extraList = <Quest>[];
          for (final q in source) {
            final startMs = q.startDateMs;
            if (startMs == null) {
              todayList.add(q);
              continue;
            }
            final dt = DateTime.fromMillisecondsSinceEpoch(startMs);
            if (_isSameDay(dt, today)) {
              todayList.add(q);
            } else {
              extraList.add(q);
            }
          }
          return (today: todayList, extra: extraList);
        }

        final splitDisplay = splitByDate(displayQuests);
        final todayMissions = splitDisplay.today;
        final extraMissions = splitDisplay.extra;

        bool isOverdue(Quest q) {
          if (q.dueDateMs == null) return false;
          final due = DateTime.fromMillisecondsSinceEpoch(q.dueDateMs!);
          final isPastDue = DateTime.now().isAfter(DateTime(due.year, due.month, due.day, 23, 59, 59));
          return isPastDue && (q.frequency ?? '').toLowerCase() != 'daily';
        }

        Widget buildBodyCommandCard() {
          final overdue = displayQuests.where(isOverdue).length;
          final todayCount = todayMissions.length;
          final extraCount = extraMissions.length;

          void create({String? title, String? desc}) {
            showMissionDialog(
              context,
              ref,
              presetDomain: 'body',
              presetTitle: title,
              presetDescription: desc,
            );
          }

          Widget metricPill(String label, String value, {Color? valueColor}) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.6)),
              ),
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.w700),
                  children: [
                    TextSpan(text: '$label '),
                    TextSpan(
                      text: value,
                      style: TextStyle(color: valueColor ?? AppTheme.textPrimary, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
            );
          }

          return CyberCard(
            padding: AppTheme.cardPaddingStandard,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.activity, size: 18, color: AppTheme.primary),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Body missions command deck',
                        style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _domainView = 'all'),
                      child: const Text('View all', style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    metricPill('Today', '$todayCount'),
                    metricPill('Scheduled', '$extraCount'),
                    metricPill('Overdue', '$overdue', valueColor: overdue > 0 ? Colors.redAccent : AppTheme.textPrimary),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => create(),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('New body mission'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Quick templates',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton(
                      onPressed: () => create(title: 'Walk 20 minutes', desc: 'Zone 2 pace. No excuses.'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                      child: const Text('Walk 20m'),
                    ),
                    OutlinedButton(
                      onPressed: () => create(title: 'Push-ups', desc: '3 sets. Stop 2 reps before failure.'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                      child: const Text('Push-ups'),
                    ),
                    OutlinedButton(
                      onPressed: () => create(title: 'Stretch & mobility', desc: '10 minutes: hips/hamstrings/shoulders.'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                      child: const Text('Mobility 10m'),
                    ),
                    OutlinedButton(
                      onPressed: () => create(title: 'Hydrate', desc: 'Drink water now. Then again in 1 hour.'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                      child: const Text('Hydrate'),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        final splitBody = splitByDate(bodyQuests);
        final splitMind = splitByDate(mindQuests);
        final splitUnassigned = splitByDate(unassignedQuests);

        final showAllWideSplit = isWide && _domainView == 'all' && (bodyQuests.isNotEmpty || mindQuests.isNotEmpty);
        final useInternalTwoCol = isWide && !showAllWideSplit;

        Widget buildSection(String title, List<Quest> list, {required bool useTwoCols}) {
      if (list.isEmpty) return const SizedBox();

      // Group sub-missions under their parent for display.
      final sectionById = <String, Quest>{
        for (final q in list) q.id: q,
      };
      final childrenByParent = <String, List<Quest>>{};
      for (final q in list) {
        final pid = q.parentQuestId;
        if (pid == null) continue;
        if (!sectionById.containsKey(pid)) continue;
        (childrenByParent[pid] ??= <Quest>[]).add(q);
      }

      // Preserve the existing ordering of [list] for top-level items.
      final topLevel = <Quest>[];
      for (final q in list) {
        final pid = q.parentQuestId;
        if (pid == null || !sectionById.containsKey(pid)) {
          topLevel.add(q);
        }
      }

      Widget buildQuestCardFor(
        Quest quest, {
        required EdgeInsets padding,
        required bool allowAddSubMission,
        required bool allowStart,
        required bool allowCompleteTap,
        String? titleOverride,
        bool allowOverdue = true,
      }) {
        FocusOpenSession? session;
        try {
          session = focusState.openSessions.firstWhere((s) => s.questId == quest.id);
        } catch (_) {}

        final status = session?.status;
        final isPaused = status == 'paused';
        final isRunning = status == 'running';
        final isAbandoned = status == 'abandoned';

        final ownedByOtherDevice =
          isRunning &&
          myDeviceId != null &&
          session?.deviceId != null &&
          session!.deviceId != myDeviceId;

        // NOTE: primary CTA logic (Start/Resume/Locked/etc.) is centralized in
        // MissionActionResolver so the list and details popup behave identically.

        String? statusLabel;
        Color? statusColor;
        if (isRunning) {
          if (ownedByOtherDevice) {
            statusLabel = 'RUNNING (OTHER DEVICE)';
            statusColor = Colors.lightBlueAccent;
          } else {
            statusLabel = 'RUNNING';
            statusColor = Colors.greenAccent;
          }
        } else if (isPaused) {
          statusLabel = 'PAUSED';
          statusColor = Colors.amberAccent;
        } else if (isAbandoned) {
          statusLabel = 'ABANDONED';
          statusColor = Colors.redAccent;
        }

        final primaryCta = MissionActionResolver.primaryCta(
          quest: quest,
          allowStart: allowStart,
          myDeviceId: myDeviceId,
          sessionForQuest: session,
          blockingSession: blockingSession,
        );

        final dueMs = quest.dueDateMs;
        bool showOverdue = false;
        if (allowOverdue && dueMs != null) {
          final due = DateTime.fromMillisecondsSinceEpoch(dueMs);
          final isPastDue = DateTime.now().isAfter(DateTime(due.year, due.month, due.day, 23, 59, 59));
          showOverdue = isPastDue && (quest.frequency ?? '').toLowerCase() != 'daily';
        }

        final selectionActive = isActive && _selectionMode;
        final selected = selectionActive && _selectedQuestIds.contains(quest.id);

        final onLongPress = isActive
            ? () {
                if (!_selectionMode) {
                  _enterSelectionModeWith(quest.id);
                } else {
                  _toggleSelected(quest.id);
                }
              }
            : null;

        return Padding(
          padding: padding,
          child: QuestCard(
            title: titleOverride ?? quest.title,
            description: quest.description,
            reward: quest.reward,
            progress: quest.progress,
            difficulty: quest.difficulty,
            statusLabel: statusLabel,
            statusColor: statusColor,
            showOverdue: showOverdue,
            overdueLabel: 'Past due',
            selectionMode: selectionActive,
            selected: selected,
            onLongPress: onLongPress,
            onDetails: selectionActive
                ? null
                : () {
              final hasChildren = (childrenByParent[quest.id]?.isNotEmpty ?? false);

              String? skillName;
              final skillId = quest.skillId;
              if (skillId != null) {
                final user = ref.read(userProvider);
                final idx = user.skills.indexWhere((s) => s.id == skillId);
                if (idx >= 0) {
                  skillName = user.skills[idx].title;
                }
              }

              unawaited(
                showMissionDetailsPanel(
                  context,
                  quest: quest,
                  history: focusState.history,
                  questsById: questsById,
                  rollupSubMissions: hasChildren,
                  skillName: skillName,
                ),
              );
            },
            onPlanSession: selectionActive
                ? null
                : isActive && !quest.completed && !isRunning && !isPaused
                ? () {
                    // Planning should not start a session; it just opens the
                    // Focus screen with this mission selected.
                    context.go('/focus?missionId=${quest.id}');
                  }
                : null,
            onAddSubMission: selectionActive
                ? null
                : isActive && allowAddSubMission && !quest.completed
                ? () => showMissionDialog(context, ref, parentQuestId: quest.id)
                : null,
            onComplete: selectionActive
                ? () => _toggleSelected(quest.id)
                : isActive && allowCompleteTap
                    ? () {
                        if (quest.progress < 100) {
                          context.push('/focus', extra: quest.id);
                        } else {
                          ref.read(userProvider.notifier).completeQuest(quest.id);
                        }
                      }
                    : null,
            onCompleteWithoutStarting: selectionActive
                ? null
                : isActive && allowCompleteTap && !quest.completed
                    ? () {
                        _handleCompleteWithoutStarting(
                          context: context,
                          quest: quest,
                          session: session,
                        );
                      }
                    : null,
            completeWithoutStartingLabel: 'Complete (no focus)',
            onEdit: selectionActive
                ? null
                : isActive
                    ? () => showMissionDialog(context, ref, quest: quest)
                    : null,
            onDelete: selectionActive ? null : () => _showDeleteConfirmation(context, quest.id),
            startLabel: primaryCta.label,
            startIcon: primaryCta.icon,
            onStart: selectionActive
                ? null
                : isActive && allowStart
                ? () {
                    switch (primaryCta.kind) {
                      case MissionPrimaryCtaKind.disabled:
                        if (primaryCta.disabledReason != null) {
                          AppToast.show(context, message: primaryCta.disabledReason!);
                        }
                        return;
                      case MissionPrimaryCtaKind.openBlockingMission:
                        final title = blockingQuest?.title ?? 'a mission';
                        AppToast.show(
                          context,
                          message: 'Finish/resume $title before starting another mission.',
                        );
                        final id = primaryCta.blockingQuestId;
                        if (id != null) {
                          context.go('/focus?missionId=$id');
                        }
                        return;
                      case MissionPrimaryCtaKind.takeoverAndOpenFocus:
                        final sid = primaryCta.sessionId;
                        if (sid != null) {
                          unawaited(ref.read(userProvider.notifier).continueOpenSessionOnThisDevice(sid));
                        }
                        context.go('/focus?missionId=${quest.id}');
                        return;
                      case MissionPrimaryCtaKind.openFocus:
                        context.go('/focus?missionId=${quest.id}');
                        return;
                      case MissionPrimaryCtaKind.startOrResumeAndOpenFocus:
                        final focusSettings = ref.read(userProvider).focus.settings;
                        ref.read(userProvider.notifier).updateFocusSettings(
                              focusSettings.copyWith(mode: 'stopwatch'),
                            );
                        unawaited(HapticsService.playStart(enabled: ref.read(userProvider).ui.hapticsEnabled));
                        final ok = ref.read(userProvider.notifier).startFocus(quest.id);
                        if (!ok) {
                          AppToast.show(
                            context,
                            message: 'You already have a paused/running mission.',
                          );
                          if (blockingSession != null) {
                            context.go('/focus?missionId=${blockingSession.questId}');
                          }
                          return;
                        }
                        context.go('/focus?missionId=${quest.id}');
                        return;
                    }
                  }
                : null,
            onAbandon: selectionActive
                ? null
                : isActive && session != null && (isPaused || isRunning)
                ? () {
                    final before = session!;
                    final beforeActiveId = focusState.activeSessionId;
                    unawaited(
                      _handleAbandonMission(
                        context: context,
                        session: before,
                        missionTitle: quest.title,
                        beforeActiveSessionId: beforeActiveId,
                        ownedByDeviceLabel: ownedByOtherDevice ? before.deviceLabel : null,
                        toastMessage: 'Mission abandoned.',
                      ),
                    );
                  }
                : null,
          ),
        );
      }

      final cards = <Widget>[];
      for (final quest in topLevel) {
        final hasChildrenAnywhere = userStats.quests.any((q) => q.parentQuestId == quest.id);
        cards.add(
          buildQuestCardFor(
            quest,
            padding: const EdgeInsets.only(bottom: 16.0),
            allowAddSubMission: quest.parentQuestId == null,
            allowStart: !hasChildrenAnywhere,
            allowCompleteTap: !hasChildrenAnywhere,
            allowOverdue: true,
          ),
        );

        final children = childrenByParent[quest.id];
        if (children == null || children.isEmpty) continue;
        for (final child in children) {
          final childHasKids = userStats.quests.any((q) => q.parentQuestId == child.id);
          cards.add(
            buildQuestCardFor(
              child,
              padding: const EdgeInsets.only(bottom: 16.0, left: 18.0),
              allowAddSubMission: false,
              allowStart: !childHasKids,
              allowCompleteTap: !childHasKids,
              titleOverride: '↳ ${child.title}',
              allowOverdue: false,
            ),
          );
        }
      }

      final sectionBody = useTwoCols
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cards.length; i += 2) cards[i],
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 1; i < cards.length; i += 2) cards[i],
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: cards,
            );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0, top: 8.0),
            child: Text(
              title,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, letterSpacing: 0.6),
            ),
          ),
          sectionBody,
        ],
      );
    }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
        if (isActive && blockingSession != null) ...[
          CyberCard(
            padding: AppTheme.cardPaddingStandard,
            child: Row(
              children: [
                Icon(
                  blockingSession.status == 'running' ? LucideIcons.play : LucideIcons.pause,
                  size: 16,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Active mission session',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        blockingQuest?.title ?? 'Mission',
                        style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        blockingSession.status == 'running'
                            ? 'Running — you can’t start another mission.'
                            : 'Paused — resume or abandon to start another mission.',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: () {
                    context.go('/focus?missionId=${blockingSession.questId}');
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textSecondary,
                    side: const BorderSide(color: AppTheme.borderColor),
                  ),
                  child: const Text('Open Focus'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: () {
                    final before = blockingSession;
                    final beforeActiveId = focusState.activeSessionId;
                    final title = blockingQuest?.title ?? 'Mission';
                    unawaited(
                      _handleAbandonMission(
                        context: context,
                        session: before,
                        missionTitle: title,
                        beforeActiveSessionId: beforeActiveId,
                        ownedByDeviceLabel: before.deviceLabel,
                        toastMessage: 'Mission abandoned. You can start a new one now.',
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                  ),
                  child: const Text('Abandon'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (isActive && _domainView == 'body') ...[
          buildBodyCommandCard(),
          const SizedBox(height: 16),
        ],

        if (isActive) ...[
          if (showAllWideSplit) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildSection('Body — Today', splitBody.today, useTwoCols: false),
                      buildSection('Body — Extra', splitBody.extra, useTwoCols: false),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildSection('Mind — Today', splitMind.today, useTwoCols: false),
                      buildSection('Mind — Extra', splitMind.extra, useTwoCols: false),
                    ],
                  ),
                ),
              ],
            ),
            if (unassignedQuests.isNotEmpty) ...[
              const SizedBox(height: 8),
              buildSection('Unassigned', splitUnassigned.today + splitUnassigned.extra, useTwoCols: false),
            ],
          ] else ...[
            buildSection('Today', todayMissions, useTwoCols: useInternalTwoCol),
            buildSection('Extra missions', extraMissions, useTwoCols: useInternalTwoCol),
          ],
          if (!showAllWideSplit && extraMissions.isEmpty) ...[
            const SizedBox(height: 10),
            CyberCard(
              padding: AppTheme.cardPaddingStandard,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.sparkles, size: 18, color: AppTheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'You’re caught up',
                          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'No extra missions scheduled beyond today. Add a new mission when you’re ready.',
                          style: TextStyle(color: AppTheme.textSecondary, height: 1.35),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              final presetDomain = (_domainView == 'body' || _domainView == 'mind') ? _domainView : null;
                              showMissionDialog(context, ref, presetDomain: presetDomain);
                            },
                            icon: const Icon(LucideIcons.plus, size: 16),
                            label: const Text('Create mission'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ] else ...[
          if (showAllWideSplit) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildSection('BODY — COMPLETED', bodyQuests, useTwoCols: false),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildSection('MIND — COMPLETED', mindQuests, useTwoCols: false),
                    ],
                  ),
                ),
              ],
            ),
            if (unassignedQuests.isNotEmpty) ...[
              const SizedBox(height: 8),
              buildSection('UNASSIGNED — COMPLETED', unassignedQuests, useTwoCols: false),
            ],
          ] else ...[
            buildSection('COMPLETED', displayQuests, useTwoCols: useInternalTwoCol),
          ],
        ],

        // Ensure the last card/buttons can scroll fully above the bottom navbar.
        SizedBox(height: 90 + MediaQuery.of(context).padding.bottom),
          ],
        );
      },
    );
  }

  // Mission create/edit uses shared dialog in lib/shared/widgets/mission_dialog.dart

  void _showDeleteConfirmation(BuildContext context, String questId) {
    final stats = ref.read(userProvider);
    Quest? quest;
    int? questIndex;

    final questsById = <String, Quest>{
      for (final q in stats.quests) q.id: q,
    };
    final indicesById = <String, int>{
      for (final entry in stats.quests.asMap().entries) entry.value.id: entry.key,
    };

    Set<String> descendantIds() {
      final ids = <String>{questId};
      bool added = true;
      while (added) {
        added = false;
        for (final q in stats.quests) {
          final p = q.parentQuestId;
          if (p != null && ids.contains(p) && !ids.contains(q.id)) {
            ids.add(q.id);
            added = true;
          }
        }
      }
      return ids;
    }
    try {
      questIndex = stats.quests.indexWhere((q) => q.id == questId);
      if (questIndex != -1) quest = stats.quests[questIndex];
    } catch (_) {}

    final idsToDelete = descendantIds();
    final questsToRestore = idsToDelete.map((id) => questsById[id]).whereType<Quest>().toList(growable: false);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text(
          'Delete Mission',
          style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Are you sure you want to delete this mission? This action cannot be undone.',
          style: TextStyle(color: AppTheme.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              ref.read(userProvider.notifier).deleteQuest(questId);
              Navigator.pop(context);

              if (quest != null) {
                final toastContext = this.context;
                AppToast.show(
                  toastContext,
                  message: questsToRestore.length > 1
                      ? 'Deleted “${quest.title}” (+${questsToRestore.length - 1} sub-mission${questsToRestore.length - 1 == 1 ? '' : 's'}).'
                      : 'Deleted “${quest.title}”.',
                  actionLabel: 'Undo',
                  onAction: () {
                    // Restore in descending index order so insertions don't shift
                    // positions of later items.
                    final sorted = List<Quest>.from(questsToRestore)
                      ..sort((a, b) => (indicesById[b.id] ?? 0).compareTo(indicesById[a.id] ?? 0));
                    for (final q in sorted) {
                      ref.read(userProvider.notifier).restoreQuest(q, index: indicesById[q.id]);
                    }
                  },
                  duration: const Duration(seconds: 8),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
