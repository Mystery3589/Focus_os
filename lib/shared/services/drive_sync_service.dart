import 'dart:async';
import 'dart:convert';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'drive_desktop_oauth.dart';
import 'backup_crypto_service.dart';
import 'backup_metadata_service.dart';
import '../../config/app_env.dart';

class DriveSyncStatus {
  final bool isSignedIn;
  final int? lastUploadAtMs;
  final int? lastDownloadAtMs;
  /// Last time we wrote the local JSON to disk (SharedPreferences).
  final int? lastLocalPersistAtMs;
  /// Last time we made a local change that should be considered for Drive sync/conflict detection.
  final int? lastLocalSaveAtMs;
  final String? lastRemoteModifiedTimeRfc3339;
  final String? lastError;
  final int? lastErrorAtMs;

  const DriveSyncStatus({
    required this.isSignedIn,
    this.lastUploadAtMs,
    this.lastDownloadAtMs,
    this.lastLocalPersistAtMs,
    this.lastLocalSaveAtMs,
    this.lastRemoteModifiedTimeRfc3339,
    this.lastError,
    this.lastErrorAtMs,
  });
}

enum DriveHealthSeverity { ok, warning, error }

class DriveHealthCheck {
  final DriveHealthSeverity severity;
  final String title;
  final String details;

  const DriveHealthCheck({required this.severity, required this.title, required this.details});
}

class DriveHealthReport {
  final List<DriveHealthCheck> checks;

  const DriveHealthReport({required this.checks});

  bool get hasError => checks.any((c) => c.severity == DriveHealthSeverity.error);
  bool get hasWarning => checks.any((c) => c.severity == DriveHealthSeverity.warning);
}

class DriveDownloadResult {
  final String json;
  final String? remoteModifiedTimeRfc3339;
  final BackupMetadata? metadata;

  const DriveDownloadResult({required this.json, this.remoteModifiedTimeRfc3339, this.metadata});
}

class DriveBackupPeekResult {
  final String? remoteModifiedTimeRfc3339;
  final BackupMetadata? metadata;

  const DriveBackupPeekResult({this.remoteModifiedTimeRfc3339, this.metadata});
}

class DriveSyncService {
  DriveSyncService._();

  static final DriveSyncService instance = DriveSyncService._();

  static const String _latestFileName = 'focus_flutter_latest.json';
  static const String _activeSessionFileName = 'active_session.json';
  static const String _snapshotPrefix = 'focus_flutter_snapshot_';

  static const String prefAutoUpload = 'driveSyncAutoUpload';
  static const String prefAutoDownloadOnOpen = 'driveSyncAutoDownloadOnOpen';
  // When enabled, Drive behaves like the primary storage (local is a cache).
  // The app will attempt bidirectional sync automatically.
  static const String prefDrivePrimaryStorage = 'driveSyncDrivePrimaryStorage';
  // When Drive is primary and both local+remote changed, automatically pick a
  // winner instead of pausing sync.
  //
  // This avoids the app getting "stuck" waiting for manual conflict resolution.
  static const String prefDrivePrimaryAutoResolveConflicts = 'driveSyncDrivePrimaryAutoResolveConflicts';
  static const String prefLastUploadAtMs = 'driveSyncLastUploadAtMs';
  static const String prefLastDownloadAtMs = 'driveSyncLastDownloadAtMs';
  static const String prefLastAutoDownloadAtMs = 'driveSyncLastAutoDownloadAtMs';
  // Always-updated local persist timestamp (even for background/derived changes).
  static const String prefLastLocalPersistAtMs = 'driveSyncLastLocalPersistAtMs';
  // Sync-dirty timestamp used for conflict detection (only for meaningful user-driven changes).
  static const String prefLastLocalSaveAtMs = 'driveSyncLastLocalSaveAtMs';
  static const String prefLastRemoteModified = 'driveSyncLastRemoteModified';
  static const String prefLastSnapshotAtMs = 'driveSyncLastSnapshotAtMs';
  static const String prefLastError = 'driveSyncLastError';
  static const String prefLastErrorAtMs = 'driveSyncLastErrorAtMs';

  // When set, the app detected that both local and remote changed since last
  // successful upload. We avoid auto-overwriting and ask the user to resolve.
  static const String prefConflictPending = 'driveSyncConflictPending';
  static const String prefConflictRemoteModified = 'driveSyncConflictRemoteModified';
  static const String prefConflictDetectedAtMs = 'driveSyncConflictDetectedAtMs';

  static const String _prefDesktopCredsJson = 'driveSyncDesktopCredsJson';

  // Provide these at build/run time, e.g. via:
  // flutter run --dart-define=GOOGLE_OAUTH_DESKTOP_CLIENT_ID=... --dart-define=GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET=...
  static String get _desktopClientIdValue {
    return AppEnv.googleOAuthDesktopClientId;
  }

  static String get _desktopClientSecretValue {
    return AppEnv.googleOAuthDesktopClientSecret;
  }

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: <String>[drive.DriveApi.driveAppdataScope],
  );


  http.Client? _desktopAuthClient;
  AccessCredentials? _desktopCreds;
  bool _desktopTriedRestore = false;

  Timer? _uploadDebounce;
  Timer? _uploadRetry;
  String? _pendingJson;
  int? _pendingFirstAtMs;
  bool _autoUploadInFlight = false;
  int _autoUploadFailCount = 0;

  static const Duration _autoUploadDebounceDelay = Duration(seconds: 2);
  static const Duration _autoUploadMaxWait = Duration(seconds: 25);

  /// Google sign-in via the `google_sign_in` plugin is not supported on all platforms.
  ///
  /// Windows/Linux are supported via a desktop OAuth flow.
  bool get isPlatformSupported {
    // We treat "supported" as "can work when configured".
    if (_isDesktopOAuthPlatform) return _hasDesktopClientConfig;
    return true;
  }

  bool get isDesktopConfigMissing => _isDesktopOAuthPlatform && !_hasDesktopClientConfig;

  bool get _isDesktopOAuthPlatform {
    if (kIsWeb) return false;
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        return true;
      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.fuchsia:
        return false;
    }
  }

  bool get _hasDesktopClientConfig =>
      _desktopClientIdValue.trim().isNotEmpty && _desktopClientSecretValue.trim().isNotEmpty;

  ClientId? get _desktopClientId {
    if (!_hasDesktopClientConfig) return null;
    return ClientId(_desktopClientIdValue.trim(), _desktopClientSecretValue.trim());
  }

  Future<T?> _guardedCall<T>(Future<T?> Function() fn) async {
    try {
      return await fn().timeout(const Duration(seconds: 12));
    } on TimeoutException {
      await _setLastError('Timed out while contacting Google.');
      debugPrint('DriveSyncService: sign-in timed out.');
      return null;
    } on MissingPluginException catch (e) {
      await _setLastError('Missing plugin implementation: $e');
      debugPrint('DriveSyncService: missing plugin implementation: $e');
      return null;
    } catch (e) {
      await _setLastError('Google auth failed: $e');
      debugPrint('DriveSyncService: sign-in failed: $e');
      return null;
    }
  }

  Future<void> _setLastError(String message) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefLastError, message);
      await prefs.setInt(prefLastErrorAtMs, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // Best-effort: never let logging fail the app.
    }
  }

  Future<void> _clearLastError() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefLastError);
      await prefs.remove(prefLastErrorAtMs);
    } catch (_) {}
  }

  bool _isUnauthorizedApiError(Object e) {
    // Avoid relying on a specific exception type across googleapis versions.
    // Many API errors expose an int `status` field (e.g. DetailedApiRequestError).
    try {
      final status = (e as dynamic).status;
      if (status is int) {
        return status == 401 || status == 403;
      }
    } catch (_) {
      // Fall through.
    }

    final s = e.toString();
    return s.contains('status: 401') || s.contains('status:401') || s.contains('status: 403') || s.contains('status:403');
  }

  Future<void> _clearDesktopCreds({required bool clearLastError}) async {
    _desktopAuthClient?.close();
    _desktopAuthClient = null;
    _desktopCreds = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefDesktopCredsJson);
    } catch (_) {
      // Best-effort.
    }
    if (clearLastError) {
      await _clearLastError();
    }
  }

  Future<void> _handleUnauthorized(String operation, Object e) async {
    final details = _formatApiError(e);
    await _setLastError('Google authorization failed ($operation). Please sign in again.\n$details');
    if (_isDesktopOAuthPlatform) {
      await _clearDesktopCreds(clearLastError: false);
    }
  }

  String _formatApiError(Object e) {
    // Keep this compatible across googleapis versions.
    // googleapis errors usually include HTTP status + details in toString().
    return e.toString();
  }

  Future<void> _restoreDesktopClientIfNeeded() async {
    if (!_isDesktopOAuthPlatform) return;
    if (_desktopTriedRestore) return;
    _desktopTriedRestore = true;

    final clientId = _desktopClientId;
    if (clientId == null) return;

    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_prefDesktopCredsJson);
    if (jsonStr == null || jsonStr.trim().isEmpty) return;

    try {
      final m = jsonDecode(jsonStr) as Map<String, dynamic>;

      // If the OAuth client config changed since the user last signed in,
      // the stored refresh token is no longer valid. Drop cached creds.
      final persistedClientId = (m['clientId'] as String?)?.trim();
      final currentClientId = clientId.identifier.trim();
      if (persistedClientId != null && persistedClientId.isNotEmpty && persistedClientId != currentClientId) {
        await prefs.remove(_prefDesktopCredsJson);
        _desktopAuthClient = null;
        _desktopCreds = null;
        return;
      }

      final at = m['accessToken'] as Map<String, dynamic>;
      final type = (at['type'] ?? 'Bearer') as String;
      final data = (at['data'] ?? '') as String;
      final expiryIso = (at['expiry'] ?? '') as String;
      final expiry = DateTime.tryParse(expiryIso);
      final refreshToken = m['refreshToken'] as String?;
      final scopes = (m['scopes'] as List?)?.whereType<String>().toList() ?? const <String>[];
      if (data.isEmpty || expiry == null || refreshToken == null || refreshToken.isEmpty) return;

      final creds = AccessCredentials(
        AccessToken(type, data, expiry.toUtc()),
        refreshToken,
        scopes,
      );
      _desktopCreds = creds;
      // For actual API calls, we rely on credentials + a fresh authenticated client created when needed.
      // This avoids importing IO-only helpers here.
      _desktopAuthClient = null;
    } catch (e) {
      debugPrint('DriveSyncService: failed to restore desktop creds: $e');
      _desktopAuthClient = null;
      _desktopCreds = null;
    }
  }

  Future<void> _persistDesktopCreds(AccessCredentials creds) async {
    try {
      final currentClientId = _desktopClientId?.identifier;
      final payload = {
        if (currentClientId != null && currentClientId.trim().isNotEmpty) 'clientId': currentClientId.trim(),
        'accessToken': {
          'type': creds.accessToken.type,
          'data': creds.accessToken.data,
          'expiry': creds.accessToken.expiry.toUtc().toIso8601String(),
        },
        'refreshToken': creds.refreshToken,
        'scopes': creds.scopes,
      };
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefDesktopCredsJson, jsonEncode(payload));
    } catch (e) {
      debugPrint('DriveSyncService: failed to persist desktop creds: $e');
    }
  }

  Future<bool> isSignedIn() async {
    if (_isDesktopOAuthPlatform) {
      await _restoreDesktopClientIfNeeded();
      return _desktopCreds != null;
    }
    try {
      return await _googleSignIn.isSignedIn().timeout(const Duration(seconds: 4));
    } catch (_) {
      return false;
    }
  }

  /// Interactive sign-in.
  ///
  /// Returns true on success, false on cancel/failure.
  Future<bool> signIn() async {
    if (_isDesktopOAuthPlatform) {
      final clientId = _desktopClientId;
      if (clientId == null) {
        debugPrint('DriveSyncService: missing desktop OAuth client id/secret.');
        return false;
      }

      try {
        final scopes = <String>[drive.DriveApi.driveAppdataScope];
        final creds = await signInDesktopLoopback(clientId: clientId, scopes: scopes);
        if (creds == null) return false;

        _desktopCreds = creds;
        await _persistDesktopCreds(creds);
        return creds.accessToken.data.isNotEmpty;
      } on TimeoutException {
        debugPrint('DriveSyncService: desktop OAuth timed out.');
        return false;
      } catch (e) {
        debugPrint('DriveSyncService: desktop OAuth failed: $e');
        return false;
      }
    }

    final acct = await _guardedCall(() => _googleSignIn.signIn());
    return acct != null;
  }

  Future<void> signInSilently() async {
    if (_isDesktopOAuthPlatform) {
      await _restoreDesktopClientIfNeeded();
      return;
    }
    await _guardedCall(() => _googleSignIn.signInSilently());
  }

  Future<void> signOut() async {
    if (_isDesktopOAuthPlatform) {
      await _clearDesktopCreds(clearLastError: true);
      return;
    }
    try {
      await _googleSignIn.signOut().timeout(const Duration(seconds: 8));
      await _clearLastError();
    } catch (_) {
      // Ignore best-effort sign-out failures.
    }
  }

  Future<DriveSyncStatus> getStatus() async {
    final prefs = await SharedPreferences.getInstance();
    return DriveSyncStatus(
      isSignedIn: await isSignedIn(),
      lastUploadAtMs: prefs.getInt(prefLastUploadAtMs),
      lastDownloadAtMs: prefs.getInt(prefLastDownloadAtMs),
      lastLocalPersistAtMs: prefs.getInt(prefLastLocalPersistAtMs),
      lastLocalSaveAtMs: prefs.getInt(prefLastLocalSaveAtMs),
      lastRemoteModifiedTimeRfc3339: prefs.getString(prefLastRemoteModified),
      lastError: prefs.getString(prefLastError),
      lastErrorAtMs: prefs.getInt(prefLastErrorAtMs),
    );
  }

  /// Best-effort health checks for Drive sync.
  ///
  /// This is designed to be safe to call from UI: it never throws and instead
  /// returns a report with actionable messaging.
  Future<DriveHealthReport> runHealthChecks() async {
    final checks = <DriveHealthCheck>[];

    // Platform/config checks.
    if (!isPlatformSupported) {
      checks.add(
        const DriveHealthCheck(
          severity: DriveHealthSeverity.error,
          title: 'Platform not supported',
          details: 'Google Drive sync is not supported on this platform build.',
        ),
      );
      return DriveHealthReport(checks: checks);
    }

    if (isDesktopConfigMissing) {
      checks.add(
        const DriveHealthCheck(
          severity: DriveHealthSeverity.error,
          title: 'Desktop OAuth config missing',
          details: 'On Windows/Linux, provide a Desktop OAuth client ID/secret via --dart-define (or Settings → Runtime env).',
        ),
      );
    }

    final signedIn = await isSignedIn();
    if (!signedIn) {
      checks.add(
        const DriveHealthCheck(
          severity: DriveHealthSeverity.error,
          title: 'Not signed in',
          details: 'Sign in to Google Drive to enable cloud sync.',
        ),
      );
      // Still continue: we can report encryption state too.
    } else {
      checks.add(
        const DriveHealthCheck(
          severity: DriveHealthSeverity.ok,
          title: 'Signed in',
          details: 'Google account is connected.',
        ),
      );
    }

    // Encryption state (important because it can silently block upload if passphrase is missing).
    try {
      final enc = await BackupCryptoService.instance.isEncryptionEnabled();
      final hasPass = await BackupCryptoService.instance.hasPassphrase();
      if (enc && !hasPass) {
        checks.add(
          const DriveHealthCheck(
            severity: DriveHealthSeverity.warning,
            title: 'Encryption enabled, passphrase missing',
            details: 'Uploads/restore points may fail to encrypt/decrypt on this device. Set a passphrase in Cloud storage settings.',
          ),
        );
      } else if (enc && hasPass) {
        checks.add(
          const DriveHealthCheck(
            severity: DriveHealthSeverity.ok,
            title: 'Backup encryption OK',
            details: 'Encryption is enabled and a passphrase is set on this device.',
          ),
        );
      } else {
        checks.add(
          const DriveHealthCheck(
            severity: DriveHealthSeverity.ok,
            title: 'Backup encryption off',
            details: 'Backups are stored as plaintext JSON (readable).',
          ),
        );
      }
    } catch (e) {
      checks.add(
        DriveHealthCheck(
          severity: DriveHealthSeverity.warning,
          title: 'Encryption status unavailable',
          details: 'Could not determine encryption status: $e',
        ),
      );
    }

    // Token/credential freshness.
    if (_isDesktopOAuthPlatform) {
      final creds = _desktopCreds;
      if (signedIn && creds != null) {
        final now = DateTime.now().toUtc();
        final secsLeft = creds.accessToken.expiry.difference(now).inSeconds;
        if (secsLeft <= 0) {
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.error,
              title: 'Access token expired',
              details: 'Sign in again to refresh your desktop credentials.',
            ),
          );
        } else if (secsLeft < 10 * 60) {
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.warning,
              title: 'Access token expiring soon',
              details: 'Drive will refresh automatically when possible, but if sync starts failing, sign in again.',
            ),
          );
        } else {
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.ok,
              title: 'Credentials valid',
              details: 'Desktop OAuth credentials look healthy.',
            ),
          );
        }
      }
    } else {
      // On mobile/web we don’t have an expiry timestamp; instead we do a lightweight auth-client probe.
      if (signedIn) {
        final client = await _guardedCall(() => _googleSignIn.authenticatedClient());
        if (client == null) {
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.error,
              title: 'Auth client unavailable',
              details: 'Google auth client could not be created. Try signing out/in and verify Google Sign-In setup.',
            ),
          );
        } else {
          client.close();
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.ok,
              title: 'Auth client OK',
              details: 'Google auth client is available.',
            ),
          );
        }
      }
    }

    // Drive permissions + quota + AppData access.
    if (signedIn) {
      try {
        final api = await _api();
        if (api == null) {
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.error,
              title: 'Drive API unavailable',
              details: 'Could not create Drive API client. Try signing in again.',
            ),
          );
        } else {
          // About (quota) — may be null depending on account type.
          final about = await api.about.get($fields: 'storageQuota');
          final quota = about.storageQuota;
          final limit = int.tryParse(quota?.limit ?? '');
          final usage = int.tryParse(quota?.usage ?? '');
          if (limit != null && usage != null && limit > 0) {
            final pct = usage / limit;
            final pctLabel = (pct * 100).toStringAsFixed(0);
            if (pct >= 0.95) {
              checks.add(
                DriveHealthCheck(
                  severity: DriveHealthSeverity.warning,
                  title: 'Drive storage nearly full',
                  details: 'Drive storage usage is ~$pctLabel%. Uploads may fail; free up space in Google Drive.',
                ),
              );
            } else {
              checks.add(
                DriveHealthCheck(
                  severity: DriveHealthSeverity.ok,
                  title: 'Drive quota OK',
                  details: 'Drive storage usage is ~$pctLabel%.',
                ),
              );
            }
          } else {
            checks.add(
              const DriveHealthCheck(
                severity: DriveHealthSeverity.ok,
                title: 'Drive quota',
                details: 'Quota info not available for this account (this is normal for some accounts).',
              ),
            );
          }

          // AppData folder permission check via listing.
          await api.files.list(
            spaces: 'appDataFolder',
            pageSize: 1,
            $fields: 'files(id)',
          );
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.ok,
              title: 'AppData access OK',
              details: 'Drive AppDataFolder scope appears to be working.',
            ),
          );
        }
      } catch (e) {
        if (_isUnauthorizedApiError(e)) {
          await _handleUnauthorized('health_checks', e);
          checks.add(
            const DriveHealthCheck(
              severity: DriveHealthSeverity.error,
              title: 'Authorization failed',
              details: 'Drive rejected the request. Sign out/in to refresh authorization.',
            ),
          );
        } else {
          checks.add(
            DriveHealthCheck(
              severity: DriveHealthSeverity.warning,
              title: 'Drive check failed',
              details: 'Could not complete Drive health checks: ${_formatApiError(e)}',
            ),
          );
        }
      }
    }

    return DriveHealthReport(checks: checks);
  }

  Future<drive.DriveApi?> _api() async {
    if (_isDesktopOAuthPlatform) {
      await _restoreDesktopClientIfNeeded();
      final clientId = _desktopClientId;
      final creds0 = _desktopCreds;
      if (clientId == null || creds0 == null) {
        await _setLastError('Not signed in (desktop) or missing OAuth client config.');
        return null;
      }
      var creds = creds0;

      // Refresh access token if it's close to expiring.
      final now = DateTime.now().toUtc();
      if (creds.accessToken.expiry.isBefore(now.add(const Duration(seconds: 30)))) {
        final refreshed = await refreshDesktopCredentials(clientId: clientId, credentials: creds);
        if (refreshed != null) {
          creds = refreshed;
          _desktopCreds = refreshed;
          await _persistDesktopCreds(refreshed);
        } else {
          // Token is expired (or about to), and we couldn't refresh.
          // This commonly happens when the OAuth client id/secret changed or the refresh token was revoked.
          await _setLastError('Desktop sign-in expired or is invalid. Please sign in again.');
          await _clearDesktopCreds(clearLastError: false);
          return null;
        }
      }

      // Create a short-lived authenticated client for this call.
      // googleapis_auth's IO helper will refresh tokens as needed.
      final authed = await _guardedCall(() async {
        // Use the platform IO implementation only when available.
        if (!kIsWeb) {
          // auth_io isn't imported here; so we just use a plain client and rely on access token.
          // If refresh_token exists, the loopback sign-in should be re-done when expired.
          return _BearerClient(http.Client(), creds.accessToken.data);
        }
        return null;
      });
      if (authed == null) {
        await _setLastError('Failed to create authenticated client (desktop).');
        return null;
      }
      return drive.DriveApi(authed);
    }

    // If the user previously signed in before Drive scope was requested, Drive
    // API calls may fail. We can't reliably detect scope availability across
    // all plugin versions, so we rely on requestScopes during interactive sign-in
    // and surface any API errors via lastError.

    final client = await _guardedCall(() => _googleSignIn.authenticatedClient());
    if (client == null) {
      await _setLastError('Failed to get authenticated Google HTTP client. (Is Google Sign-In configured?)');
      return null;
    }
    return drive.DriveApi(client);
  }

  // NOTE: Desktop auth currently uses a bearer token client created in [_api()].
  // If the token expires, API calls will fail and the UI should prompt the user
  // to sign in again. We can enhance this later with refresh-token exchange.

  /// Best-effort auto-upload with debounce.
  ///
  /// Safe to call frequently; will no-op if not signed-in.
  void scheduleAutoUploadLatest(String json) {
    _pendingJson = json;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _pendingFirstAtMs ??= nowMs;

    // Trailing debounce for bursty changes.
    _uploadDebounce?.cancel();
    _uploadDebounce = Timer(_autoUploadDebounceDelay, () {
      unawaited(_attemptPendingAutoUpload());
    });

    // If changes keep coming in, ensure we still upload at least every so often.
    final firstAt = _pendingFirstAtMs;
    if (firstAt != null && (nowMs - firstAt) > _autoUploadMaxWait.inMilliseconds) {
      // Force a best-effort upload without waiting for "quiet" time.
      unawaited(_attemptPendingAutoUpload());
    }
  }

  /// Immediately tries to upload any pending "latest" payload.
  ///
  /// Useful when the app is backgrounding or closing.
  Future<void> flushPendingAutoUploadLatest() async {
    _uploadDebounce?.cancel();
    _uploadDebounce = null;
    _uploadRetry?.cancel();
    _uploadRetry = null;
    // If an upload is already in-flight, wait a short while for it to complete
    // before attempting another upload. This makes `flush` more reliable when
    // called during app backgrounding/closing.
    final timeout = Duration(seconds: 8);
    final waitSlice = Duration(milliseconds: 100);
    final sw = Stopwatch()..start();
    while (_autoUploadInFlight && sw.elapsed < timeout) {
      await Future.delayed(waitSlice);
    }

    await _attemptPendingAutoUpload();
  }

  Duration _retryDelayForFailCount(int n) {
    // Simple capped backoff.
    if (n <= 1) return const Duration(seconds: 6);
    if (n == 2) return const Duration(seconds: 15);
    if (n == 3) return const Duration(seconds: 35);
    if (n == 4) return const Duration(seconds: 75);
    return const Duration(minutes: 2);
  }

  Future<void> _attemptPendingAutoUpload() async {
    if (_autoUploadInFlight) return;
    final payload0 = _pendingJson;
    if (payload0 == null || payload0.trim().isEmpty) {
      _pendingFirstAtMs = null;
      _autoUploadFailCount = 0;
      return;
    }

    // If a retry is already scheduled, let it fire unless we're forcing via flush.
    // (flush cancels retry before calling this)

    _autoUploadInFlight = true;
    _uploadRetry?.cancel();
    _uploadRetry = null;

    // Move pending into a local var so new changes can queue while we upload.
    _pendingJson = null;

    try {
      // Best-effort: restore/refresh auth before uploading.
      await signInSilently();
      final ok = await uploadLatest(payload0, allowDailySnapshot: false);
      if (ok) {
        _autoUploadFailCount = 0;
        // If no new payload queued while uploading, clear pending window.
        if (_pendingJson == null) {
          _pendingFirstAtMs = null;
        }
        return;
      }

      // Failed: keep newest pending. If no newer payload was queued, restore the one we tried.
      _autoUploadFailCount += 1;
      _pendingJson ??= payload0;

      // Schedule a retry with backoff so Drive-primary stays "eventually consistent".
      final delay = _retryDelayForFailCount(_autoUploadFailCount);
      // If a retry is already scheduled, keep the existing one to avoid
      // re-entrancy or rapid rescheduling. The in-flight guard at the top of
      // this method already prevents concurrent uploads.
      _uploadRetry ??= Timer(delay, () {
        _uploadRetry = null;
        unawaited(_attemptPendingAutoUpload());
      });
    } finally {
      _autoUploadInFlight = false;
    }
  }

  /// Uploads the given JSON to Google Drive AppData folder as the "latest" file.
  ///
  /// If [allowDailySnapshot] is true, this also creates a timestamped snapshot at most once per day.
  Future<bool> uploadLatest(
    String json, {
    bool allowDailySnapshot = true,
  }) async {
    try {
      final api = await _api();
      if (api == null) return false;

      final fileId = await _findLatestFileId(api);

      final exportedAtMs = DateTime.now().millisecondsSinceEpoch;

      // Best-effort metadata stored as Drive appProperties.
      final meta = await BackupMetadataService.instance.build(exportedAtMs: exportedAtMs);

      final stored = await BackupCryptoService.instance.maybeEncryptForStorage(json);

      // If user enabled encryption but hasn't set a passphrase yet, don't
      // silently upload plaintext.
      final encEnabled = await BackupCryptoService.instance.isEncryptionEnabled();
      if (encEnabled && !BackupCryptoService.instance.looksEncrypted(stored)) {
        await _setLastError('Backup encryption is enabled, but no passphrase is set. Set a passphrase in Cloud storage settings.');
        return false;
      }

      final bytes = utf8.encode(stored);
      final media = drive.Media(
        Stream<List<int>>.value(bytes),
        bytes.length,
        contentType: 'application/json',
      );

      // NOTE: `parents` is writable on create but NOT on update.
      // For updates, Drive requires using addParents/removeParents instead.
      // (Otherwise you get: "The parents field is not directly writable in update requests".)
      final createMeta = drive.File(
        name: _latestFileName,
        parents: const ['appDataFolder'],
        appProperties: meta.toDriveAppProperties(),
      );
      final updateMeta = drive.File(
        name: _latestFileName,
        appProperties: meta.toDriveAppProperties(),
      );

      drive.File updated;
      if (fileId == null) {
        updated = await api.files.create(
          createMeta,
          uploadMedia: media,
          $fields: 'id,modifiedTime',
        );
      } else {
        updated = await api.files.update(
          updateMeta,
          fileId,
          uploadMedia: media,
          $fields: 'id,modifiedTime',
        );
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(prefLastUploadAtMs, exportedAtMs);
      // Successful upload means local is now the source-of-truth; clear any
      // previously detected conflict state.
      await prefs.remove(prefConflictPending);
      await prefs.remove(prefConflictRemoteModified);
      await prefs.remove(prefConflictDetectedAtMs);
      if (updated.modifiedTime != null) {
        await prefs.setString(prefLastRemoteModified, updated.modifiedTime!.toUtc().toIso8601String());
      }

      if (allowDailySnapshot) {
        await _maybeCreateDailySnapshot(api, updated.id!, exportedAtMs, meta);
      }

      await _clearLastError();
      return true;
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('upload latest', e);
        return false;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: uploadLatest failed: $msg');
      return false;
    }
  }

  /// Downloads the "latest" backup JSON.
  /// Returns null if nothing exists or not signed-in.
  Future<DriveDownloadResult?> downloadLatest() async {
    try {
      final api = await _api();
      if (api == null) return null;

      final fileId = await _findLatestFileId(api);
      if (fileId == null) return null;

      final meta = await api.files.get(
        fileId,
        $fields: 'id,modifiedTime,appProperties',
      ) as drive.File;

      final media = await api.files.get(
        fileId,
        downloadOptions: drive.DownloadOptions.fullMedia,
      );

      if (media is! drive.Media) return null;

      final bytes = <int>[];
      await for (final chunk in media.stream) {
        bytes.addAll(chunk);
      }

      final json = utf8.decode(bytes);

      final now = DateTime.now().millisecondsSinceEpoch;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(prefLastDownloadAtMs, now);
      if (meta.modifiedTime != null) {
        await prefs.setString(prefLastRemoteModified, meta.modifiedTime!.toUtc().toIso8601String());
      }

      await _clearLastError();
      return DriveDownloadResult(
        json: json,
        remoteModifiedTimeRfc3339: meta.modifiedTime?.toUtc().toIso8601String(),
        metadata: BackupMetadata.fromDriveAppProperties(
          meta.appProperties,
          exportedAtMsFallback: now,
        ),
      );
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('download latest', e);
        return null;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: downloadLatest failed: $msg');
      return null;
    }
  }

  /// Returns the remote modifiedTime of the "latest" backup without downloading
  /// the JSON payload.
  ///
  /// This is useful for cheap polling to detect remote changes.
  Future<String?> peekLatestRemoteModifiedTimeRfc3339() async {
    try {
      final api = await _api();
      if (api == null) return null;

      final fileId = await _findLatestFileId(api);
      if (fileId == null) return null;

      final meta = await api.files.get(
        fileId,
        $fields: 'id,modifiedTime',
      ) as drive.File;

      return meta.modifiedTime?.toUtc().toIso8601String();
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('peek latest', e);
        return null;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: peek latest failed: $msg');
      return null;
    }
  }

  /// Uploads the given JSON to Google Drive AppData folder as the active-session file.
  ///
  /// This file is intended to be small and updated periodically (heartbeat) while a
  /// focus session is running. It does NOT create snapshots.
  Future<bool> uploadActiveSession(String json) async {
    try {
      final api = await _api();
      if (api == null) return false;

      final fileId = await _findActiveSessionFileId(api);

      final exportedAtMs = DateTime.now().millisecondsSinceEpoch;

      // Best-effort metadata.
      final meta = await BackupMetadataService.instance.build(exportedAtMs: exportedAtMs);

      final stored = await BackupCryptoService.instance.maybeEncryptForStorage(json);

      // If user enabled encryption but hasn't set a passphrase yet, don't
      // silently upload plaintext.
      final encEnabled = await BackupCryptoService.instance.isEncryptionEnabled();
      if (encEnabled && !BackupCryptoService.instance.looksEncrypted(stored)) {
        await _setLastError(
          'Backup encryption is enabled, but no passphrase is set. Set a passphrase in Cloud storage settings.',
        );
        return false;
      }

      final bytes = utf8.encode(stored);
      final media = drive.Media(
        Stream<List<int>>.value(bytes),
        bytes.length,
        contentType: 'application/json',
      );

      final createMeta = drive.File(
        name: _activeSessionFileName,
        parents: const ['appDataFolder'],
        appProperties: meta.toDriveAppProperties(),
      );
      final updateMeta = drive.File(
        name: _activeSessionFileName,
        appProperties: meta.toDriveAppProperties(),
      );

      if (fileId == null) {
        await api.files.create(
          createMeta,
          uploadMedia: media,
          $fields: 'id,modifiedTime',
        );
      } else {
        await api.files.update(
          updateMeta,
          fileId,
          uploadMedia: media,
          $fields: 'id,modifiedTime',
        );
      }

      await _clearLastError();
      return true;
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('upload active session', e);
        return false;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: uploadActiveSession failed: $msg');
      return false;
    }
  }

  /// Downloads the active-session JSON.
  ///
  /// Returns null if nothing exists or not signed-in.
  Future<DriveDownloadResult?> downloadActiveSession() async {
    try {
      final api = await _api();
      if (api == null) return null;

      final fileId = await _findActiveSessionFileId(api);
      if (fileId == null) return null;

      final meta = await api.files.get(
        fileId,
        $fields: 'id,modifiedTime,appProperties',
      ) as drive.File;

      final media = await api.files.get(
        fileId,
        downloadOptions: drive.DownloadOptions.fullMedia,
      );

      if (media is! drive.Media) return null;

      final bytes = <int>[];
      await for (final chunk in media.stream) {
        bytes.addAll(chunk);
      }

      final json = utf8.decode(bytes);
      await _clearLastError();
      return DriveDownloadResult(
        json: json,
        remoteModifiedTimeRfc3339: meta.modifiedTime?.toUtc().toIso8601String(),
        metadata: BackupMetadata.fromDriveAppProperties(
          meta.appProperties,
          exportedAtMsFallback: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('download active session', e);
        return null;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: downloadActiveSession failed: $msg');
      return null;
    }
  }

  /// Reads the latest backup's Drive metadata (appProperties) without downloading the JSON payload.
  Future<DriveBackupPeekResult?> peekLatestBackupMetadata() async {
    try {
      final api = await _api();
      if (api == null) return null;

      final fileId = await _findLatestFileId(api);
      if (fileId == null) return null;

      final meta = await api.files.get(
        fileId,
        $fields: 'id,modifiedTime,appProperties',
      ) as drive.File;

      final now = DateTime.now().millisecondsSinceEpoch;

      return DriveBackupPeekResult(
        remoteModifiedTimeRfc3339: meta.modifiedTime?.toUtc().toIso8601String(),
        metadata: BackupMetadata.fromDriveAppProperties(meta.appProperties, exportedAtMsFallback: now),
      );
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('peek latest metadata', e);
        return null;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: peekLatestBackupMetadata failed: $msg');
      return null;
    }
  }

  /// Returns the remote modifiedTime of the active-session file without downloading.
  Future<String?> peekActiveSessionRemoteModifiedTimeRfc3339() async {
    try {
      final api = await _api();
      if (api == null) return null;

      final fileId = await _findActiveSessionFileId(api);
      if (fileId == null) return null;

      final meta = await api.files.get(
        fileId,
        $fields: 'id,modifiedTime',
      ) as drive.File;

      return meta.modifiedTime?.toUtc().toIso8601String();
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('peek active session', e);
        return null;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: peek active session failed: $msg');
      return null;
    }
  }

  /// Deletes the active-session file if it exists.
  Future<bool> deleteActiveSession() async {
    try {
      final api = await _api();
      if (api == null) return false;

      final fileId = await _findActiveSessionFileId(api);
      if (fileId == null) return true;

      await api.files.delete(fileId);
      await _clearLastError();
      return true;
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('delete active session', e);
        return false;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: deleteActiveSession failed: $msg');
      return false;
    }
  }

  /// Deletes all Drive AppData files created by this app:
  /// - focus_flutter_latest.json (and any accidental duplicates)
  /// - active_session.json (and duplicates)
  /// - focus_flutter_snapshot_*.json daily snapshots
  ///
  /// This does not touch local data.
  Future<bool> resetCloudData() async {
    try {
      final api = await _api();
      if (api == null) return false;

      // List files we own (appDataFolder) that match our naming scheme.
      // NOTE: Drive query language is limited; we keep it simple.
      final list = await api.files.list(
        spaces: 'appDataFolder',
        q: "trashed=false and (name='$_latestFileName' or name='$_activeSessionFileName' or name contains '$_snapshotPrefix')",
        $fields: 'files(id,name,modifiedTime)',
        pageSize: 200,
      );

      final files = list.files ?? const <drive.File>[];
      for (final f in files) {
        final id = f.id;
        if (id == null || id.isEmpty) continue;
        try {
          await api.files.delete(id);
        } catch (e) {
          // Keep going; attempt to delete as much as possible.
          debugPrint('DriveSyncService: resetCloudData delete failed (${f.name}): ${_formatApiError(e)}');
        }
      }

      await _clearLastError();
      return true;
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('reset cloud data', e);
        return false;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: resetCloudData failed: $msg');
      return false;
    }
  }

  /// Clears local sync/conflict metadata stored in SharedPreferences.
  ///
  /// Useful after resetting cloud data so the app can re-initialize cleanly.
  Future<void> clearLocalSyncMetadata() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefLastUploadAtMs);
      await prefs.remove(prefLastDownloadAtMs);
      await prefs.remove(prefLastAutoDownloadAtMs);
      await prefs.remove(prefLastLocalPersistAtMs);
      await prefs.remove(prefLastLocalSaveAtMs);
      await prefs.remove(prefLastRemoteModified);
      await prefs.remove(prefLastSnapshotAtMs);
      await prefs.remove(prefConflictPending);
      await prefs.remove(prefConflictRemoteModified);
      await prefs.remove(prefConflictDetectedAtMs);
      await prefs.remove(prefLastError);
      await prefs.remove(prefLastErrorAtMs);
    } catch (_) {
      // Best-effort.
    }
  }

  Future<String?> _findActiveSessionFileId(drive.DriveApi api) async {
    try {
      final list = await api.files.list(
        spaces: 'appDataFolder',
        q: "name='$_activeSessionFileName' and trashed=false",
        $fields: 'files(id,name,modifiedTime)',
        pageSize: 5,
      );

      final files = list.files ?? const <drive.File>[];
      if (files.isEmpty) return null;

      files.sort((a, b) {
        final at = a.modifiedTime?.millisecondsSinceEpoch ?? 0;
        final bt = b.modifiedTime?.millisecondsSinceEpoch ?? 0;
        return bt.compareTo(at);
      });

      return files.first.id;
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('list active session', e);
        return null;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: list active session failed: $msg');
      return null;
    }
  }

  Future<String?> _findLatestFileId(drive.DriveApi api) async {
    try {
      final list = await api.files.list(
        spaces: 'appDataFolder',
        q: "name='$_latestFileName' and trashed=false",
        $fields: 'files(id,name,modifiedTime)',
        pageSize: 5,
      );

      final files = list.files ?? const <drive.File>[];
      if (files.isEmpty) return null;

      // If duplicates exist, prefer newest.
      files.sort((a, b) {
        final at = a.modifiedTime?.millisecondsSinceEpoch ?? 0;
        final bt = b.modifiedTime?.millisecondsSinceEpoch ?? 0;
        return bt.compareTo(at);
      });

      return files.first.id;
    } catch (e) {
      if (_isUnauthorizedApiError(e)) {
        await _handleUnauthorized('list latest', e);
        return null;
      }
      final msg = _formatApiError(e);
      await _setLastError(msg);
      debugPrint('DriveSyncService: list latest failed: $msg');
      return null;
    }
  }

  Future<void> _maybeCreateDailySnapshot(
    drive.DriveApi api,
    String latestFileId,
    int exportedAtMs,
    BackupMetadata baseMeta,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(prefLastSnapshotAtMs) ?? 0;

    final lastDate = DateTime.fromMillisecondsSinceEpoch(last);
    final nowDate = DateTime.fromMillisecondsSinceEpoch(exportedAtMs);

    final sameDay = lastDate.year == nowDate.year && lastDate.month == nowDate.month && lastDate.day == nowDate.day;
    if (sameDay) return;

    final stamp = nowDate.toUtc().toIso8601String().replaceAll(':', '').replaceAll('.', '');
    final snapshotName = 'focus_flutter_snapshot_$stamp.json';

    try {
      await api.files.copy(
        drive.File(
          name: snapshotName,
          parents: const ['appDataFolder'],
          appProperties: {
            ...baseMeta.toDriveAppProperties(),
            'snapshotOf': _latestFileName,
          },
        ),
        latestFileId,
        $fields: 'id',
      );
    } catch (e) {
      // Snapshot is best-effort; we still want the main upload to be considered successful.
      final msg = _formatApiError(e);
      await _setLastError('Snapshot failed: $msg');
      debugPrint('DriveSyncService: snapshot copy failed: $msg');
      return;
    }

    await prefs.setInt(prefLastSnapshotAtMs, exportedAtMs);
  }
}

class _BearerClient extends http.BaseClient {
  final http.Client _inner;
  final String _token;

  _BearerClient(this._inner, this._token);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_token';
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}
