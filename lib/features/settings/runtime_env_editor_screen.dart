import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/services/runtime_env_service.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/premium_skeleton.dart';

class RuntimeEnvEditorScreen extends StatefulWidget {
  const RuntimeEnvEditorScreen({super.key});

  @override
  State<RuntimeEnvEditorScreen> createState() => _RuntimeEnvEditorScreenState();
}

class _RuntimeEnvEditorScreenState extends State<RuntimeEnvEditorScreen> {
  final _controller = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _path;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Ensure initialized (safe to call multiple times).
      if (!RuntimeEnvService.instance.isInitialized) {
        await RuntimeEnvService.instance.init();
      } else {
        await RuntimeEnvService.instance.reload();
      }

      final path = RuntimeEnvService.instance.envPath;
      _path = path;

      if (kIsWeb || path == null) {
        _controller.text = '# Runtime env is not available on this platform.';
      } else {
        // We don’t currently preserve comments when saving through key/value.
        // This editor is raw-text so users can keep comments if they want.
        // We re-read the file by asking RuntimeEnvService to parse after save.
        // For loading the raw text, we reconstruct from parsed values if needed.
        final values = RuntimeEnvService.instance.values;
        if (values.isEmpty) {
          _controller.text =
              '# Disciplo runtime env (.env)\n'
              '#\n'
              '# Put KEY=VALUE pairs here. Changes are read at runtime.\n'
              '# Some features may require navigating back/reopening screens to re-init.\n'
              '\n';
        } else {
          final buf = StringBuffer();
          buf.writeln('# Disciplo runtime env (.env)');
          buf.writeln('# Edited from inside the app.');
          buf.writeln();
          final keys = values.keys.toList()..sort();
          for (final k in keys) {
            buf.writeln('$k=${values[k] ?? ''}');
          }
          buf.writeln();
          _controller.text = buf.toString();
        }
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await RuntimeEnvService.instance.saveRaw(_controller.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved runtime env.')),
      );
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text('Runtime env (.env)', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _loading ? null : () => unawaited(_load()),
          ),
          TextButton(
            onPressed: (_loading || _saving) ? null : () => unawaited(_save()),
            child: _saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CyberCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Edit runtime configuration',
                      style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'This is an app-owned `.env` file stored in the app data directory. '
                      'It works on Android and Windows without rebuilding.\n\n'
                      'Security note: anything you put here is stored as plain text in app storage.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                    ),
                    const SizedBox(height: 10),
                    if (_path != null)
                      Text(
                        'Path: $_path',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              CyberCard(
                padding: AppTheme.cardPaddingDense,
                child: _loading
                    ? const SizedBox(
                        height: 160,
                        child: Padding(
                          padding: EdgeInsets.all(14),
                          child: PremiumSkeletonColumn(lines: 6, lineHeight: 11, gap: 10),
                        ),
                      )
                    : TextField(
                        controller: _controller,
                        keyboardType: TextInputType.multiline,
                        minLines: 12,
                        maxLines: null,
                        style: const TextStyle(color: AppTheme.textPrimary, fontFamily: 'monospace', fontSize: 12),
                        decoration: const InputDecoration(
                          hintText: 'KEY=VALUE',
                          border: InputBorder.none,
                        ),
                      ),
              ),
              const SizedBox(height: 10),
              CyberCard(
                padding: AppTheme.cardPaddingStandard,
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Common keys', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800)),
                    SizedBox(height: 8),
                    Text(
                      'GOOGLE_OAUTH_DESKTOP_CLIENT_ID\n'
                      'GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET\n',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25, fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
