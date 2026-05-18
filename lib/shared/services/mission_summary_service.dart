import '../models/quest.dart';
import 'mission_details_service.dart';

class MissionSummaryService {
  static String _domainLabel(String? domain) {
    final d = (domain ?? '').trim().toLowerCase();
    return switch (d) {
      'body' => 'Body',
      'mind' => 'Mind',
      '' => '—',
      _ => domain!,
    };
  }

  static String _frequencyLabel(String? frequency) {
    final f = (frequency ?? '').trim().toLowerCase();
    return switch (f) {
      'daily' => 'Daily',
      'weekly' => 'Weekly',
      'monthly' => 'Monthly',
      'yearly' => 'Yearly',
      'none' => 'None',
      '' => '—',
      _ => frequency!,
    };
  }

  static String _dateYmd(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  static String _maybeDateMs(int? ms) {
    if (ms == null) return '—';
    return _dateYmd(DateTime.fromMillisecondsSinceEpoch(ms));
  }

  static String _statusLabel(Quest quest) {
    if (quest.completed) return 'Completed';
    if (quest.active) return 'Active';
    return 'Inactive';
  }

  static String build({
    required Quest quest,
    required MissionDetailsStats stats,
    required bool rollupSubMissions,
    String? skillName,
  }) {
    final lines = <String>[];

    lines.add('Mission: ${quest.title}');

    final status = _statusLabel(quest);
    lines.add('Status: $status (Progress: ${quest.progress}%)');

    lines.add('Priority: ${quest.priority}  Difficulty: ${quest.difficulty}');

    lines.add('Domain: ${_domainLabel(quest.domain)}  Skill: ${skillName ?? '—'}');

    if (quest.expectedMinutes != null || quest.frequency != null) {
      final expected = quest.expectedMinutes == null ? '—' : '${quest.expectedMinutes} min';
      lines.add('Expected: $expected  Frequency: ${_frequencyLabel(quest.frequency)}');
    }

    if (quest.startDateMs != null || quest.dueDateMs != null) {
      lines.add('Start: ${_maybeDateMs(quest.startDateMs)}  Due: ${_maybeDateMs(quest.dueDateMs)}');
    }

    if (rollupSubMissions) {
      lines.add('Includes sub-missions: yes');
    }

    if (quest.description.trim().isNotEmpty) {
      lines.add('');
      lines.add('Notes: ${quest.description.trim()}');
    }

    lines.add('');
    lines.add('Focus (last 7d): ${stats.last7DaysMinutes} min across ${stats.last7DaysSessions} sessions');
    lines.add(
      'Best patterns (30d): best hour ${stats.bestHourLabel}, best day ${stats.bestWeekdayLabel} '
      '(from ${stats.lookbackMinutes} min / ${stats.lookbackSessions} sessions)',
    );

    // Rewards (kept at the end so the top stays scannable).
    final rewardBits = <String>[];
    if (quest.expReward > 0) rewardBits.add('${quest.expReward} XP');
    if (quest.statPointsReward > 0) rewardBits.add('${quest.statPointsReward} SP');
    final gold = quest.goldReward ?? 0;
    if (gold > 0) rewardBits.add('$gold gold');
    if (quest.reward.trim().isNotEmpty) rewardBits.add(quest.reward.trim());

    if (rewardBits.isNotEmpty) {
      lines.add('');
      lines.add('Rewards: ${rewardBits.join(' • ')}');
    }

    return lines.join('\n');
  }
}
