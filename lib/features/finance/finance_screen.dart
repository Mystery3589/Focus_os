import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/finance.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/device_auth_service.dart';
import '../../shared/services/finance_math.dart';
import '../../shared/services/sensitive_screen_lock_prefs.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/kpi_tile.dart';
import '../../shared/widgets/page_entrance.dart';

enum _FinanceUnlockState { unlocked, denied, unsupported }

enum _FinanceAddAction { account, income, expense, transfer }

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  late Future<_FinanceUnlockState> _unlockFuture;

  @override
  void initState() {
    super.initState();
    _unlockFuture = _unlockIfNeeded();
  }

  Future<_FinanceUnlockState> _unlockIfNeeded() async {
    try {
      final locked = await SensitiveScreenLockPrefs.lockFinanceEnabled();
      if (!locked) return _FinanceUnlockState.unlocked;

      final auth = DeviceAuthService();
      final supported = await auth.isSupported();
      if (!supported) return _FinanceUnlockState.unsupported;

      final ok = await auth.authenticate(reason: 'Unlock Finance');
      return ok ? _FinanceUnlockState.unlocked : _FinanceUnlockState.denied;
    } catch (_) {
      // Best-effort: if prefs/plugin fail, don't brick the screen.
      return _FinanceUnlockState.unlocked;
    }
  }

  Widget _buildLockedScaffold(
    BuildContext context, {
    required String title,
    required Widget body,
    required bool showRetry,
  }) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        title: Text(title, style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: CyberCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                body,
                if (showRetry) ...[
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () {
                      setState(() {
                        _unlockFuture = _unlockIfNeeded();
                      });
                    },
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                    label: const Text('Retry'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _prettyAccountType(FinanceAccountType t) {
    switch (t) {
      case FinanceAccountType.cash:
        return 'Cash';
      case FinanceAccountType.bank:
        return 'Bank';
      case FinanceAccountType.investment:
        return 'Investment';
      case FinanceAccountType.crypto:
        return 'Crypto';
      case FinanceAccountType.debt:
        return 'Debt';
    }
  }

  Future<void> _handleAddAction(BuildContext context, _FinanceAddAction action) async {
    switch (action) {
      case _FinanceAddAction.account:
        await _showAddAccountDialog(context);
        return;
      case _FinanceAddAction.income:
        await _showAddTxnDialog(context, kind: FinanceTransactionKind.income);
        return;
      case _FinanceAddAction.expense:
        await _showAddTxnDialog(context, kind: FinanceTransactionKind.expense);
        return;
      case _FinanceAddAction.transfer:
        await _showTransferDialog(context);
        return;
    }
  }

  Future<void> _showAddAccountDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final currencyCtrl = TextEditingController(text: 'USD');
    final openingCtrl = TextEditingController(text: '0');
    final institutionCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var type = FinanceAccountType.bank;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            return AlertDialog(
              title: const Text('Add account'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Name'),
                      autofocus: true,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<FinanceAccountType>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: FinanceAccountType.values
                          .map((t) => DropdownMenuItem(value: t, child: Text(_prettyAccountType(t))))
                          .toList(growable: false),
                      onChanged: (v) {
                        if (v == null) return;
                        setStateDialog(() {
                          type = v;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: currencyCtrl,
                            decoration: const InputDecoration(labelText: 'Currency (e.g., USD)'),
                            textCapitalization: TextCapitalization.characters,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: openingCtrl,
                            decoration: const InputDecoration(labelText: 'Opening balance'),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: institutionCtrl,
                      decoration: const InputDecoration(labelText: 'Institution (optional)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(labelText: 'Notes (optional)'),
                      minLines: 1,
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                ElevatedButton.icon(
                  onPressed: () {
                    final currency = currencyCtrl.text.trim().toUpperCase();
                    final minor = FinanceMath.parseToMinor(
                          openingCtrl.text,
                          currency: currency.isEmpty ? 'USD' : currency,
                        ) ??
                        0;
                    final id = ref.read(userProvider.notifier).addFinanceAccount(
                          name: nameCtrl.text,
                          type: type,
                          currency: currency,
                          openingBalanceMinor: minor,
                          institution: institutionCtrl.text,
                          notes: notesCtrl.text,
                        );
                    if (id.isEmpty) {
                      AppToast.show(context, message: 'Please provide an account name.');
                      return;
                    }
                    Navigator.of(ctx).pop();
                  },
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    currencyCtrl.dispose();
    openingCtrl.dispose();
    institutionCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _showAddTxnDialog(BuildContext context, {required FinanceTransactionKind kind}) async {
    final finance = ref.read(userProvider).finance;
    final accounts = finance.accounts.where((a) => !a.isArchived).toList(growable: false);
    if (accounts.isEmpty) {
      AppToast.show(context, message: 'Add an account first.');
      return;
    }

    var accountId = accounts.first.id;
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            return AlertDialog(
              title: Text(kind == FinanceTransactionKind.income ? 'Add income' : 'Add expense'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: accountId,
                      decoration: const InputDecoration(labelText: 'Account'),
                      items: accounts
                          .map(
                            (a) => DropdownMenuItem(
                              value: a.id,
                              child: Text('${a.name} (${a.currency})'),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (v) {
                        if (v == null) return;
                        setStateDialog(() {
                          accountId = v;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      decoration: const InputDecoration(labelText: 'Amount'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
                      autofocus: true,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(labelText: 'Note (optional)'),
                      minLines: 1,
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                ElevatedButton.icon(
                  onPressed: () {
                    final acc = accounts.firstWhere((a) => a.id == accountId);
                    final minor = FinanceMath.parseToMinor(amountCtrl.text, currency: acc.currency);
                    if (minor == null || minor == 0) {
                      AppToast.show(context, message: 'Enter a valid amount.');
                      return;
                    }
                    if (kind == FinanceTransactionKind.income) {
                      ref.read(userProvider.notifier).addFinanceIncome(
                            accountId: accountId,
                            amountMinor: minor,
                            currency: acc.currency,
                            note: noteCtrl.text,
                          );
                    } else {
                      ref.read(userProvider.notifier).addFinanceExpense(
                            accountId: accountId,
                            amountMinor: minor,
                            currency: acc.currency,
                            note: noteCtrl.text,
                          );
                    }
                    Navigator.of(ctx).pop();
                  },
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );

    amountCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _showTransferDialog(BuildContext context) async {
    final finance = ref.read(userProvider).finance;
    final accounts = finance.accounts.where((a) => !a.isArchived).toList(growable: false);
    if (accounts.length < 2) {
      AppToast.show(context, message: 'Add at least two accounts to make a transfer.');
      return;
    }

    var fromId = accounts.first.id;
    var toId = accounts.last.id;
    final fromAmountCtrl = TextEditingController();
    final toAmountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    FinanceAccount accById(String id) => accounts.firstWhere((a) => a.id == id);

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            final fromCur = accById(fromId).currency;
            final toCur = accById(toId).currency;

            return AlertDialog(
              title: const Text('Transfer'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: fromId,
                            decoration: const InputDecoration(labelText: 'From'),
                            items: accounts
                                .map(
                                  (a) => DropdownMenuItem(value: a.id, child: Text('${a.name} (${a.currency})')),
                                )
                                .toList(growable: false),
                            onChanged: (v) {
                              if (v == null) return;
                              setStateDialog(() {
                                fromId = v;
                                if (fromId == toId) {
                                  toId = accounts.firstWhere((a) => a.id != fromId).id;
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: toId,
                            decoration: const InputDecoration(labelText: 'To'),
                            items: accounts
                                .map(
                                  (a) => DropdownMenuItem(value: a.id, child: Text('${a.name} (${a.currency})')),
                                )
                                .toList(growable: false),
                            onChanged: (v) {
                              if (v == null) return;
                              setStateDialog(() {
                                toId = v;
                                if (toId == fromId) {
                                  fromId = accounts.firstWhere((a) => a.id != toId).id;
                                }
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: fromAmountCtrl,
                            decoration: InputDecoration(labelText: 'Amount sent ($fromCur)'),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
                            autofocus: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: toAmountCtrl,
                            decoration: InputDecoration(labelText: 'Amount received ($toCur)'),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(labelText: 'Note (optional)'),
                      minLines: 1,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tip: If the currencies differ, enter both amounts. FX auto-fetch will be added next.',
                      style: TextStyle(fontSize: 12, height: 1.2, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                ElevatedButton.icon(
                  onPressed: () {
                    if (fromId == toId) {
                      AppToast.show(context, message: 'Choose two different accounts.');
                      return;
                    }
                    final fromAcc = accById(fromId);
                    final toAcc = accById(toId);
                    final fromMinor = FinanceMath.parseToMinor(fromAmountCtrl.text, currency: fromAcc.currency);
                    final toMinor = FinanceMath.parseToMinor(toAmountCtrl.text, currency: toAcc.currency);
                    if (fromMinor == null || fromMinor == 0 || toMinor == null || toMinor == 0) {
                      AppToast.show(context, message: 'Enter valid amounts.');
                      return;
                    }
                    ref.read(userProvider.notifier).addFinanceTransfer(
                          fromAccountId: fromId,
                          toAccountId: toId,
                          fromAmountMinor: fromMinor,
                          fromCurrency: fromAcc.currency,
                          toAmountMinor: toMinor,
                          toCurrency: toAcc.currency,
                          note: noteCtrl.text,
                        );
                    Navigator.of(ctx).pop();
                  },
                  icon: const Icon(LucideIcons.arrowLeftRight, size: 16),
                  label: const Text('Transfer'),
                ),
              ],
            );
          },
        );
      },
    );

    fromAmountCtrl.dispose();
    toAmountCtrl.dispose();
    noteCtrl.dispose();
  }

  Widget _moneyChip(String currency, int minor, {Color? color}) {
    final safeColor = color ?? AppTheme.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.8)),
      ),
      child: Text(
        '$currency ${FinanceMath.formatMinor(minor, currency: currency)}',
        style: TextStyle(color: safeColor, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.2),
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, FinanceState finance) {
    final assetsByCurrency = FinanceMath.sumAccountBalancesByCurrency(
      finance,
      predicate: (a) => !a.isArchived && a.type != FinanceAccountType.debt,
    );
    final debtsByCurrency = FinanceMath.sumAccountBalancesByCurrency(
      finance,
      predicate: (a) => !a.isArchived && a.type == FinanceAccountType.debt,
    );

    final allCurrencies = <String>{...assetsByCurrency.keys, ...debtsByCurrency.keys}.toList()..sort();
    final netWorthByCurrency = <String, int>{
      for (final c in allCurrencies) c: (assetsByCurrency[c] ?? 0) - (debtsByCurrency[c] ?? 0),
    };

    return PageEntrance(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CyberCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.wallet, color: AppTheme.primary, size: 18),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Overview',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      PopupMenuButton<_FinanceAddAction>(
                        tooltip: 'Add',
                        onSelected: (a) => _handleAddAction(context, a),
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(value: _FinanceAddAction.account, child: Text('Add account')),
                          PopupMenuItem(value: _FinanceAddAction.income, child: Text('Add income')),
                          PopupMenuItem(value: _FinanceAddAction.expense, child: Text('Add expense')),
                          PopupMenuItem(value: _FinanceAddAction.transfer, child: Text('Transfer')),
                        ],
                        child: const Row(
                          children: [
                            Icon(LucideIcons.plus, size: 16, color: AppTheme.textSecondary),
                            SizedBox(width: 6),
                            Text('Add', style: TextStyle(color: AppTheme.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Net worth (per currency)',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: allCurrencies.isEmpty
                        ? const [
                            Text(
                              'No accounts yet. Add a cash/bank/investment/debt account to get started.',
                              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                            ),
                          ]
                        : [
                            for (final c in allCurrencies)
                              _moneyChip(
                                c,
                                netWorthByCurrency[c] ?? 0,
                                color: (netWorthByCurrency[c] ?? 0) >= 0 ? AppTheme.primary : Colors.redAccent,
                              ),
                          ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: KpiTile(
                          label: 'Accounts',
                          value: finance.accounts.where((a) => !a.isArchived).length.toString(),
                          icon: LucideIcons.creditCard,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: KpiTile(
                          label: 'Transactions',
                          value: finance.transactions.length.toString(),
                          icon: LucideIcons.receipt,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            CyberCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.briefcase, color: AppTheme.primary, size: 18),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Employment',
                          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Status: ${finance.employment.status.name}',
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Employment editor coming next (salary, period, employer).',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            CyberCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.target, color: AppTheme.primary, size: 18),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Goals & budgets',
                          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Goals: ${finance.goals.where((g) => !g.isArchived).length}',
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Budgets: ${finance.budgets.length}',
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Goal and budget editors coming next.',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountsTab(BuildContext context, FinanceState finance) {
    final accounts = finance.accounts.toList(growable: false)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return PageEntrance(
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        itemCount: accounts.length + 1,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, idx) {
          if (idx == 0) {
            return CyberCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(LucideIcons.creditCard, color: AppTheme.primary, size: 18),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Accounts',
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => _handleAddAction(context, _FinanceAddAction.account),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Add'),
                  ),
                ],
              ),
            );
          }

          final a = accounts[idx - 1];
          final bal = FinanceMath.accountBalanceMinor(finance, a.id);
          final color = a.type == FinanceAccountType.debt
              ? (bal <= 0 ? AppTheme.primary : Colors.redAccent)
              : (bal >= 0 ? AppTheme.primary : Colors.redAccent);

          return CyberCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.name,
                        style: TextStyle(
                          color: a.isArchived ? AppTheme.textSecondary : AppTheme.textPrimary,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    _moneyChip(a.currency, bal, color: color),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: a.isArchived ? 'Unarchive' : 'Archive',
                      onPressed: () {
                        ref.read(userProvider.notifier).archiveFinanceAccount(a.id, archived: !a.isArchived);
                      },
                      icon: Icon(a.isArchived ? LucideIcons.archiveRestore : LucideIcons.archive, size: 18),
                      color: AppTheme.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _moneyChip(
                      a.currency,
                      a.effectiveOpeningBalanceMinor,
                      color: AppTheme.textSecondary,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.background,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                      ),
                      child: Text(
                        _prettyAccountType(a.type),
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    if (a.institution != null && a.institution!.trim().isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.background,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                        ),
                        child: Text(
                          a.institution!,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    if (a.isArchived)
                      const Text(
                        'Archived',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                  ],
                ),
                if (a.notes != null && a.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    a.notes!,
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTransactionsTab(BuildContext context, FinanceState finance) {
    final accountsById = {for (final a in finance.accounts) a.id: a};
    final txns = finance.transactions.toList(growable: false)
      ..sort((a, b) => b.atMs.compareTo(a.atMs));

    final seenGroups = <String>{};

    Widget buildRow({
      required Widget leading,
      required String title,
      required String subtitle,
      required Widget trailing,
      required VoidCallback? onDelete,
    }) {
      return CyberCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            leading,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.2)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                trailing,
                if (onDelete != null)
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: onDelete,
                    icon: const Icon(LucideIcons.trash2, size: 18),
                    color: AppTheme.textSecondary,
                  ),
              ],
            ),
          ],
        ),
      );
    }

    final rows = <Widget>[];
    rows.add(
      CyberCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(LucideIcons.receipt, color: AppTheme.primary, size: 18),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Transactions',
                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 14),
              ),
            ),
            PopupMenuButton<_FinanceAddAction>(
              tooltip: 'Add',
              onSelected: (a) => _handleAddAction(context, a),
              itemBuilder: (ctx) => const [
                PopupMenuItem(value: _FinanceAddAction.income, child: Text('Add income')),
                PopupMenuItem(value: _FinanceAddAction.expense, child: Text('Add expense')),
                PopupMenuItem(value: _FinanceAddAction.transfer, child: Text('Transfer')),
              ],
              child: const Row(
                children: [
                  Icon(LucideIcons.plus, size: 16, color: AppTheme.textSecondary),
                  SizedBox(width: 6),
                  Text('Add', style: TextStyle(color: AppTheme.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (txns.isEmpty) {
      rows.add(
        const CyberCard(
          padding: EdgeInsets.all(16),
          child: Text(
            'No transactions yet. Add income/expense or record a transfer.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
          ),
        ),
      );
    } else {
      for (final t in txns) {
        final g = t.groupId;
        if (g != null) {
          if (seenGroups.contains(g)) continue;
          seenGroups.add(g);

          final grouped = txns.where((x) => x.groupId == g).toList(growable: false);
          if (grouped.length == 2) {
            final expense = grouped.firstWhere((x) => x.kind == FinanceTransactionKind.expense, orElse: () => grouped[0]);
            final income = grouped.firstWhere((x) => x.kind == FinanceTransactionKind.income, orElse: () => grouped[1]);
            final fromAcc = expense.accountId != null ? accountsById[expense.accountId!] : null;
            final toAcc = income.accountId != null ? accountsById[income.accountId!] : null;
            final title = fromAcc != null && toAcc != null
                ? 'Transfer: ${fromAcc.name} → ${toAcc.name}'
                : 'Transfer';
            final subtitle = FinanceMath.dayKeyYmd(expense.atMs);
            final trailing = Wrap(
              spacing: 8,
              children: [
                _moneyChip(expense.currency, -expense.amountMinor, color: Colors.redAccent),
                _moneyChip(income.currency, income.amountMinor, color: AppTheme.primary),
              ],
            );
            rows.add(
              buildRow(
                leading: const Icon(LucideIcons.arrowLeftRight, color: AppTheme.primary, size: 18),
                title: title,
                subtitle: subtitle,
                trailing: trailing,
                onDelete: () => ref.read(userProvider.notifier).deleteFinanceTransaction(expense.id),
              ),
            );
            continue;
          }
          // Fallback: if grouping is odd, show each leg as-is.
        }

        final acc = t.accountId != null ? accountsById[t.accountId!] : null;
        final title = t.kind == FinanceTransactionKind.income
            ? 'Income'
            : t.kind == FinanceTransactionKind.expense
                ? 'Expense'
                : 'Transaction';
        final subtitle = [
          if (acc != null) acc.name,
          FinanceMath.dayKeyYmd(t.atMs),
          if (t.note != null && t.note!.trim().isNotEmpty) '“${t.note}”',
        ].join(' • ');
        final signMinor = t.kind == FinanceTransactionKind.expense ? -t.amountMinor : t.amountMinor;
        final color = t.kind == FinanceTransactionKind.expense ? Colors.redAccent : AppTheme.primary;

        rows.add(
          buildRow(
            leading: Icon(
              t.kind == FinanceTransactionKind.expense
                  ? LucideIcons.arrowDownRight
                  : t.kind == FinanceTransactionKind.income
                      ? LucideIcons.arrowUpRight
                      : LucideIcons.receipt,
              color: color,
              size: 18,
            ),
            title: title,
            subtitle: subtitle,
            trailing: _moneyChip(t.currency, signMinor, color: color),
            onDelete: () => ref.read(userProvider.notifier).deleteFinanceTransaction(t.id),
          ),
        );
      }
    }

    return PageEntrance(
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        itemCount: rows.length,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, i) => rows[i],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_FinanceUnlockState>(
      future: _unlockFuture,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final done = snapshot.connectionState == ConnectionState.done;
        if (!done) {
          return _buildLockedScaffold(
            context,
            title: 'Finance',
            body: const Text(
              'Checking security settings…',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
            ),
            showRetry: false,
          );
        }

        if (state != _FinanceUnlockState.unlocked) {
          final title = state == _FinanceUnlockState.unsupported ? 'Device auth unavailable' : 'Locked';
          final msg = state == _FinanceUnlockState.unsupported
              ? 'This device/platform does not support device authentication, so Finance is blocked while lock is enabled.'
              : 'Finance is locked. Authenticate to continue.';
          return _buildLockedScaffold(
            context,
            title: title,
            body: Text(
              msg,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
            ),
            showRetry: state != _FinanceUnlockState.unsupported,
          );
        }

        final finance = ref.watch(userProvider.select((s) => s.finance));

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(LucideIcons.chevronLeft),
                tooltip: 'Back',
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/');
                  }
                },
              ),
              title: const Text('Finance', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Overview'),
                  Tab(text: 'Accounts'),
                  Tab(text: 'Transactions'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _buildOverviewTab(context, finance),
                _buildAccountsTab(context, finance),
                _buildTransactionsTab(context, finance),
              ],
            ),
          ),
        );
      },
    );
  }
}
