import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/font_discovery_service.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class FontPickerScreen extends ConsumerStatefulWidget {
  const FontPickerScreen({super.key});

  @override
  ConsumerState<FontPickerScreen> createState() => _FontPickerScreenState();
}

class _FontPickerScreenState extends ConsumerState<FontPickerScreen> {
  // Best-effort list of candidate fonts. On many platforms the "System"
  // family will use platform default. We allow custom input too.
  final List<String> _defaultOptions = const [
    'Inter',
    'Roboto',
    'Noto Sans',
    'System',
  ];

  late String _selected;
  double _fontSize = 16.0;
  FontWeight _weight = FontWeight.w500;
  final _sampleController = TextEditingController(text: 'The quick brown fox jumps over the lazy dog');
  final _customController = TextEditingController();
  final List<String> _discoveredFonts = <String>[];
  bool _loadingFonts = false;

  @override
  void initState() {
    super.initState();
    final ui = ref.read(userProvider).ui;
    _selected = ui.fontFamily ?? 'Inter';
    // Kick off discovery and merge into available options.
    FontDiscoveryService.instance.discoverFonts().then((list) {
      if (!mounted) return;
      setState(() {
        _discoveredFonts
          ..clear()
          ..addAll(list);
      });
    }).ignore();
  }

  Future<void> _refreshFonts() async {
    if (!mounted) return;
    setState(() => _loadingFonts = true);
    try {
      final list = await FontDiscoveryService.instance.discoverFonts(force: true);
      if (!mounted) return;
      setState(() {
        _discoveredFonts
          ..clear()
          ..addAll(list);
      });
      AppToast.show(context, message: 'Fonts refreshed.');
    } catch (e) {
      AppToast.show(context, message: 'Font refresh failed.');
    } finally {
      if (mounted) setState(() => _loadingFonts = false);
    }
  }

  @override
  void dispose() {
    _sampleController.dispose();
    _customController.dispose();
    super.dispose();
  }

  void _apply() async {
    final notifier = ref.read(userProvider.notifier);
    final current = ref.read(userProvider).ui;
    notifier.updateUiSettings(current.copyWith(fontFamily: _selected == 'System' ? null : _selected));
    if (!mounted) return;
    AppToast.show(context, message: 'Font applied.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final available = <String>{..._defaultOptions};
    available.addAll(_discoveredFonts);
    if (_customController.text.trim().isNotEmpty) available.add(_customController.text.trim());

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('Fonts', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          _loadingFonts
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12.0),
                  child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.0, color: AppTheme.primary)),
                )
              : IconButton(
                  tooltip: 'Refresh fonts',
                  icon: Icon(Icons.refresh),
                  onPressed: _refreshFonts,
                ),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: AppTheme.cardPaddingStandard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CyberCard(
                padding: AppTheme.cardPaddingStandard,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Preview', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _sampleController,
                            style: TextStyle(fontSize: _fontSize, fontWeight: _weight, fontFamily: _selected == 'System' ? null : _selected),
                            maxLines: 3,
                            decoration: const InputDecoration(border: InputBorder.none),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Text('Size', style: TextStyle(color: AppTheme.textSecondary)),
                              Expanded(
                                child: Slider(
                                  value: _fontSize,
                                  min: 10,
                                  max: 36,
                                  onChanged: (v) => setState(() => _fontSize = v),
                                ),
                              ),
                              const SizedBox(width: 8),
                              DropdownButton<FontWeight>(
                                value: _weight,
                                items: const [
                                  DropdownMenuItem(value: FontWeight.w400, child: Text('Regular')),
                                  DropdownMenuItem(value: FontWeight.w500, child: Text('Medium')),
                                  DropdownMenuItem(value: FontWeight.w700, child: Text('Bold')),
                                ],
                                onChanged: (v) => setState(() => _weight = v ?? FontWeight.w500),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              CyberCard(
                padding: AppTheme.cardPaddingStandard,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Available fonts', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    for (final fam in available) ...[
                      ListTile(
                        title: Text(fam, style: TextStyle(fontFamily: fam == 'System' ? null : fam)),
                        subtitle: Text('Preview', style: TextStyle(fontFamily: fam == 'System' ? null : fam)),
                        leading: Icon(
                          _selected == fam ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                          color: _selected == fam ? AppTheme.primary : AppTheme.textSecondary,
                        ),
                        onTap: () => setState(() => _selected = fam),
                      ),
                      const Divider(height: 1, color: AppTheme.borderColor),
                    ],
                    const SizedBox(height: 8),
                    TextField(
                      controller: _customController,
                      decoration: const InputDecoration(labelText: 'Custom font family', hintText: 'Enter font family name'),
                      onSubmitted: (v) => setState(() {
                        if (v.trim().isNotEmpty) _selected = v.trim();
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _apply,
                            icon: const Icon(LucideIcons.check),
                            label: const Text('Apply'),
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                      ],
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
