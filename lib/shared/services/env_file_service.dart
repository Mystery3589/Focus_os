import 'env_file_service_stub.dart'
    if (dart.library.io) 'env_file_service_io.dart' as impl;

/// A tiny abstraction for reading/writing a `.env` file.
///
/// We use conditional imports so the app still compiles for Web.
abstract class EnvFileService {
  static EnvFileService get instance => impl.EnvFileServiceImpl.instance;

  /// Attempts to locate a reasonable default `.env` file.
  ///
  /// In debug/dev runs on desktop, this often resolves to `./.env`.
  /// Falls back to an app-support `.env` when available.
  Future<String?> findDefaultEnvPath();

  Future<String?> readEnv({required String path});

  Future<void> writeEnv({required String path, required String contents});

  /// Ensures the file exists (creating parent directories when needed) and returns true on success.
  Future<bool> ensureExists({required String path});
}
