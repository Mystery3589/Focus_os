import 'package:flutter/material.dart';

import '../../config/theme.dart';
import 'cyber_card.dart';

/// Canonical premium empty state pattern.
///
/// Keeps empty states consistent across sections (icon + title + message + CTA).
class PremiumEmptyState extends StatelessWidget {
  final Widget icon;
  final String title;
  final String? message;
  final List<Widget> actions;

  /// When true, wraps contents in a [CyberCard].
  final bool wrapInCard;

  final EdgeInsetsGeometry padding;
  final double maxWidth;

  const PremiumEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actions = const [],
    this.wrapInCard = true,
    this.padding = const EdgeInsets.all(18),
    this.maxWidth = 520,
  });

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
          color: AppTheme.textPrimary,
          fontWeight: FontWeight.w800,
        ) ??
        const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800);

    final messageStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppTheme.textSecondary,
          height: 1.4,
        ) ??
        const TextStyle(color: AppTheme.textSecondary, height: 1.4);

    final hasMessage = message != null && message!.trim().isNotEmpty;

    Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconTheme(
          data: const IconThemeData(color: AppTheme.primary, size: 36),
          child: icon,
        ),
        const SizedBox(height: 10),
        Text(title, textAlign: TextAlign.center, style: titleStyle),
        if (hasMessage) ...[
          const SizedBox(height: 6),
          Text(message!, textAlign: TextAlign.center, style: messageStyle),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: actions,
          ),
        ],
      ],
    );

    content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: wrapInCard
          ? CyberCard(padding: padding, child: content)
          : Padding(padding: padding, child: content),
    );

    return content;
  }
}
