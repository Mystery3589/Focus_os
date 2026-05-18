import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

enum AuditLogSeverity { info, warning, error }

class AuditLogEntry {
  final String id;
  final int createdAtMs;
  final String category;
  final String action;
  final AuditLogSeverity severity;
  final String? details;

  const AuditLogEntry({
    required this.id,
    required this.createdAtMs,
    required this.category,
    required this.action,
    required this.severity,
    required this.details,
  });

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    AuditLogSeverity parseSeverity(String? s) {
      switch ((s ?? '').toLowerCase()) {
        case 'warning':
          return AuditLogSeverity.warning;
        case 'error':
          return AuditLogSeverity.error;
        case 'info':
        default:
          return AuditLogSeverity.info;
      }
    }

    return AuditLogEntry(
      id: (json['id'] as String?) ?? const Uuid().v4(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      category: (json['category'] as String?) ?? 'unknown',
      action: (json['action'] as String?) ?? 'unknown',
      severity: parseSeverity(json['severity'] as String?),
      details: json['details'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'createdAtMs': createdAtMs,
      'category': category,
      'action': action,
      'severity': severity.name,
      if (details != null) 'details': details,
    };
  }
}

/// A lightweight, persistent audit log for user-visible high-impact actions.
///
/// Stored locally in SharedPreferences (best-effort).
class AuditLogService {
  AuditLogService._();

  static final AuditLogService instance = AuditLogService._();

  static const String _prefsKey = 'auditLogEntriesV1';

  /// Keep the log bounded.
  static const int maxEntries = 200;

  static const _uuid = Uuid();

  Future<List<AuditLogEntry>> list() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.trim().isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];

      final entries = decoded
          .whereType<Map>()
          .map((m) => AuditLogEntry.fromJson(m.cast<String, dynamic>()))
          .toList(growable: false);

      // Newest first.
      final sorted = [...entries]..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
      return sorted;
    } catch (_) {
      return const [];
    }
  }

  Future<void> add({
    required String category,
    required String action,
    AuditLogSeverity severity = AuditLogSeverity.info,
    String? details,
    int? atMs,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = await list();

      final entry = AuditLogEntry(
        id: _uuid.v4(),
        createdAtMs: atMs ?? DateTime.now().millisecondsSinceEpoch,
        category: category,
        action: action,
        severity: severity,
        details: (details == null || details.trim().isEmpty) ? null : details.trim(),
      );

      final next = <AuditLogEntry>[entry, ...existing];
      final trimmed = next.take(maxEntries).toList(growable: false);
      await prefs.setString(_prefsKey, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
    } catch (_) {
      // Best-effort: never let audit logging fail user actions.
    }
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {
      // Best-effort.
    }
  }
}
