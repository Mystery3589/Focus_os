import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/services/dotenv_rewriter.dart';
import '../../shared/services/env_file_service.dart';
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

  /// Raw file contents loaded from disk (never displayed).
  String _raw = '';

  /// Parsed env map (contains values, but UI never displays them).
  Map<String, String> _stored = const {};

  /// User-entered overrides. Blank means "no change".
  final Map<String, String> _overrides = <String, String>{};

  /// Explicit clear operations (separate from blank override).
  final Set<String> _clearKeys = <String>{};

  /// Explicit remove operations (delete the key line(s)).
  final Set<String> _removeKeys = <String>{};

  /// User-added keys that may not exist in the file yet.
  final Set<String> _addedKeys = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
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
        _raw = '';
        _stored = const {};
      } else {
        // Load the raw file for rewrite-on-save (do not display it).
        final raw = await EnvFileService.instance.readEnv(path: path);
        _raw = raw ?? '';
        _stored = RuntimeEnvService.instance.values;
      }

      // Reset draft state on reload so we never accidentally show stored values.
      _overrides.clear();
      _clearKeys.clear();
      _removeKeys.clear();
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
      final path = _path;
      if (kIsWeb || path == null) return;

      final setValues = <String, String>{};
      for (final entry in _overrides.entries) {
        final v = entry.value;
        if (v.trim().isEmpty) continue; // blank = no change
        setValues[entry.key] = v;
      }

      final newRaw = DotEnvRewriter.rewrite(
        raw: _raw,
        setValues: setValues,
        clearKeys: _clearKeys,
        removeKeys: _removeKeys,
      );

      await RuntimeEnvService.instance.saveRaw(newRaw);
      _raw = newRaw;
      _stored = RuntimeEnvService.instance.values;

      // Clear drafts after save.
      _overrides.clear();
      _clearKeys.clear();
      _removeKeys.clear();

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

  bool _isStoredSet(String key) {
    final v = _stored[key];
    return v != null && v.isNotEmpty;
  }

  bool _hasAnyStoredSecrets() {
    for (final key in _secretKeys) {
      if (_isStoredSet(key)) return true;
    }
    return false;
  }

  List<String> _customKeysForUi() {
    final publicSet = _publicKeys.toSet();
    final secretSet = _secretKeys.toSet();

    final all = <String>{
      ..._stored.keys,
      ..._overrides.keys,
      ..._clearKeys,
      ..._removeKeys,
      ..._addedKeys,
    };

    final out = all.difference(publicSet).difference(secretSet).toList()
      ..sort();
    return out;
  }

  void _setOverrideDraft(String key, String value) {
    // If user types a value, it overrides existing stored values and clears any
    // pending clear/remove operations.
    setState(() {
      if (value.trim().isEmpty) {
        _overrides.remove(key);
      } else {
        _overrides[key] = value;
        _clearKeys.remove(key);
        _removeKeys.remove(key);
      }
    });
  }

  void _toggleClear(String key) {
    setState(() {
      if (_clearKeys.contains(key)) {
        _clearKeys.remove(key);
      } else {
        _clearKeys.add(key);
        _removeKeys.remove(key);
        _overrides.remove(key);
      }
    });
  }

  void _toggleRemove(String key) {
    setState(() {
      if (_removeKeys.contains(key)) {
        _removeKeys.remove(key);
      } else {
        _removeKeys.add(key);
        _clearKeys.remove(key);
        _overrides.remove(key);
      }
    });
  }

  Future<void> _addCustomVariableDialog() async {
    final keyController = TextEditingController();
    final valueController = TextEditingController();

    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('Add variable'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: keyController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Key',
                    hintText: 'MY_ENV_KEY',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: valueController,
                  decoration: const InputDecoration(
                    labelText: 'Override value (optional)',
                    hintText: 'Leave blank to add key only',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Add'),
              ),
            ],
          );
        },
      );

      if (result != true || !mounted) return;

      final key = keyController.text.trim();
      final value = valueController.text;

      final keyOk = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(key);
      if (!keyOk) {
        AppToast.show(
          context,
          message: 'Invalid key. Use letters/numbers/underscore.',
        );
        return;
      }

      setState(() {
        _addedKeys.add(key);
        if (value.trim().isNotEmpty) {
          _overrides[key] = value;
          _clearKeys.remove(key);
          _removeKeys.remove(key);
        }
      });
    } finally {
      keyController.dispose();
      valueController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final runtimeAvailable = !(kIsWeb || _path == null);
    final hasStoredSecrets =
        runtimeAvailable && !_loading && _hasAnyStoredSecrets();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Runtime env (.env)',
          style: TextStyle(
            color: AppTheme.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _loading ? null : () => unawaited(_load()),
          ),
          TextButton(
            onPressed: (_loading || _saving || !runtimeAvailable)
                ? null
                : () => unawaited(_save()),
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Save',
                    style: TextStyle(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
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
                      style: TextStyle(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'This is an app-owned `.env` file stored in the app data directory. '
                      'It works on Android and Windows without rebuilding.\n\n'
                      'For safety, this screen NEVER shows stored values. It only shows which variables exist, '
                      'and lets you override them.\n\n'
                      'Security note: values are still stored as plain text on disk. Avoid storing secrets here when possible.',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_path != null)
                      Text(
                        'Path: $_path',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    if (!runtimeAvailable) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Runtime env is not available on this platform.',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (hasStoredSecrets) ...[
                const SizedBox(height: 12),
                CyberCard(
                  padding: AppTheme.cardPaddingStandard,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Secret keys are configured',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'This file is stored in plain text in app storage. Consider removing secret keys from here and using safer options (like build-time defines) when possible.\n\n'
                        'Values are hidden, but the presence of these keys was detected.',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: (_loading || _saving)
                                ? null
                                : () {
                                    setState(() {
                                      _removeKeys.addAll(_secretKeys);
                                      _clearKeys.removeAll(_secretKeys);
                                      for (final k in _secretKeys) {
                                        _overrides.remove(k);
                                      }
                                    });
                                  },
                            icon: const Icon(
                              LucideIcons.trash2,
                              size: 16,
                              color: Colors.redAccent,
                            ),
                            label: const Text('Remove secret keys'),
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
                          child: PremiumSkeletonColumn(
                            lines: 6,
                            lineHeight: 11,
                            gap: 10,
                          ),
                        ),
                      )
                    : (!runtimeAvailable)
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'Not available on this platform.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _KeySection(
                              key: const ValueKey('runtime-env-public-section'),
                              title: 'Public keys',
                              subtitle:
                                  'These are configuration keys. Values are hidden; set an override to change.',
                              keys: _publicKeys,
                              isSecret: false,
                              stored: _stored,
                              overrides: _overrides,
                              clearKeys: _clearKeys,
                              removeKeys: _removeKeys,
                              onChanged: _setOverrideDraft,
                              onToggleClear: _toggleClear,
                              onToggleRemove: _toggleRemove,
                              enabled: !_saving,
                            ),
                            const SizedBox(height: 14),
                            _KeySection(
                              key: const ValueKey('runtime-env-secret-section'),
                              title: 'Secret keys',
                              subtitle:
                                  'Avoid storing secrets in runtime env. Overrides are masked while typing.',
                              keys: _secretKeys,
                              isSecret: true,
                              stored: _stored,
                              overrides: _overrides,
                              clearKeys: _clearKeys,
                              removeKeys: _removeKeys,
                              onChanged: _setOverrideDraft,
                              onToggleClear: _toggleClear,
                              onToggleRemove: _toggleRemove,
                              enabled: !_saving,
                            ),
                            const SizedBox(height: 14),
                            _CustomKeysSection(
                              key: const ValueKey('runtime-env-custom-section'),
                              keys: _customKeysForUi(),
                              stored: _stored,
                              overrides: _overrides,
                              clearKeys: _clearKeys,
                              removeKeys: _removeKeys,
                              onChanged: _setOverrideDraft,
                              onToggleClear: _toggleClear,
                              onToggleRemove: _toggleRemove,
                              onAddPressed: _saving
                                  ? null
                                  : () => unawaited(_addCustomVariableDialog()),
                              enabled: !_saving,
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeySection extends StatelessWidget {
  const _KeySection({
    super.key,
    required this.title,
    required this.subtitle,
    required this.keys,
    required this.isSecret,
    required this.stored,
    required this.overrides,
    required this.clearKeys,
    required this.removeKeys,
    required this.onChanged,
    required this.onToggleClear,
    required this.onToggleRemove,
    required this.enabled,
  });

  final String title;
  final String subtitle;
  final List<String> keys;
  final bool isSecret;
  final Map<String, String> stored;
  final Map<String, String> overrides;
  final Set<String> clearKeys;
  final Set<String> removeKeys;
  final void Function(String key, String value) onChanged;
  final void Function(String key) onToggleClear;
  final void Function(String key) onToggleRemove;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppTheme.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 12,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 10),
        for (final key in keys) ...[
          _KeyRow(
            key: ValueKey('env-key-$key'),
            keyName: key,
            isSecret: isSecret,
            storedValue: stored[key],
            draftOverride: overrides[key] ?? '',
            markedClear: clearKeys.contains(key),
            markedRemove: removeKeys.contains(key),
            enabled: enabled,
            onChanged: (v) => onChanged(key, v),
            onToggleClear: () => onToggleClear(key),
            onToggleRemove: () => onToggleRemove(key),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _CustomKeysSection extends StatelessWidget {
  const _CustomKeysSection({
    super.key,
    required this.keys,
    required this.stored,
    required this.overrides,
    required this.clearKeys,
    required this.removeKeys,
    required this.onChanged,
    required this.onToggleClear,
    required this.onToggleRemove,
    required this.onAddPressed,
    required this.enabled,
  });

  final List<String> keys;
  final Map<String, String> stored;
  final Map<String, String> overrides;
  final Set<String> clearKeys;
  final Set<String> removeKeys;
  final void Function(String key, String value) onChanged;
  final void Function(String key) onToggleClear;
  final void Function(String key) onToggleRemove;
  final VoidCallback? onAddPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Custom keys',
                style: TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: onAddPressed,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.textSecondary,
                side: const BorderSide(color: AppTheme.borderColor),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Keys detected in your runtime env file that are not in the public/secret lists. Values are hidden.',
          style: TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 12,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 10),
        if (keys.isEmpty)
          const Text(
            'No custom keys yet.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
        for (final key in keys) ...[
          _KeyRow(
            key: ValueKey('env-key-$key'),
            keyName: key,
            isSecret: false,
            storedValue: stored[key],
            draftOverride: overrides[key] ?? '',
            markedClear: clearKeys.contains(key),
            markedRemove: removeKeys.contains(key),
            enabled: enabled,
            onChanged: (v) => onChanged(key, v),
            onToggleClear: () => onToggleClear(key),
            onToggleRemove: () => onToggleRemove(key),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _KeyRow extends StatelessWidget {
  const _KeyRow({
    super.key,
    required this.keyName,
    required this.isSecret,
    required this.storedValue,
    required this.draftOverride,
    required this.markedClear,
    required this.markedRemove,
    required this.enabled,
    required this.onChanged,
    required this.onToggleClear,
    required this.onToggleRemove,
  });

  final String keyName;
  final bool isSecret;
  final String? storedValue;
  final String draftOverride;
  final bool markedClear;
  final bool markedRemove;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onToggleClear;
  final VoidCallback onToggleRemove;

  @override
  Widget build(BuildContext context) {
    final isSet = (storedValue != null && storedValue!.isNotEmpty);

    String status;
    Color statusColor;
    if (markedRemove) {
      status = 'REMOVE';
      statusColor = Colors.redAccent;
    } else if (markedClear) {
      status = 'CLEAR';
      statusColor = Colors.orangeAccent;
    } else if (isSet) {
      status = 'SET';
      statusColor = Colors.greenAccent;
    } else {
      status = 'NOT SET';
      statusColor = AppTheme.textSecondary;
    }

    return CyberCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  keyName,
                  style: TextStyle(
                    color: isSecret ? Colors.redAccent : AppTheme.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  border: Border.all(color: statusColor.withValues(alpha: 0.7)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            enabled: enabled && !markedRemove,
            obscureText: isSecret,
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: markedRemove
                  ? 'This key will be removed'
                  : 'Enter override value (stored, but hidden on next open)',
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: enabled ? onToggleClear : null,
                icon: Icon(
                  markedClear ? LucideIcons.rotateCcw : LucideIcons.eraser,
                  size: 16,
                ),
                label: Text(markedClear ? 'Undo clear' : 'Clear stored'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textSecondary,
                  side: const BorderSide(color: AppTheme.borderColor),
                ),
              ),
              OutlinedButton.icon(
                onPressed: enabled ? onToggleRemove : null,
                icon: Icon(
                  markedRemove ? LucideIcons.rotateCcw : LucideIcons.trash2,
                  size: 16,
                ),
                label: Text(markedRemove ? 'Undo remove' : 'Remove key'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: const BorderSide(color: Colors.redAccent),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
