import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/services/backup_crypto_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('BackupCryptoService.testPassphraseRoundtrip returns true for a normal passphrase', () async {
    final ok = await BackupCryptoService.instance.testPassphraseRoundtrip('correct horse battery staple');
    expect(ok, isTrue);
  });

  test('BackupCryptoService.testPassphraseRoundtrip rejects empty passphrases', () async {
    final ok = await BackupCryptoService.instance.testPassphraseRoundtrip('   ');
    expect(ok, isFalse);
  });
}
