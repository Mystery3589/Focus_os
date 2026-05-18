import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/services/mentor_ai_service.dart';

void main() {
  test('MentorAiService.reply returns empty for empty question', () async {
    final out = await MentorAiService.reply(question: '   ');
    expect(out, '');
  });

  test('MentorAiService.reply returns deterministic local guidance by default', () async {
    final out = await MentorAiService.reply(question: 'I need to implement a bug fix in my Flutter app. What next?');

    // We only assert on stable structure, not exact wording.
    expect(out, contains('Quick read:'));
    expect(out, contains('Next 10 minutes:'));
    expect(out, contains('If stuck, ask yourself:'));

    // Should not explode in length.
    expect(out.length, lessThan(4000));
  });
}
