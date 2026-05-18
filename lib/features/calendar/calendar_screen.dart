import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../config/theme.dart';
import '../../shared/models/quest.dart';
import '../../shared/models/user_event.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/india_festival_service.dart';
import '../../shared/services/lunar_calendar_service.dart';
import '../../shared/services/online_festival_calendar_service.dart';
import '../../shared/services/event_mission_preset_service.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/calendar_event_card.dart';
import '../../shared/widgets/mission_dialog.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/cyber_icon_button.dart';
import '../../shared/widgets/premium_chip.dart';
import 'widgets/calendar_event_dialog.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _focusedDay;
  DateTime? _selectedDay;

  late final IndiaFestivalService _festivalService;

  // Filter chips.
  bool _showLocal = true;
  bool _showOnline = true;
  bool _showFestivals = true;
  bool _showQuests = true;

  List<OnlineCalendarLink> _onlineLinks = const [];
  List<OnlineFestivalInstance> _onlineEvents = const [];
  int? _onlineEventsYear;
  bool _refreshingOnlineCalendars = false;

  @override
  void initState() {
    super.initState();
    _focusedDay = DateTime.now();
    _selectedDay = DateTime(_focusedDay.year, _focusedDay.month, _focusedDay.day);

    _festivalService = IndiaFestivalService(LunarCalendarService());

    _loadOnlineCalendars();
  }

  Future<void> _loadOnlineCalendars() async {
    // One-time default integration (won't overwrite user settings).
    await OnlineFestivalCalendarService.instance.ensureDefaultIndiaHolidaysLinked();

    final links = await OnlineFestivalCalendarService.instance.getLinks();
    if (!mounted) return;
    setState(() {
      _onlineLinks = links;
    });

    await _loadOnlineEventsForYear(_focusedDay.year);

    // Best-effort prefetch for next year (cached by service).
    if (_focusedDay.month == 1) {
      OnlineFestivalCalendarService.instance.forYearForEnabledLinks(year: _focusedDay.year + 1);
    }
  }

  Future<void> _loadOnlineEventsForYear(int year) async {
    final events = await OnlineFestivalCalendarService.instance.forYearForEnabledLinks(year: year);
    if (!mounted) return;
    if (_focusedDay.year != year) return;

    final combined = [...events];
    combined.sort((a, b) {
      final c = a.localDay.compareTo(b.localDay);
      if (c != 0) return c;
      return a.title.compareTo(b.title);
    });

    setState(() {
      _onlineEvents = combined;
      _onlineEventsYear = year;
    });
  }

  Future<void> _refreshOnlineCalendarsNow({OnlineCalendarLink? only}) async {
    if (_refreshingOnlineCalendars) return;
    final year = _focusedDay.year;

    final targets = only != null
        ? [only]
        : _onlineLinks.where((l) => l.enabled).toList();
    if (targets.isEmpty) {
      AppToast.show(context, message: 'No enabled online calendars to refresh.');
      return;
    }

    setState(() => _refreshingOnlineCalendars = true);
    AppToast.show(
      context,
      message: 'Refreshing online calendars...',
      duration: const Duration(seconds: 2),
    );

    try {
      if (only == null) {
        await OnlineFestivalCalendarService.instance.refreshYearForEnabledLinks(year: year);
      } else {
        await OnlineFestivalCalendarService.instance.refreshYear(year: year, icsUrl: only.url);
      }

      await _loadOnlineEventsForYear(year);
      if (!mounted) return;
      AppToast.show(context, message: 'Online calendars updated.', duration: const Duration(seconds: 3));
    } catch (_) {
      if (!mounted) return;
      AppToast.show(context, message: 'Couldn\'t refresh online calendars right now.', duration: const Duration(seconds: 4));
    } finally {
      if (mounted) setState(() => _refreshingOnlineCalendars = false);
    }
  }

  Future<void> _openOnlineCalendarDialog({OnlineCalendarLink? existing}) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final urlController = TextEditingController(text: existing?.url ?? '');
    var errorText = '';

    final res = await showDialog<String?>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setLocalState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              title: Text(
                existing == null ? 'Add online calendar' : 'Edit online calendar',
                style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Name', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameController,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: AppTheme.background,
                        border: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.borderColor)),
                      ),
                      onChanged: (_) {
                        if (errorText.isNotEmpty) setLocalState(() => errorText = '');
                      },
                    ),
                    const SizedBox(height: 12),
                    const Text('ICS URL', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: urlController,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'https://.../calendar.ics',
                        errorText: errorText.isEmpty ? null : errorText,
                        filled: true,
                        fillColor: AppTheme.background,
                        border: const OutlineInputBorder(borderSide: BorderSide(color: AppTheme.borderColor)),
                      ),
                      onChanged: (_) {
                        if (errorText.isNotEmpty) setLocalState(() => errorText = '');
                      },
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Privacy note: this is read-only. The app only downloads the ICS feed and does not upload your personal events.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.3),
                    ),
                  ],
                ),
              ),
              actions: [
                if (existing != null)
                  TextButton(
                    onPressed: () => Navigator.pop(context, '__DELETE__'),
                    child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context, null),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () {
                    final name = nameController.text.trim();
                    final url = urlController.text.trim();
                    if (name.isEmpty) {
                      setLocalState(() => errorText = 'Name is required');
                      return;
                    }
                    final uri = Uri.tryParse(url);
                    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
                      setLocalState(() => errorText = 'Please enter a valid http/https URL');
                      return;
                    }
                    Navigator.pop(context, '__SAVE__');
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    urlController.dispose();

    if (!mounted) return;
    if (res == null) return;

    if (res == '__DELETE__' && existing != null) {
      await OnlineFestivalCalendarService.instance.deleteLink(existing.id);
      await _loadOnlineCalendars();
      return;
    }

    if (res == '__SAVE__') {
      final name = nameController.text.trim();
      final url = urlController.text.trim();

      if (existing == null) {
        await OnlineFestivalCalendarService.instance.addLink(name: name, url: url, enabled: true);
      } else {
        await OnlineFestivalCalendarService.instance.upsertLink(
          existing.copyWith(name: name, url: url),
        );
      }

      await _loadOnlineCalendars();
    }
  }

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  bool _isTypeEnabled(_CalendarItemType type) {
    switch (type) {
      case _CalendarItemType.onlineEvent:
        return _showOnline;
      case _CalendarItemType.festival:
        return _showFestivals;
      case _CalendarItemType.userEvent:
        return _showLocal;
      case _CalendarItemType.missionStart:
      case _CalendarItemType.missionDue:
        return _showQuests;
    }
  }

  List<_CalendarItem> _applyFilters(List<_CalendarItem> items) {
    return items.where((i) => _isTypeEnabled(i.type)).toList(growable: false);
  }

  void _setFilter({
    bool? local,
    bool? online,
    bool? festivals,
    bool? quests,
  }) {
    final nextLocal = local ?? _showLocal;
    final nextOnline = online ?? _showOnline;
    final nextFestivals = festivals ?? _showFestivals;
    final nextQuests = quests ?? _showQuests;

    // Keep at least one filter enabled.
    if (!nextLocal && !nextOnline && !nextFestivals && !nextQuests) return;

    setState(() {
      _showLocal = nextLocal;
      _showOnline = nextOnline;
      _showFestivals = nextFestivals;
      _showQuests = nextQuests;
    });
  }

  List<_CalendarItem> _itemsForDay({
    required DateTime day,
    required List<UserEvent> userEvents,
    required List<Quest> quests,
    required List<OnlineFestivalInstance> onlineEvents,
    required List<FestivalInstance> festivals,
  }) {
    final key = _dayKey(day);

    final out = <_CalendarItem>[];

    for (final e in onlineEvents) {
      if (_dayKey(e.localDay) != key) continue;
      out.add(_CalendarItem(
        type: _CalendarItemType.onlineEvent,
        title: e.title,
        subtitle: e.subtitle,
      ));
    }

    for (final f in festivals) {
      if (_dayKey(f.localDay) != key) continue;
      out.add(_CalendarItem(
        type: _CalendarItemType.festival,
        title: f.title,
        subtitle: f.subtitle,
      ));
    }

    for (final q in quests) {
      if (q.completed) continue;
      if (q.startDateMs != null) {
        final start = _dayStart(DateTime.fromMillisecondsSinceEpoch(q.startDateMs!));
        if (_dayKey(start) == key) {
          out.add(_CalendarItem(
            type: _CalendarItemType.missionStart,
            title: q.title,
            subtitle: 'Mission starts',
            questId: q.id,
          ));
        }
      }
      if (q.dueDateMs != null) {
        final due = _dayStart(DateTime.fromMillisecondsSinceEpoch(q.dueDateMs!));
        if (_dayKey(due) == key) {
          out.add(_CalendarItem(
            type: _CalendarItemType.missionDue,
            title: q.title,
            subtitle: 'Mission due',
            questId: q.id,
          ));
        }
      }
    }

    for (final e in userEvents) {
      if (!e.occursOnDay(day)) continue;

      final repeatLabel = switch (e.frequency) {
        UserEventFrequency.none => null,
        UserEventFrequency.daily => 'Repeats daily',
        UserEventFrequency.weekly => 'Repeats weekly',
        UserEventFrequency.monthly => 'Repeats monthly',
        UserEventFrequency.yearly => 'Repeats yearly',
      };

      final occurrence = e.occurrenceStartAtForDay(day);
      final base = e.allDay
          ? 'All-day event'
          : _formatTime(occurrence);
      final subtitle = repeatLabel == null ? base : '$base • $repeatLabel';

      out.add(_CalendarItem(
        type: _CalendarItemType.userEvent,
        title: e.title,
        subtitle: subtitle,
        userEvent: e,
      ));
    }

    // Sort: online items first, then events, then missions.
    out.sort((a, b) => a.type.index.compareTo(b.type.index));
    return out;
  }

  int _markerCountForDay({
    required DateTime day,
    required List<UserEvent> userEvents,
    required List<Quest> quests,
    required List<OnlineFestivalInstance> onlineEvents,
    required List<FestivalInstance> festivals,
  }) {
    final items = _applyFilters(
      _itemsForDay(
        day: day,
        userEvents: userEvents,
        quests: quests,
        onlineEvents: onlineEvents,
        festivals: festivals,
      ),
    );
    return items.length;
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$mo-$d ${_formatTime(dt)}';
  }

  @override
  Widget build(BuildContext context) {
    final userStats = ref.watch(userProvider);

    final selected = _selectedDay ?? _dayStart(_focusedDay);

    final festivalsForSelectedMonth = _festivalService.forMonth(selected);
    final festivalsForFocusedMonth = _festivalService.forMonth(_focusedDay);

    final onlineEvents = _onlineEventsYear == _focusedDay.year ? _onlineEvents : const <OnlineFestivalInstance>[];

    final allItems = _itemsForDay(
      day: selected,
      userEvents: userStats.userEvents,
      quests: userStats.quests,
      onlineEvents: onlineEvents,
      festivals: festivalsForSelectedMonth,
    );
    final items = _applyFilters(allItems);

    final itemsByDayKey = <int, int>{};

    // Precompute counts for markers (current month range).
    final first = DateTime(_focusedDay.year, _focusedDay.month, 1);
    final last = DateTime(_focusedDay.year, _focusedDay.month + 1, 0);
    for (var d = _dayStart(first); !d.isAfter(last); d = d.add(const Duration(days: 1))) {
      final count = _markerCountForDay(
        day: d,
        userEvents: userStats.userEvents,
        quests: userStats.quests,
        onlineEvents: onlineEvents,
        festivals: festivalsForFocusedMonth,
      );
      if (count > 0) itemsByDayKey[_dayKey(d)] = count;
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/'),
        ),
        title: const Text('Calendar', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          const AiInboxBellAction(),
          CyberIconButton.icon(
            tooltip: 'Add event',
            iconData: LucideIcons.plus,
            emphasized: true,
            onPressed: () => showCalendarEventDialog(context, ref, initialDay: selected),
          ),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 96),
          child: PageContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: TableCalendar(
                    firstDay: DateTime.utc(2020, 1, 1),
                    lastDay: DateTime.utc(2100, 12, 31),
                    focusedDay: _focusedDay,
                    selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                    onDaySelected: (selectedDay, focusedDay) {
                      setState(() {
                        _selectedDay = _dayStart(selectedDay);
                        _focusedDay = focusedDay;
                      });
                    },
                    onPageChanged: (focusedDay) {
                      setState(() {
                        _focusedDay = focusedDay;
                      });

                      if (_onlineEventsYear != focusedDay.year) {
                        _loadOnlineEventsForYear(focusedDay.year);
                      }
                    },
                    calendarStyle: CalendarStyle(
                      todayDecoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                      ),
                      selectedDecoration: const BoxDecoration(
                        color: AppTheme.primary,
                        shape: BoxShape.circle,
                      ),
                      selectedTextStyle: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800),
                      weekendTextStyle: const TextStyle(color: AppTheme.textSecondary),
                      defaultTextStyle: const TextStyle(color: AppTheme.textPrimary),
                      outsideTextStyle: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.5)),
                    ),
                    headerStyle: const HeaderStyle(
                      formatButtonVisible: false,
                      titleCentered: true,
                      leftChevronIcon: Icon(LucideIcons.chevronLeft, color: AppTheme.textSecondary, size: 18),
                      rightChevronIcon: Icon(LucideIcons.chevronRight, color: AppTheme.textSecondary, size: 18),
                      titleTextStyle: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                    ),
                    calendarBuilders: CalendarBuilders(
                      markerBuilder: (context, day, events) {
                        final k = _dayKey(day);
                        final count = itemsByDayKey[k] ?? 0;
                        if (count <= 0) return null;

                        return Positioned(
                          bottom: 1,
                          child: Container(
                            width: 18,
                            height: 6,
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 520;

                          final toggles = Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CyberIconButton.icon(
                                    tooltip: 'Add online calendar',
                                    iconData: LucideIcons.plus,
                                    onPressed: () => _openOnlineCalendarDialog(),
                                  ),
                                  const SizedBox(width: 8),
                                  CyberIconButton.icon(
                                    tooltip: 'Refresh enabled calendars',
                                    iconData: LucideIcons.refreshCcw,
                                    onPressed: _refreshingOnlineCalendars ? null : () => _refreshOnlineCalendarsNow(),
                                  ),
                                ],
                              ),
                              if (_onlineLinks.isEmpty)
                                const Text(
                                  'No online calendars linked',
                                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                )
                              else
                                ..._onlineLinks.map(
                                  (l) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppTheme.background.withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Switch(
                                          value: l.enabled,
                                          onChanged: (v) async {
                                            await OnlineFestivalCalendarService.instance.upsertLink(l.copyWith(enabled: v));
                                            await _loadOnlineCalendars();
                                          },
                                          activeThumbColor: AppTheme.primary,
                                        ),
                                        const SizedBox(width: 6),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(maxWidth: 220),
                                          child: Text(
                                            l.name,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          tooltip: 'Edit',
                                          icon: const Icon(LucideIcons.pencil, size: 16, color: AppTheme.textSecondary),
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          onPressed: () => _openOnlineCalendarDialog(existing: l),
                                        ),
                                        const SizedBox(width: 10),
                                        IconButton(
                                          tooltip: 'Refresh',
                                          icon: Icon(
                                            LucideIcons.refreshCcw,
                                            size: 16,
                                            color: _refreshingOnlineCalendars
                                                ? AppTheme.textSecondary.withValues(alpha: 0.5)
                                                : AppTheme.textSecondary,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          onPressed: _refreshingOnlineCalendars ? null : () => _refreshOnlineCalendarsNow(only: l),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          );

                          final dateText = Text(
                            '${selected.year}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                          );

                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    const Icon(LucideIcons.calendarDays, color: AppTheme.primary, size: 18),
                                    const SizedBox(width: 10),
                                    Expanded(child: dateText),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                toggles,
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: () => showCalendarEventDialog(context, ref, initialDay: selected),
                                    child: const Text('Add event'),
                                  ),
                                ),
                              ],
                            );
                          }

                          return Row(
                            children: [
                              const Icon(LucideIcons.calendarDays, color: AppTheme.primary, size: 18),
                              const SizedBox(width: 10),
                              Expanded(child: dateText),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: toggles,
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => showCalendarEventDialog(context, ref, initialDay: selected),
                                child: const Text('Add event'),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),

                      // Filter chips: Local / Online / Festivals / Quests
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          PremiumFilterChip(
                            selected: _showLocal,
                            label: 'Local',
                            icon: LucideIcons.bookmark,
                            tooltip: 'Your own events',
                            onSelected: (v) => _setFilter(local: v),
                          ),
                          PremiumFilterChip(
                            selected: _showOnline,
                            label: 'Online',
                            icon: LucideIcons.sparkles,
                            tooltip: 'Linked online calendars (ICS)',
                            onSelected: (v) => _setFilter(online: v),
                          ),
                          PremiumFilterChip(
                            selected: _showFestivals,
                            label: 'Festivals',
                            icon: LucideIcons.sun,
                            tooltip: 'Offline auto festivals (India)',
                            onSelected: (v) => _setFilter(festivals: v),
                          ),
                          PremiumFilterChip(
                            selected: _showQuests,
                            label: 'Quests',
                            icon: LucideIcons.flag,
                            tooltip: 'Mission start/due dates',
                            onSelected: (v) => _setFilter(quests: v),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),
                      if (items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            allItems.isEmpty ? 'No items for this day yet.' : 'No items match the current filters.',
                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                          ),
                        )
                      else
                        ...items.map((i) => _buildItemTile(context, i, selectedDay: selected)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItemTile(BuildContext context, _CalendarItem item, {required DateTime selectedDay}) {
    IconData icon;
    Color color;
    VoidCallback? onTap;
    Widget? trailing;

    final canCreateMission = item.type == _CalendarItemType.userEvent
        || item.type == _CalendarItemType.festival
        || item.type == _CalendarItemType.onlineEvent;

    switch (item.type) {
      case _CalendarItemType.onlineEvent:
        icon = LucideIcons.sparkles;
        color = Colors.amberAccent;
        break;
      case _CalendarItemType.festival:
        icon = LucideIcons.sun;
        color = Colors.orangeAccent;
        break;
      case _CalendarItemType.userEvent:
        icon = LucideIcons.bookmark;
        color = AppTheme.primary;
        if (item.userEvent != null) {
            onTap = () => showCalendarEventDialog(
              context,
              ref,
              initialDay: DateTime.fromMillisecondsSinceEpoch(item.userEvent!.startAtMs),
              existing: item.userEvent,
            );
        }
        break;
      case _CalendarItemType.missionStart:
        icon = LucideIcons.flag;
        color = Colors.greenAccent;
        onTap = () => context.go('/quests');
        break;
      case _CalendarItemType.missionDue:
        icon = LucideIcons.alarmClock;
        color = Colors.redAccent;
        onTap = () => context.go('/quests');
        break;
    }

    if (item.type == _CalendarItemType.userEvent && item.userEvent != null) {
      trailing = PopupMenuButton<String>(
        icon: const Icon(LucideIcons.moreVertical, size: 18, color: AppTheme.textSecondary),
        onSelected: (v) {
          if (v == 'edit') {
            showCalendarEventDialog(
              context,
              ref,
              initialDay: DateTime.fromMillisecondsSinceEpoch(item.userEvent!.startAtMs),
              existing: item.userEvent,
            );
          } else if (v == 'delete') {
            ref.read(userProvider.notifier).deleteUserEvent(item.userEvent!.id);
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      );
    } else if ((item.type == _CalendarItemType.missionDue || item.type == _CalendarItemType.missionStart) && item.questId != null) {
      trailing = IconButton(
        tooltip: 'Open missions',
        onPressed: () => context.go('/quests'),
        icon: const Icon(LucideIcons.externalLink, size: 18, color: AppTheme.textSecondary),
      );
    }

    if (canCreateMission) {
      final createButton = IconButton(
        tooltip: 'Focus plan for event',
        onPressed: () {
          String? timeLabel;
          String? notes;
          if (item.type == _CalendarItemType.userEvent && item.userEvent != null) {
            final e = item.userEvent!;
            if (e.allDay) {
              timeLabel = 'All day';
            } else {
              timeLabel = _formatTime(e.occurrenceStartAtForDay(selectedDay));
            }
            notes = e.notes;
          }

          final preset = EventMissionPresetService.build(
            eventTitle: item.title,
            eventDay: selectedDay,
            eventTimeLabel: timeLabel,
            subtitle: item.subtitle,
            notes: notes,
          );

          showMissionDialog(
            context,
            ref,
            presetTitle: preset.title,
            presetDescription: preset.description,
            presetStartDateMs: preset.startDateMs,
            presetDueDateMs: preset.dueDateMs,
          );
        },
        icon: const Icon(LucideIcons.target, size: 18, color: AppTheme.textSecondary),
      );

      trailing = trailing == null
          ? createButton
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                createButton,
                trailing,
              ],
            );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CalendarEventCard(
        icon: icon,
        accentColor: color,
        title: item.title,
        subtitle: item.subtitle,
        notes: item.userEvent?.notes,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }

  // Legacy inline dialog kept for reference; UI entrypoints now use the premium dialog.
  // ignore: unused_element
  Future<void> _openEventDialog({
    required DateTime initialDay,
    UserEvent? existing,
  }) async {
    final now = DateTime.now();
    final notificationSettings = ref.read(userProvider).focus.settings.notifications;

    DateTime day = _dayStart(initialDay);
    TimeOfDay time = TimeOfDay(hour: now.hour, minute: (now.minute ~/ 5) * 5);

    final title = TextEditingController(text: existing?.title ?? '');
    final notes = TextEditingController(text: existing?.notes ?? '');

    bool allDay = existing?.allDay ?? true;
    bool remind = existing?.remind ?? false;
    int remindMinutesBefore = existing?.remindMinutesBefore ?? 0;
    int? allDayReminderMinutesSinceMidnight = existing?.allDayReminderMinutesSinceMidnight;
    UserEventFrequency frequency = existing?.frequency ?? UserEventFrequency.none;

    _RepeatEndMode repeatEndMode = _RepeatEndMode.never;
    int repeatEndCount = max(1, existing?.repeatEndCount ?? 10);
    DateTime? repeatEndDay = existing?.repeatEndAtMs == null
        ? null
        : _dayStart(DateTime.fromMillisecondsSinceEpoch(existing!.repeatEndAtMs!));

    if (frequency != UserEventFrequency.none) {
      if (existing?.repeatEndCount != null) {
        repeatEndMode = _RepeatEndMode.afterCount;
      } else if (existing?.repeatEndAtMs != null) {
        repeatEndMode = _RepeatEndMode.onDate;
      }
    }

    if (existing != null) {
      final startAt = DateTime.fromMillisecondsSinceEpoch(existing.startAtMs);
      day = _dayStart(startAt);
      time = TimeOfDay(hour: startAt.hour, minute: startAt.minute);
    }

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            String dayLabel(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

            Future<void> pickDay() async {
              final picked = await showDatePicker(
                context: context,
                initialDate: day,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (picked == null) return;
              setState(() => day = _dayStart(picked));
            }

            Future<void> pickTime() async {
              final picked = await showTimePicker(context: context, initialTime: time);
              if (picked == null) return;
              setState(() => time = picked);
            }

            Future<void> pickRepeatEndDay() async {
              final initial = repeatEndDay ?? day;
              final picked = await showDatePicker(
                context: context,
                initialDate: initial,
                firstDate: day,
                lastDate: DateTime(2100),
              );
              if (picked == null) return;
              setState(() => repeatEndDay = _dayStart(picked));
            }

            Future<void> pickAllDayReminderTime() async {
              final cur = allDayReminderMinutesSinceMidnight;
              final initialTime = cur == null
                  ? TimeOfDay(hour: notificationSettings.eventReminderHour.clamp(0, 23), minute: 0)
                  : TimeOfDay(hour: cur ~/ 60, minute: cur % 60);

              final picked = await showTimePicker(context: context, initialTime: initialTime);
              if (picked == null) return;
              setState(() {
                allDayReminderMinutesSinceMidnight = picked.hour * 60 + picked.minute;
              });
            }

            DateTime? computeNextReminderPreview() {
              if (!remind) return null;

              final trimmedLocal = title.text.trim();

              final startAt = allDay
                  ? DateTime(day.year, day.month, day.day)
                  : DateTime(day.year, day.month, day.day, time.hour, time.minute);

              final tmp = UserEvent(
                id: existing?.id ?? 'preview',
                title: trimmedLocal.isEmpty ? 'Event' : trimmedLocal,
                notes: null,
                startAtMs: startAt.millisecondsSinceEpoch,
                allDay: allDay,
                remind: true,
                remindMinutesBefore: remindMinutesBefore,
                allDayReminderMinutesSinceMidnight: allDay ? allDayReminderMinutesSinceMidnight : null,
                frequency: frequency,
                repeatEndCount: (frequency == UserEventFrequency.none)
                    ? null
                    : (repeatEndMode == _RepeatEndMode.afterCount ? repeatEndCount : null),
                repeatEndAtMs: (frequency == UserEventFrequency.none)
                    ? null
                    : (repeatEndMode == _RepeatEndMode.onDate ? repeatEndDay?.millisecondsSinceEpoch : null),
              );

              final nextOcc = tmp.nextOccurrenceStartAt(DateTime.now());
              if (nextOcc == null) return null;

              DateTime base;
              if (tmp.allDay) {
                final mins = tmp.allDayReminderMinutesSinceMidnight;
                if (mins != null) {
                  base = DateTime(nextOcc.year, nextOcc.month, nextOcc.day, mins ~/ 60, mins % 60);
                } else {
                  base = DateTime(nextOcc.year, nextOcc.month, nextOcc.day, notificationSettings.eventReminderHour.clamp(0, 23), 0);
                }
              } else {
                base = nextOcc;
              }

              final when = base.subtract(Duration(minutes: remindMinutesBefore.clamp(0, 7 * 24 * 60)));
              return when;
            }

            final trimmed = title.text.trim();
            final canSave = trimmed.isNotEmpty;

            final preview = computeNextReminderPreview();

            String minutesLabel(int minutes) {
              if (minutes <= 0) return 'At time';
              if (minutes < 60) return '${minutes}m before';
              if (minutes % 60 == 0 && minutes < 24 * 60) return '${minutes ~/ 60}h before';
              if (minutes % (24 * 60) == 0) return '${minutes ~/ (24 * 60)}d before';
              final h = minutes / 60.0;
              return '${h.toStringAsFixed(1)}h before';
            }

            const presetOffsets = <int>[0, 5, 10, 15, 30, 45, 60, 120, 180, 360, 720, 1440, 2880];

            final perEventAllDayTimeEnabled = allDay && (allDayReminderMinutesSinceMidnight != null);

            final notificationsOk = notificationSettings.enabled && notificationSettings.eventReminder;

            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      existing == null ? 'Add event' : 'Edit event',
                      style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: AppTheme.textSecondary),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Title', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: title,
                        style: const TextStyle(color: AppTheme.textPrimary),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          filled: true,
                          fillColor: AppTheme.background,
                          border: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.borderColor)),
                        ),
                      ),
                      const SizedBox(height: 12),

                      const Text('Notes (optional)', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: notes,
                        style: const TextStyle(color: AppTheme.textPrimary),
                        maxLines: 3,
                        decoration: const InputDecoration(
                          filled: true,
                          fillColor: AppTheme.background,
                          border: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.borderColor)),
                        ),
                      ),
                      const SizedBox(height: 12),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: pickDay,
                              icon: const Icon(LucideIcons.calendar, size: 16),
                              label: Text(dayLabel(day)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: allDay ? null : pickTime,
                              icon: const Icon(LucideIcons.clock, size: 16),
                              label: Text(allDay ? 'All day' : time.format(context)),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),
                      SwitchListTile(
                        value: allDay,
                        onChanged: (v) {
                          setState(() {
                            allDay = v;
                            if (!allDay) {
                              allDayReminderMinutesSinceMidnight = null;
                            }
                          });
                        },
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('All-day', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),

                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Text('Repeat:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                          const SizedBox(width: 10),
                          DropdownButton<UserEventFrequency>(
                            value: frequency,
                            dropdownColor: AppTheme.background,
                            items: const [
                              DropdownMenuItem(value: UserEventFrequency.none, child: Text('Never')),
                              DropdownMenuItem(value: UserEventFrequency.daily, child: Text('Daily')),
                              DropdownMenuItem(value: UserEventFrequency.weekly, child: Text('Weekly')),
                              DropdownMenuItem(value: UserEventFrequency.monthly, child: Text('Monthly')),
                              DropdownMenuItem(value: UserEventFrequency.yearly, child: Text('Yearly')),
                            ],
                            onChanged: (v) {
                              setState(() {
                                frequency = v ?? UserEventFrequency.none;
                                if (frequency == UserEventFrequency.none) {
                                  repeatEndMode = _RepeatEndMode.never;
                                  repeatEndDay = null;
                                }
                              });
                            },
                          ),
                        ],
                      ),

                      const SizedBox(height: 4),
                      SwitchListTile(
                        value: remind,
                        onChanged: (v) => setState(() => remind = v),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Remind me', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: const Text('Requires Notifications + Event reminders enabled.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                      ),
                      if (remind)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!notificationsOk)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppTheme.background.withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
                                  ),
                                  child: const Text(
                                    'Reminders are currently disabled in Settings. You can still configure this event, but no notification will be scheduled until enabled.',
                                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.3),
                                  ),
                                ),
                              ),

                            const Text('Reminder offset', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                for (final m in presetOffsets)
                                  ChoiceChip(
                                    label: Text(minutesLabel(m)),
                                    selected: remindMinutesBefore == m,
                                    selectedColor: AppTheme.primary,
                                    labelStyle: TextStyle(
                                      color: remindMinutesBefore == m ? Colors.black : AppTheme.textPrimary,
                                      fontWeight: remindMinutesBefore == m ? FontWeight.w800 : FontWeight.w500,
                                      fontSize: 12,
                                    ),
                                    onSelected: (_) => setState(() => remindMinutesBefore = m),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const Text('Custom (minutes):', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 110,
                                  child: TextField(
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(color: AppTheme.textPrimary),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      filled: true,
                                      fillColor: AppTheme.background,
                                      border: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.borderColor)),
                                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    ),
                                    onChanged: (v) {
                                      final parsed = int.tryParse(v.trim());
                                      if (parsed == null) return;
                                      setState(() => remindMinutesBefore = parsed.clamp(0, 7 * 24 * 60));
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '(currently: ${minutesLabel(remindMinutesBefore)})',
                                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                ),
                              ],
                            ),

                            if (allDay)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('All-day reminder time', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: perEventAllDayTimeEnabled ? pickAllDayReminderTime : null,
                                            icon: const Icon(LucideIcons.alarmClock, size: 16),
                                            label: Text(
                                              perEventAllDayTimeEnabled
                                                  ? _formatTime(DateTime(2000, 1, 1, allDayReminderMinutesSinceMidnight! ~/ 60, allDayReminderMinutesSinceMidnight! % 60))
                                                  : 'Uses global (${notificationSettings.eventReminderHour.toString().padLeft(2, '0')}:00)',
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: SwitchListTile(
                                            value: perEventAllDayTimeEnabled,
                                            onChanged: (v) {
                                              setState(() {
                                                if (v) {
                                                  allDayReminderMinutesSinceMidnight = notificationSettings.eventReminderHour.clamp(0, 23) * 60;
                                                } else {
                                                  allDayReminderMinutesSinceMidnight = null;
                                                }
                                              });
                                            },
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text('Per-event time', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                            if (preview != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  preview.isBefore(DateTime.now())
                                      ? 'Next reminder time is in the past (won\'t schedule): ${_formatDateTime(preview)}'
                                      : 'Next reminder: ${_formatDateTime(preview)}',
                                  style: TextStyle(
                                    color: preview.isBefore(DateTime.now()) ? Colors.amberAccent : AppTheme.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                          ],
                        ),

                      const SizedBox(height: 8),
                      if (frequency != UserEventFrequency.none)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Ends', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                DropdownButton<_RepeatEndMode>(
                                  value: repeatEndMode,
                                  dropdownColor: AppTheme.background,
                                  items: const [
                                    DropdownMenuItem(value: _RepeatEndMode.never, child: Text('Never')),
                                    DropdownMenuItem(value: _RepeatEndMode.onDate, child: Text('On date')),
                                    DropdownMenuItem(value: _RepeatEndMode.afterCount, child: Text('After N times')),
                                  ],
                                  onChanged: (v) {
                                    setState(() {
                                      repeatEndMode = v ?? _RepeatEndMode.never;
                                      if (repeatEndMode != _RepeatEndMode.onDate) {
                                        repeatEndDay = null;
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(width: 12),
                                if (repeatEndMode == _RepeatEndMode.onDate)
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: pickRepeatEndDay,
                                      icon: const Icon(LucideIcons.calendar, size: 16),
                                      label: Text(repeatEndDay == null ? 'Pick date' : dayLabel(repeatEndDay!)),
                                    ),
                                  ),
                                if (repeatEndMode == _RepeatEndMode.afterCount)
                                  Expanded(
                                    child: Row(
                                      children: [
                                        const Text('N:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Slider(
                                            value: repeatEndCount.toDouble(),
                                            min: 1,
                                            max: 100,
                                            divisions: 99,
                                            label: '$repeatEndCount',
                                            onChanged: (v) => setState(() => repeatEndCount = v.round().clamp(1, 100)),
                                            activeColor: AppTheme.primary,
                                            inactiveColor: AppTheme.borderColor,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 44,
                                          child: Text(
                                            '$repeatEndCount',
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                  onPressed: !canSave
                      ? null
                      : () {
                          final startAt = allDay
                              ? DateTime(day.year, day.month, day.day)
                              : DateTime(day.year, day.month, day.day, time.hour, time.minute);

                          int? endCount;
                          int? endAtMs;

                          if (frequency != UserEventFrequency.none) {
                            if (repeatEndMode == _RepeatEndMode.afterCount) {
                              endCount = repeatEndCount;

                              // Best-effort derive an end day so day-level rendering stays correct,
                              // even for monthly/yearly patterns with skipped invalid dates.
                              final probe = UserEvent(
                                id: 'probe',
                                title: trimmed,
                                notes: null,
                                startAtMs: startAt.millisecondsSinceEpoch,
                                allDay: allDay,
                                remind: remind,
                                remindMinutesBefore: remindMinutesBefore,
                                allDayReminderMinutesSinceMidnight: allDay ? allDayReminderMinutesSinceMidnight : null,
                                frequency: frequency,
                                repeatEndCount: endCount,
                              );

                              final approxDays = switch (frequency) {
                                UserEventFrequency.daily => (endCount + 2),
                                UserEventFrequency.weekly => (endCount + 2) * 7,
                                UserEventFrequency.monthly => (endCount + 2) * 31,
                                UserEventFrequency.yearly => (endCount + 2) * 366,
                                UserEventFrequency.none => 0,
                              };

                              final occs = probe.occurrencesWithin(
                                rangeStart: DateTime.fromMillisecondsSinceEpoch(probe.startAtMs),
                                rangeEnd: DateTime.fromMillisecondsSinceEpoch(probe.startAtMs)
                                    .add(Duration(days: max(approxDays, 10))),
                                limit: endCount,
                              );

                              if (occs.length >= endCount) {
                                endAtMs = DateTime(occs[endCount - 1].year, occs[endCount - 1].month, occs[endCount - 1].day)
                                    .millisecondsSinceEpoch;
                              }
                            } else if (repeatEndMode == _RepeatEndMode.onDate && repeatEndDay != null) {
                              endAtMs = repeatEndDay!.millisecondsSinceEpoch;
                            }
                          }

                          final event = UserEvent(
                            id: existing?.id ?? '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
                            title: trimmed,
                            notes: notes.text.trim().isEmpty ? null : notes.text.trim(),
                            startAtMs: startAt.millisecondsSinceEpoch,
                            allDay: allDay,
                            remind: remind,
                            remindMinutesBefore: remindMinutesBefore,
                            allDayReminderMinutesSinceMidnight: allDay ? allDayReminderMinutesSinceMidnight : null,
                            frequency: frequency,
                            repeatEndCount: (frequency == UserEventFrequency.none) ? null : endCount,
                            repeatEndAtMs: (frequency == UserEventFrequency.none) ? null : endAtMs,
                          );

                          final notifier = ref.read(userProvider.notifier);
                          if (existing == null) {
                            notifier.addUserEvent(event);
                          } else {
                            notifier.updateUserEvent(event);
                          }

                          Navigator.of(context).pop();
                        },
                  child: Text(existing == null ? 'Add' : 'Save'),
                )
              ],
            );
          },
        );
      },
    ).whenComplete(() {
      title.dispose();
      notes.dispose();
    });
  }
}

enum _RepeatEndMode {
  never,
  onDate,
  afterCount,
}

enum _CalendarItemType {
  // Lower index = earlier in sort.
  onlineEvent,
  festival,
  userEvent,
  missionStart,
  missionDue,
}

class _CalendarItem {
  final _CalendarItemType type;
  final String title;
  final String subtitle;
  final String? questId;
  final UserEvent? userEvent;

  const _CalendarItem({
    required this.type,
    required this.title,
    required this.subtitle,
    this.questId,
    this.userEvent,
  });
}
