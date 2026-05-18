import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'env_file_service.dart';

class EnvFileServiceImpl implements EnvFileService {
  EnvFileServiceImpl._();
  static final EnvFileServiceImpl instance = EnvFileServiceImpl._();

  @override
  Future<String?> findDefaultEnvPath() async {
    // Always prefer an app-owned file so it works on Android/Windows without
    // requiring access to the project directory.
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}.env').path;
  }

  @override
  Future<String?> readEnv({required String path}) async {
    final f = File(path);
    if (!await f.exists()) return null;
    return f.readAsString();
  }

  @override
  Future<void> writeEnv({required String path, required String contents}) async {
    final f = File(path);
    await f.parent.create(recursive: true);
    await f.writeAsString(contents);
  }

  @override
  Future<bool> ensureExists({required String path}) async {
    try {
      final f = File(path);
      if (await f.exists()) return true;
      await f.parent.create(recursive: true);
      await f.writeAsString(
        '# Disciplo runtime env (.env)\n'
        '#\n'
        '# This file is editable from inside the app (Settings → Runtime env).\n'
        '# Values here are read at runtime on supported platforms.\n'
        '#\n'
        '# WARNING: This file is stored in plain text in app storage.\n'
        '# Avoid putting secrets here when possible.\n'
        '#\n'
        '# Example:\n'
        '# GOOGLE_OAUTH_DESKTOP_CLIENT_ID=...\n'
        '\n',
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
