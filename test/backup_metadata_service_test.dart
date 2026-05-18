import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/services/backup_metadata_service.dart';
import 'package:focus_flutter/shared/services/device_identity_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});

    // Provide deterministic app version for tests.
    PackageInfo.setMockInitialValues(
      appName: 'Focus',
      packageName: 'focus_flutter',
      version: '2.3.4',
      buildNumber: '99',
      buildSignature: 'test',
    );
  });

  test('BackupMetadataService.build includes app version + device label', () async {
    await DeviceIdentityService.instance.setLabel('My Test Device');

    final meta = await BackupMetadataService.instance.build(exportedAtMs: 123);

    expect(meta.schemaVersion, BackupMetadata.currentSchemaVersion);
    expect(meta.exportedAtMs, 123);
    expect(meta.appVersion, '2.3.4');
    expect(meta.appBuildNumber, '99');
    expect(meta.appVersionFull, '2.3.4+99');
    expect(meta.deviceLabel, 'My Test Device');
    expect(meta.deviceId, isNotEmpty);

    final props = meta.toDriveAppProperties();
    expect(props['schemaVersion'], BackupMetadata.currentSchemaVersion.toString());
    expect(props['exportedAtMs'], '123');
    expect(props['appVersion'], '2.3.4');
    expect(props['appBuildNumber'], '99');
    expect(props['deviceLabel'], 'My Test Device');
    expect(props['deviceId'], isNotEmpty);
  });

  test('BackupMetadata.fromDriveAppProperties parses values', () {
    final parsed = BackupMetadata.fromDriveAppProperties(
      {
        'schemaVersion': '7',
        'exportedAtMs': '456',
        'appVersion': '1.0.0',
        'appBuildNumber': '3',
        'deviceId': 'abc',
        'deviceLabel': 'Desk',
      },
      exportedAtMsFallback: 999,
    );

    expect(parsed, isNotNull);
    expect(parsed!.schemaVersion, 7);
    expect(parsed.exportedAtMs, 456);
    expect(parsed.appVersionFull, '1.0.0+3');
    expect(parsed.deviceLabel, 'Desk');
  });

  test('BackupMetadata.fromDriveAppProperties returns null when missing', () {
    expect(
      BackupMetadata.fromDriveAppProperties(null, exportedAtMsFallback: 1),
      isNull,
    );
    expect(
      BackupMetadata.fromDriveAppProperties({}, exportedAtMsFallback: 1),
      isNull,
    );
  });
}
