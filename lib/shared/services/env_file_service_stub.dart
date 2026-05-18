import 'env_file_service.dart';

/// Web/unsupported implementation.
class EnvFileServiceImpl implements EnvFileService {
  EnvFileServiceImpl._();
  static final EnvFileServiceImpl instance = EnvFileServiceImpl._();

  @override
  Future<String?> findDefaultEnvPath() async => null;

  @override
  Future<String?> readEnv({required String path}) async => null;

  @override
  Future<void> writeEnv({required String path, required String contents}) async {
    throw UnsupportedError('Editing .env is not supported on this platform.');
  }

  @override
  Future<bool> ensureExists({required String path}) async => false;
}
