import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/user_stats.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class AppDataScreen extends ConsumerStatefulWidget {
  const AppDataScreen({super.key});

  @override
  ConsumerState<AppDataScreen> createState() => _AppDataScreenState();
}

class _AppDataScreenState extends ConsumerState<AppDataScreen> with TickerProviderStateMixin {
  late final TabController _tabController;
  late TextEditingController _settingsController;
  late TextEditingController _fullController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final notifier = ref.read(userProvider.notifier);
    final full = notifier.exportUserStatsJson(pretty: true);
    final uiJson = const JsonEncoder.withIndent('  ').convert(ref.read(userProvider).ui.toJson());
    _fullController = TextEditingController(text: full);
    _settingsController = TextEditingController(text: uiJson);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _settingsController.dispose();
    _fullController.dispose();
    super.dispose();
  }

  Future<void> _copyCurrent() async {
    final text = _tabController.index == 0 ? _settingsController.text : _fullController.text;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    AppToast.show(context, message: 'Copied JSON to clipboard.');
  }

  Future<void> _validateCurrent() async {
    setState(() => _error = null);
    final text = _tabController.index == 0 ? _settingsController.text : _fullController.text;
    try {
      final decoded = jsonDecode(text);
      if (_tabController.index == 0) {
        if (decoded is! Map<String, dynamic>) throw Exception('Settings JSON must be an object');
        // Try to create UiSettings to validate shape
        UiSettings.fromJson(decoded);
      } else {
        if (decoded is! Map<String, dynamic>) throw Exception('Full state JSON must be an object');
        // Light validation: ensure top-level keys exist (name, ui)
        if (!decoded.containsKey('name') || !decoded.containsKey('ui')) throw Exception('Missing top-level keys');
      }
      AppToast.show(context, message: 'Valid JSON');
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  Future<void> _applyCurrent() async {
    final notifier = ref.read(userProvider.notifier);
    if (_tabController.index == 0) {
      // Settings only
      try {
        final decoded = jsonDecode(_settingsController.text);
        if (decoded is! Map<String, dynamic>) throw Exception('Settings JSON must be an object');
        final settings = UiSettings.fromJson(decoded);
        notifier.updateUiSettings(settings);
        if (!mounted) return;
        AppToast.show(context, message: 'Settings applied.');
      } catch (e) {
        setState(() => _error = e.toString());
      }
    } else {
      // Full state - confirm destructive
      // Show a diff preview before confirming destructive import.
      final current = ref.read(userProvider.notifier).exportUserStatsJson(pretty: true);
      String incomingPretty;
      try {
        final decoded = jsonDecode(_fullController.text);
        incomingPretty = const JsonEncoder.withIndent('  ').convert(decoded);
      } catch (_) {
        incomingPretty = _fullController.text;
      }

      final diff = _computeSimpleLineDiff(current, incomingPretty);

      final ok = await showDialog<bool>(
        context: context,
        builder: (dctx) => AlertDialog(
          backgroundColor: AppTheme.cardBg,
          title: const Text('Import JSON?'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Importing full JSON will overwrite all local data. This action cannot be undone.'),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: SelectableText(diff, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.of(dctx).pop(true), child: const Text('Import')),
          ],
        ),
      );
      if (ok != true) return;
      final res = await notifier.importUserStatsJson(_fullController.text);
      if (!mounted) return;
      if (res) {
        AppToast.show(context, message: 'Full state imported.');
      } else {
        setState(() => _error = 'Import failed: invalid payload');
      }
    }
  }

  /// Very small line-based diff helper. Marks added lines with '+' and removed
  /// lines with '-' and unchanged with ' '. This is intentionally simple and
  /// meant for previewing JSON differences only.
  String _computeSimpleLineDiff(String a, String b) {
    final aLines = a.split('\n');
    final bLines = b.split('\n');
    final sb = StringBuffer();
    final maxLen = (aLines.length > bLines.length) ? aLines.length : bLines.length;
    for (var i = 0; i < maxLen; i++) {
      final al = i < aLines.length ? aLines[i] : null;
      final bl = i < bLines.length ? bLines[i] : null;
      if (al == bl) {
        sb.writeln('  ${al ?? ''}');
      } else {
        if (al != null) sb.writeln('- $al');
        if (bl != null) sb.writeln('+ $bl');
      }
    }
    return sb.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: const Icon(LucideIcons.chevronLeft), onPressed: () => Navigator.of(context).pop()),
        title: const Text('App data', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(tooltip: 'Copy', onPressed: _copyCurrent, icon: const Icon(LucideIcons.copy)),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [Tab(text: 'Settings'), Tab(text: 'Full state')],
        ),
      ),
      body: PageEntrance(
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildEditor(_settingsController, 'Edit UI settings JSON here'),
            _buildEditor(_fullController, 'Edit full app JSON here (destructive)'),
          ],
        ),
      ),
    );
  }

  Widget _buildEditor(TextEditingController controller, String hint) {
    return SingleChildScrollView(
      padding: AppTheme.cardPaddingStandard,
      child: CyberCard(
        padding: AppTheme.cardPaddingDense,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(hint, style: const TextStyle(color: AppTheme.textSecondary)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: TextField(
                controller: controller,
                maxLines: 20,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: AppTheme.textPrimary),
                decoration: const InputDecoration(border: InputBorder.none),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text('Error: $_error', style: const TextStyle(color: Colors.redAccent)),
            ],
            const SizedBox(height: 12),
            Row(children: [
              ElevatedButton(
                onPressed: _validateCurrent,
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                child: const Text('Validate'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: _applyCurrent, child: const Text('Apply')),
              const SizedBox(width: 8),
              TextButton(onPressed: () {
                final notifier = ref.read(userProvider.notifier);
                final backup = notifier.exportUserStatsJson(pretty: true);
                setState(() {
                  _fullController.text = backup;
                  _settingsController.text = const JsonEncoder.withIndent('  ').convert(ref.read(userProvider).ui.toJson());
                  _error = null;
                });
              }, child: const Text('Reset')),
            ]),
          ],
        ),
      ),
    );
  }
}
