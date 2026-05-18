import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/services/dotenv_rewriter.dart';

void main() {
  group('DotEnvRewriter.rewrite', () {
    test('preserves comments and updates/clears keys in-place', () {
      const raw = '# Header\nFOO=1\nBAR=2\n# Tail\n';

      final out = DotEnvRewriter.rewrite(
        raw: raw,
        setValues: const {'FOO': '9'},
        clearKeys: const {'BAR'},
      );

      expect(out, contains('# Header'));
      expect(out, contains('# Tail'));
      expect(out, contains('FOO=9'));
      expect(out, contains('BAR='));
      expect(out, isNot(contains('FOO=1')));
      expect(out, isNot(contains('BAR=2')));
    });

    test('removes all occurrences of a key', () {
      const raw = 'A=1\n# keep\nA=2\nB=3\n';

      final out = DotEnvRewriter.rewrite(
        raw: raw,
        removeKeys: const {'A'},
      );

      expect(out, isNot(contains('A=')));
      expect(out, contains('# keep'));
      expect(out, contains('B=3'));
    });

    test('appends missing keys under a marker', () {
      const raw = '# Only a comment\n';

      final out = DotEnvRewriter.rewrite(
        raw: raw,
        setValues: const {'NEW_KEY': 'abc'},
      );

      expect(out, contains('# Only a comment'));
      expect(out, contains('# --- Disciplo runtime env (managed) ---'));
      expect(out, contains('NEW_KEY=abc'));
    });

    test('preserves CRLF newline style when present', () {
      const raw = 'A=1\r\nB=2\r\n';

      final out = DotEnvRewriter.rewrite(
        raw: raw,
        setValues: const {'B': '9'},
      );

      expect(out, contains('A=1\r\n'));
      expect(out, contains('B=9\r\n'));
      expect(out.contains('\r\n'), isTrue);
    });
  });
}
