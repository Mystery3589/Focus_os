import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';

import 'package:focus_flutter/config/theme.dart';
import 'package:focus_flutter/shared/widgets/cyber_card.dart';
import 'package:focus_flutter/shared/widgets/kpi_tile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Ensure the app font is available for deterministic text layout.
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/inter/InterVariable.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/InterVariable-Italic.ttf'));
    await loader.load();
  });

  tearDown(() {
    final binding = TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.clearAllTestValues();
  });

  Widget wrapForGolden(Widget child, {Size surfaceSize = const Size(420, 260)}) {
    return MaterialApp(
      theme: AppTheme.darkTheme.copyWith(
        extensions: const <ThemeExtension<dynamic>>[
          AppUiDensity(compact: false),
        ],
      ),
      home: MediaQuery(
        data: MediaQueryData(
          size: surfaceSize,
          devicePixelRatio: 1.0,
          disableAnimations: true,
        ),
        child: Material(
          color: AppTheme.background,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> pumpGolden(WidgetTester tester, Widget child, {Size surfaceSize = const Size(420, 260)}) async {
    await tester.binding.setSurfaceSize(surfaceSize);
    await tester.pumpWidget(wrapForGolden(child, surfaceSize: surfaceSize));
    await tester.pumpAndSettle();
  }

  testWidgets('CyberCard (standard)', (tester) async {
    await pumpGolden(
      tester,
      CyberCard(
        padding: AppTheme.cardPaddingStandard,
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('CyberCard', style: TextStyle(fontWeight: FontWeight.w900)),
            SizedBox(height: 8),
            Text('Standard variant with restrained border + shadow.'),
          ],
        ),
      ),
      surfaceSize: const Size(420, 240),
    );

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cyber_card_standard.png'),
    );
  });

  testWidgets('CyberCard (hero)', (tester) async {
    await pumpGolden(
      tester,
      CyberCard(
        variant: CyberCardVariant.hero,
        showCornerAccents: true,
        padding: AppTheme.cardPaddingStandard,
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Hero card', style: TextStyle(fontWeight: FontWeight.w900)),
            SizedBox(height: 8),
            Text('Gradient surface + corner accents.'),
          ],
        ),
      ),
      surfaceSize: const Size(420, 240),
    );

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cyber_card_hero.png'),
    );
  });

  testWidgets('KpiTile', (tester) async {
    await pumpGolden(
      tester,
      const KpiTile(
        label: 'Focus minutes',
        value: '125',
        subtitle: 'Last 7 days',
        icon: LucideIcons.timer,
      ),
      surfaceSize: const Size(420, 240),
    );

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/kpi_tile.png'),
    );
  });
}
