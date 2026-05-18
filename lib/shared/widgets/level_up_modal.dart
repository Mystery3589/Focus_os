import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../config/theme.dart';
import '../services/sound_manager.dart';

class LevelUpModal extends StatefulWidget {
  final int newLevel;
  final int aiAllocatedPoints;
  final int userBonusPoints;
  final VoidCallback onDismiss;

  const LevelUpModal({
    super.key,
    required this.newLevel,
    required this.aiAllocatedPoints,
    required this.userBonusPoints,
    required this.onDismiss,
  });

  @override
  State<LevelUpModal> createState() => _LevelUpModalState();
}

class _LevelUpModalState extends State<LevelUpModal> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _controller.forward();

    // Play level-up sound
    SoundManager().playLevelUp();

    // Auto-dismiss after 4 seconds
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) {
        widget.onDismiss();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    final leveledUpTitle = Text(
      'LEVELED UP!',
      style: TextStyle(
        color: AppTheme.primary,
        fontSize: 32,
        fontWeight: FontWeight.bold,
        letterSpacing: 3,
        shadows: [
          Shadow(
            color: AppTheme.primary.withValues(alpha: 0.8),
            blurRadius: 20,
          ),
        ],
      ),
    );

    final leveledUpTitleAnimated = reduceMotion
        ? leveledUpTitle
        : leveledUpTitle
            .animate(onPlay: (controller) => controller.repeat(reverse: true))
            .shimmer(duration: 2000.ms, color: AppTheme.primary.withValues(alpha: 0.5))
            .then()
            .shake(duration: 500.ms, hz: 2);

    final levelBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'NEW LEVEL: ',
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 16,
            ),
          ),
          Text(
            '${widget.newLevel}',
            style: const TextStyle(
              color: AppTheme.primary,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    final levelBadgeAnimated = reduceMotion
        ? levelBadge
        : levelBadge
            .animate()
            .fadeIn(delay: 200.ms, duration: 400.ms)
            .slideY(begin: 0.2, end: 0);

    final statAwardPanel = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.background.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          const Text(
            'Stat points awarded',
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 12,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'AI allocated: +${widget.aiAllocatedPoints}',
            style: const TextStyle(
              color: AppTheme.primary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (widget.userBonusPoints > 0) ...[
            const SizedBox(height: 6),
            Text(
              'You earned: +${widget.userBonusPoints} stat point',
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );

    final statAwardPanelAnimated = reduceMotion
        ? statAwardPanel
        : statAwardPanel
            .animate()
            .fadeIn(delay: 400.ms, duration: 400.ms)
            .slideY(begin: 0.3, end: 0);

    final dismissHint = Text(
      'Tap anywhere to dismiss',
      style: TextStyle(
        color: AppTheme.textSecondary.withValues(alpha: 0.6),
        fontSize: 11,
        fontStyle: FontStyle.italic,
      ),
    );

    final dismissHintAnimated = reduceMotion
        ? dismissHint
        : dismissHint
            .animate(onPlay: (controller) => controller.repeat())
            .fadeIn(duration: 1500.ms)
            .then()
            .fadeOut(duration: 1500.ms);

    final modal = Container(
      constraints: const BoxConstraints(maxWidth: 400),
      margin: const EdgeInsets.symmetric(horizontal: 32),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.5), width: 2),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.3),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTheme.primary.withValues(alpha: 0.3)),
              ),
            ),
            child: const Text(
              'Notification',
              style: TextStyle(
                color: AppTheme.primary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
              ),
            ),
          ),

          // Content
          Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              children: [
                // "LEVELED UP!" text with glow effect
                leveledUpTitleAnimated,

                const SizedBox(height: 24),

                // Level number
                levelBadgeAnimated,

                const SizedBox(height: 16),

                // Stat increases
                statAwardPanelAnimated,

                const SizedBox(height: 24),

                // Tap to dismiss hint
                dismissHintAnimated,
              ],
            ),
          ),
        ],
      ),
    );

    final content = Center(
      child: reduceMotion
          ? modal
          : modal
              .animate()
              .custom(
                duration: 600.ms,
                curve: Curves.easeOut,
                builder: (context, value, child) {
                  // Solo Modal Expand animation
                  if (value < 0.5) {
                    // First half: expand horizontally
                    return Transform.scale(
                      scaleX: value * 2,
                      scaleY: 0.1,
                      child: Opacity(
                        opacity: 1.0,
                        child: child,
                      ),
                    );
                  } else {
                    // Second half: expand vertically
                    final progress = (value - 0.5) * 2;
                    return Transform.scale(
                      scaleX: 1.0,
                      scaleY: 0.1 + (0.9 * progress),
                      child: Opacity(
                        opacity: 1.0,
                        child: child,
                      ),
                    );
                  }
                },
              ),
    );

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.escape): ActivateIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (intent) {
              widget.onDismiss();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Semantics(
            label: 'Dismiss notification',
            button: true,
            child: Material(
              color: Colors.black.withValues(alpha: 0.8),
              child: InkWell(
                onTap: widget.onDismiss,
                focusColor: AppTheme.primary.withValues(alpha: 0.12),
                overlayColor: WidgetStateProperty.all(AppTheme.primary.withValues(alpha: 0.06)),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
