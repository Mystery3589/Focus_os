import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/services/runtime_env_service.dart';
import '../../shared/widgets/app_toast.dart';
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

  static const List<String> _publicKeys = <String>[
    // Google Drive OAuth (desktop)
    'GOOGLE_OAUTH_DESKTOP_CLIENT_ID',

    // Finance
    'FINANCE_FX_PROVIDER',

    // AI (optional)
    'AI_PROVIDER',
    'HF_TEXT_MODEL',
    'HF_TEXT_TIMEOUT_MS',
    'MISSION_AI_PROVIDER',
    'HF_MISSION_ENHANCER_MODEL',
    'HF_MISSION_ENHANCER_TIMEOUT_MS',
    'WELLBEING_AI_PROVIDER',
    'HF_WELLBEING_MODEL',
    'HF_WELLBEING_TIMEOUT_MS',
    'HABIT_DOMAIN_AI_PROVIDER',
  ];

  static const List<String> _secretKeys = <String>[
    // Google Drive OAuth (desktop)
    'GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET',

    // Hugging Face
    'HF_API_TOKEN',

    // Finance
    'FINANCE_FX_API_KEY',
  ];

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
      AppToast.show(context, message: 'Saved runtime env.');
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  bool _hasAnySecretKeysInEditor() {
    final raw = _controller.text;
    if (raw.trim().isEmpty) return false;
    for (final key in _secretKeys) {
      // Cheap check is enough; raw editor is plain text.
      if (raw.contains('$key=')) return true;
    }
    return false;
  }

  void _removeKeysFromEditor(Set<String> keysToRemove) {
    final lines = _controller.text.split(RegExp(r'\r?\n'));
    final out = <String>[];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        out.add(line);
        continue;
      }

      final exportPrefix = trimmed.startsWith('export ');
      final candidate = exportPrefix ? trimmed.substring('export '.length).trimLeft() : trimmed;
      final eq = candidate.indexOf('=');
      if (eq <= 0) {
        out.add(line);
        continue;
      }

      final key = candidate.substring(0, eq).trim();
      if (keysToRemove.contains(key)) {
        // Drop this line.
        continue;
      }
      out.add(line);
    }

    // Preserve trailing newline behavior (TextField is fine either way).
    _controller.text = out.join('\n');
    setState(() {});
  }

  void _appendMissingPublicKeys() {
    final existing = RuntimeEnvService.instance.values.keys.toSet();
    final missing = _publicKeys.where((k) => !existing.contains(k)).toList(growable: false);
    if (missing.isEmpty) {
      AppToast.show(context, message: 'Public keys already present.');
      return;
    }

    final buf = StringBuffer(_controller.text);
    if (!buf.toString().endsWith('\n')) buf.writeln();
    buf.writeln('# --- Public keys (added) ---');
    for (final k in missing) {
      buf.writeln('$k=');
    }
    buf.writeln();
    _controller.text = buf.toString();
    setState(() {});
    AppToast.show(context, message: 'Added ${missing.length} public key${missing.length == 1 ? '' : 's'} (blank).');
  }

  @override
  Widget build(BuildContext context) {
    final hasSecrets = !_loading && _hasAnySecretKeysInEditor();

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
                      'Security note: anything you put here is stored as plain text in app storage. '
                      'Avoid storing secrets here when possible.',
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

              if (hasSecrets) ...[
                const SizedBox(height: 12),
                CyberCard(
                  padding: AppTheme.cardPaddingStandard,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Secrets detected in runtime env',
                        style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'This file is stored in plain text in app storage. Consider removing secrets from here and using safer options (like build-time defines) when possible.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _removeKeysFromEditor(_secretKeys.toSet()),
                            icon: const Icon(LucideIcons.trash2, size: 16, color: Colors.redAccent),
                            label: const Text('Remove secret lines'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              side: const BorderSide(color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Public keys', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      _publicKeys.join('\n') + '\n',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25, fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _loading ? null : _appendMissingPublicKeys,
                          icon: const Icon(LucideIcons.plus, size: 16),
                          label: const Text('Insert missing public keys'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.textSecondary,
                            side: const BorderSide(color: AppTheme.borderColor),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('Secret keys (avoid storing here)', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      _secretKeys.join('\n') + '\n',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25, fontFamily: 'monospace'),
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
