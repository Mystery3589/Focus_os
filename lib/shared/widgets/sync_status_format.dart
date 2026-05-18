import '../services/drive_sync_service.dart';

/// Formatting helpers for showing Drive sync state in compact UI surfaces
/// like Dashboard micro indicators and Settings tiles.
///
/// Keep this file free of widget dependencies so it can be reused from
/// anywhere (and unit-tested easily if needed).
class SyncStatusFormat {
  static String ageShortFromMs(int? atMs, {DateTime? now}) {
    if (atMs == null) return '—';
    return ageShort(Duration(milliseconds: (now ?? DateTime.now()).millisecondsSinceEpoch - atMs));
  }

  static String ageShort(Duration delta) {
    var d = delta;
    if (d.isNegative) d = Duration.zero;

    if (d.inSeconds < 25) return 'now';
    if (d.inMinutes < 2) return '1m';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 2) return '1h';
    if (d.inHours < 48) return '${d.inHours}h';

    final days = d.inDays;
    if (days < 2) return '1d';
    if (days < 14) return '${days}d';

    // Weeks feel nicer than 17d / 25d.
    final weeks = (days / 7).floor();
    if (weeks < 2) return '1w';
    if (weeks < 10) return '${weeks}w';

    // Fall back to months-ish.
    final months = (days / 30).floor().clamp(1, 99);
    return '${months}mo';
  }

  static String dashboardLabel(
    DriveSyncStatus? status, {
    required bool conflictPending,
    required bool desktopConfigMissing,
    DateTime? now,
  }) {
    if (desktopConfigMissing) return 'Sync: Setup';
    if (status == null) return 'Sync: …';

    if (conflictPending) return 'Sync: Conflict';

    final err = status.lastError;
    if (err != null && err.trim().isNotEmpty) {
      final at = status.lastErrorAtMs;
      final age = ageShortFromMs(at, now: now);
      return age == '—' ? 'Sync: Error' : 'Sync: Error ($age)';
    }

    if (!status.isSignedIn) return 'Sync: Off';

    final up = ageShortFromMs(status.lastUploadAtMs, now: now);
    final down = ageShortFromMs(status.lastDownloadAtMs, now: now);

    // Keep this very short so it fits in a pill.
    if (up == '—' && down == '—') return 'Sync: OK';
    if (up != '—' && down == '—') return 'Sync: OK ↑$up';
    if (up == '—' && down != '—') return 'Sync: OK ↓$down';
    return 'Sync: OK ↑$up ↓$down';
  }

  static String settingsSubtitle(
    DriveSyncStatus? status, {
    required bool conflictPending,
    required bool desktopConfigMissing,
    DateTime? now,
  }) {
    if (desktopConfigMissing) {
      return 'Google Drive (App data) • Setup required';
    }

    if (status == null) return 'Google Drive (App data) • …';

    if (conflictPending) {
      return 'Google Drive (App data) • Conflict pending';
    }

    final err = status.lastError;
    if (err != null && err.trim().isNotEmpty) {
      final at = status.lastErrorAtMs;
      final age = ageShortFromMs(at, now: now);
      return age == '—'
          ? 'Google Drive (App data) • Error'
          : 'Google Drive (App data) • Error ($age)';
    }

    if (!status.isSignedIn) return 'Google Drive (App data) • Off';

    final up = ageShortFromMs(status.lastUploadAtMs, now: now);
    final down = ageShortFromMs(status.lastDownloadAtMs, now: now);

    if (up == '—' && down == '—') return 'Google Drive (App data) • No transfers yet';
    return 'Google Drive (App data) • ↑$up • ↓$down';
  }
}
