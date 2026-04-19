import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class AppDataScreen extends ConsumerWidget {
  const AppDataScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final json = ref.read(userProvider.notifier).exportUserStatsJson(pretty: true);

    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: json));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copied app data to clipboard.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text('App data', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Copy',
            onPressed: copy,
            icon: const Icon(LucideIcons.copy),
          ),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: AppTheme.cardPaddingStandard,
          child: CyberCard(
            padding: AppTheme.cardPaddingDense,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'This is the current saved user state (JSON). You can copy it for debugging, backups, or manual editing.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: SelectableText(
                    json,
                    style: const TextStyle(color: AppTheme.textPrimary, fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: copy,
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                  icon: const Icon(LucideIcons.copy, size: 18),
                  label: const Text('Copy to clipboard'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
