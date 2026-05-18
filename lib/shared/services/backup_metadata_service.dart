import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'device_identity_service.dart';

/// Metadata stored alongside backups (e.g. Drive AppData `appProperties`).
///
/// All fields are best-effort and should never block backup operations.
class BackupMetadata {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final int exportedAtMs;
  final String? appVersion;
  final String? appBuildNumber;
  final String? deviceId;
  final String? deviceLabel;

  const BackupMetadata({
    required this.schemaVersion,
    required this.exportedAtMs,
    this.appVersion,
    this.appBuildNumber,
    this.deviceId,
    this.deviceLabel,
  });

  String? get appVersionFull {
    final v = (appVersion ?? '').trim();
    if (v.isEmpty) return null;
    final b = (appBuildNumber ?? '').trim();
    if (b.isEmpty) return v;
    return '$v+$b';
  }

  Map<String, String> toDriveAppProperties() {
    // Drive appProperties are string:string.
    return {
      'schemaVersion': schemaVersion.toString(),
      'exportedAtMs': exportedAtMs.toString(),
      if (appVersion != null && appVersion!.trim().isNotEmpty) 'appVersion': appVersion!.trim(),
      if (appBuildNumber != null && appBuildNumber!.trim().isNotEmpty) 'appBuildNumber': appBuildNumber!.trim(),
      if (deviceId != null && deviceId!.trim().isNotEmpty) 'deviceId': deviceId!.trim(),
      if (deviceLabel != null && deviceLabel!.trim().isNotEmpty) 'deviceLabel': deviceLabel!.trim(),
    };
  }

  static BackupMetadata? fromDriveAppProperties(Map<String, dynamic>? raw, {required int exportedAtMsFallback}) {
    if (raw == null || raw.isEmpty) return null;

    String? s(String key) {
      final v = raw[key];
      if (v == null) return null;
      if (v is String) return v;
      return v.toString();
    }

    int? i(String key) {
      final v = s(key);
      if (v == null) return null;
      return int.tryParse(v);
    }

    final exportedAtMs = i('exportedAtMs') ?? exportedAtMsFallback;
    final schemaVersion = i('schemaVersion') ?? currentSchemaVersion;

    return BackupMetadata(
      schemaVersion: schemaVersion,
      exportedAtMs: exportedAtMs,
      appVersion: s('appVersion'),
      appBuildNumber: s('appBuildNumber'),
      deviceId: s('deviceId'),
      deviceLabel: s('deviceLabel'),
    );
  }
}

class BackupMetadataService {
  BackupMetadataService._();

  static final BackupMetadataService instance = BackupMetadataService._();

  /// Builds metadata for a backup created at [exportedAtMs].
  ///
  /// Best-effort: failures return metadata with only schema+timestamp.
  Future<BackupMetadata> build({required int exportedAtMs}) async {
    String? appVersion;
    String? appBuildNumber;

    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = info.version;
      appBuildNumber = info.buildNumber;
    } on MissingPluginException {
      // Expected in tests if not mocked / unsupported platforms.
    } catch (_) {
      // Best-effort.
    }

    String? deviceId;
    String? deviceLabel;
    try {
      final id = await DeviceIdentityService.instance.getIdentity();
      deviceId = id.id;
      deviceLabel = id.label;
    } catch (_) {
      // Best-effort.
    }

    return BackupMetadata(
      schemaVersion: BackupMetadata.currentSchemaVersion,
      exportedAtMs: exportedAtMs,
      appVersion: (appVersion ?? '').trim().isEmpty ? null : appVersion,
      appBuildNumber: (appBuildNumber ?? '').trim().isEmpty ? null : appBuildNumber,
      deviceId: (deviceId ?? '').trim().isEmpty ? null : deviceId,
      deviceLabel: (deviceLabel ?? '').trim().isEmpty ? null : deviceLabel,
    );
  }
}
