// Finance models: manual multi-currency accounts, transactions, budgets, goals.
//
// IMPORTANT:
// - Amounts are stored as integer minor units (e.g., cents).
// - Multi-currency totals are computed per currency (no conversion in v1).
// - JSON parsing is defensive to keep backups forward/back compatible.

class FinanceState {
  final List<FinanceAccount> accounts;
  final List<FinanceTransaction> transactions;
  final List<FinanceCategory> categories;
  final List<FinanceBudget> budgets;
  final List<FinanceGoal> goals;
  final EmploymentState employment;
  final String baseCurrency;
  final List<FinanceFxRate> fxRates;

  const FinanceState({
    required this.accounts,
    required this.transactions,
    required this.categories,
    required this.budgets,
    required this.goals,
    required this.employment,
    required this.baseCurrency,
    required this.fxRates,
  });

  factory FinanceState.initial() {
    return FinanceState(
      accounts: const [],
      transactions: const [],
      categories: const [],
      budgets: const [],
      goals: const [],
      employment: EmploymentState.initial(),
      baseCurrency: 'USD',
      fxRates: const [],
    );
  }

  factory FinanceState.fromJson(Map<String, dynamic> json) {
    List<T> listOf<T>(String key, T Function(Map<String, dynamic>) parse) {
      final raw = json[key];
      if (raw is! List) return <T>[];
      final out = <T>[];
      for (final e in raw) {
        if (e is Map) {
          try {
            out.add(parse(Map<String, dynamic>.from(e)));
          } catch (_) {
            // Skip malformed entries.
          }
        }
      }
      return out;
    }

    String asString(dynamic v, {String fallback = ''}) => (v is String ? v : fallback);

    final base = asString(json['baseCurrency'], fallback: 'USD').trim().toUpperCase();
    final safeBase = base.isEmpty ? 'USD' : base;

    return FinanceState(
      accounts: listOf('accounts', FinanceAccount.fromJson),
      transactions: listOf('transactions', FinanceTransaction.fromJson),
      categories: listOf('categories', FinanceCategory.fromJson),
      budgets: listOf('budgets', FinanceBudget.fromJson),
      goals: listOf('goals', FinanceGoal.fromJson),
      employment: json['employment'] is Map
          ? EmploymentState.fromJson(Map<String, dynamic>.from(json['employment'] as Map))
          : EmploymentState.initial(),
      baseCurrency: safeBase,
      fxRates: listOf('fxRates', FinanceFxRate.fromJson),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'accounts': accounts.map((a) => a.toJson()).toList(growable: false),
      'transactions': transactions.map((t) => t.toJson()).toList(growable: false),
      'categories': categories.map((c) => c.toJson()).toList(growable: false),
      'budgets': budgets.map((b) => b.toJson()).toList(growable: false),
      'goals': goals.map((g) => g.toJson()).toList(growable: false),
      'employment': employment.toJson(),
      'baseCurrency': baseCurrency,
      'fxRates': fxRates.map((r) => r.toJson()).toList(growable: false),
    };
  }

  FinanceState copyWith({
    List<FinanceAccount>? accounts,
    List<FinanceTransaction>? transactions,
    List<FinanceCategory>? categories,
    List<FinanceBudget>? budgets,
    List<FinanceGoal>? goals,
    EmploymentState? employment,
    String? baseCurrency,
    List<FinanceFxRate>? fxRates,
  }) {
    return FinanceState(
      accounts: accounts ?? this.accounts,
      transactions: transactions ?? this.transactions,
      categories: categories ?? this.categories,
      budgets: budgets ?? this.budgets,
      goals: goals ?? this.goals,
      employment: employment ?? this.employment,
      baseCurrency: baseCurrency ?? this.baseCurrency,
      fxRates: fxRates ?? this.fxRates,
    );
  }
}

class FinanceFxRate {
  /// Unique id for the rate entry.
  final String id;

  /// Base currency code (e.g., USD).
  final String baseCurrency;

  /// Quote currency code (e.g., EUR).
  final String quoteCurrency;

  /// Semantics: 1 base = rate quote.
  final double rate;

  /// When these rates are valid/as-of (ms since epoch).
  final int asOfMs;

  /// Optional provider/source label (e.g., "openexchangerates").
  final String? source;

  const FinanceFxRate({
    required this.id,
    required this.baseCurrency,
    required this.quoteCurrency,
    required this.rate,
    required this.asOfMs,
    required this.source,
  });

  factory FinanceFxRate.fromJson(Map<String, dynamic> json) {
    String asString(dynamic v, {String fallback = ''}) => (v is String ? v : fallback);
    int asInt(dynamic v, {int fallback = 0}) => (v is num ? v.toInt() : (v is int ? v : fallback));
    double asDouble(dynamic v, {double fallback = 0}) => (v is num ? v.toDouble() : fallback);

    final base = asString(json['baseCurrency'], fallback: 'USD').trim().toUpperCase();
    final quote = asString(json['quoteCurrency'], fallback: '').trim().toUpperCase();
    return FinanceFxRate(
      id: asString(json['id']),
      baseCurrency: base.isEmpty ? 'USD' : base,
      quoteCurrency: quote,
      rate: asDouble(json['rate'], fallback: 0),
      asOfMs: asInt(json['asOfMs']),
      source: json['source'] is String ? json['source'] as String : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'baseCurrency': baseCurrency,
      'quoteCurrency': quoteCurrency,
      'rate': rate,
      'asOfMs': asOfMs,
      'source': source,
    };
  }
}

enum FinanceAccountType {
  cash,
  bank,
  investment,
  crypto,
  debt,
}

class FinanceAccount {
  final String id;
  final String name;
  final FinanceAccountType type;
  final String currency;
  /// Legacy/manual balance (minor units). Kept for backward compatibility.
  final int balanceMinor;

  /// Ledger opening balance (minor units). If null, [balanceMinor] is treated as the opening balance.
  final int? openingBalanceMinor;

  /// When the account ledger starts (ms since epoch). If null, treated as 0.
  final int? openedAtMs;
  final String? institution;
  final String? notes;
  final int? archivedAtMs;

  const FinanceAccount({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.balanceMinor,
    this.openingBalanceMinor,
    this.openedAtMs,
    required this.institution,
    required this.notes,
    required this.archivedAtMs,
  });

  bool get isArchived => archivedAtMs != null;

  int get effectiveOpeningBalanceMinor => openingBalanceMinor ?? balanceMinor;
  int get effectiveOpenedAtMs => openedAtMs ?? 0;

  factory FinanceAccount.fromJson(Map<String, dynamic> json) {
    String asString(dynamic v, {String fallback = ''}) => (v is String ? v : fallback);
    int asInt(dynamic v, {int fallback = 0}) => (v is num ? v.toInt() : (v is int ? v : fallback));

    final t = asString(json['type']).trim().toLowerCase();
    final type = switch (t) {
      'cash' => FinanceAccountType.cash,
      'bank' => FinanceAccountType.bank,
      'investment' => FinanceAccountType.investment,
      'crypto' => FinanceAccountType.crypto,
      'debt' => FinanceAccountType.debt,
      _ => FinanceAccountType.bank,
    };

    final currency = asString(json['currency'], fallback: 'USD').trim().toUpperCase();
    final safeCurrency = currency.isEmpty ? 'USD' : currency;

    return FinanceAccount(
      id: asString(json['id']),
      name: asString(json['name']),
      type: type,
      currency: safeCurrency,
      balanceMinor: asInt(json['balanceMinor']),
      openingBalanceMinor: json['openingBalanceMinor'] is num ? (json['openingBalanceMinor'] as num).toInt() : json['openingBalanceMinor'] as int?,
      openedAtMs: json['openedAtMs'] is num ? (json['openedAtMs'] as num).toInt() : json['openedAtMs'] as int?,
      institution: json['institution'] is String ? json['institution'] as String : null,
      notes: json['notes'] is String ? json['notes'] as String : null,
      archivedAtMs: json['archivedAtMs'] is num ? (json['archivedAtMs'] as num).toInt() : json['archivedAtMs'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type.name,
      'currency': currency,
      'balanceMinor': balanceMinor,
      'openingBalanceMinor': openingBalanceMinor,
      'openedAtMs': openedAtMs,
      'institution': institution,
      'notes': notes,
      'archivedAtMs': archivedAtMs,
    };
  }

  FinanceAccount copyWith({
    String? name,
    FinanceAccountType? type,
    String? currency,
    int? balanceMinor,
    int? openingBalanceMinor,
    int? openedAtMs,
    String? institution,
    String? notes,
    int? archivedAtMs,
  }) {
    return FinanceAccount(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      currency: currency ?? this.currency,
      balanceMinor: balanceMinor ?? this.balanceMinor,
      openingBalanceMinor: openingBalanceMinor ?? this.openingBalanceMinor,
      openedAtMs: openedAtMs ?? this.openedAtMs,
      institution: institution ?? this.institution,
      notes: notes ?? this.notes,
      archivedAtMs: archivedAtMs ?? this.archivedAtMs,
    );
  }
}

enum FinanceTransactionKind {
  income,
  expense,
  transfer,
}

class FinanceTransaction {
  final String id;
  final FinanceTransactionKind kind;
  final int amountMinor;
  final String currency;
  final int atMs;

  /// Used to group two linked transactions (e.g., transfer legs).
  final String? groupId;

  // For income/expense: accountId can be used.
  final String? accountId;

  // For transfer: fromAccountId/toAccountId can be used.
  final String? fromAccountId;
  final String? toAccountId;

  final String? categoryId;
  final String? note;

  const FinanceTransaction({
    required this.id,
    required this.kind,
    required this.amountMinor,
    required this.currency,
    required this.atMs,
    this.groupId,
    required this.accountId,
    required this.fromAccountId,
    required this.toAccountId,
    required this.categoryId,
    required this.note,
  });

  factory FinanceTransaction.fromJson(Map<String, dynamic> json) {
    String asString(dynamic v, {String fallback = ''}) => (v is String ? v : fallback);
    int asInt(dynamic v, {int fallback = 0}) => (v is num ? v.toInt() : (v is int ? v : fallback));

    final k = asString(json['kind']).trim().toLowerCase();
    final kind = switch (k) {
      'income' => FinanceTransactionKind.income,
      'expense' => FinanceTransactionKind.expense,
      'transfer' => FinanceTransactionKind.transfer,
      _ => FinanceTransactionKind.expense,
    };

    final currency = asString(json['currency'], fallback: 'USD').trim().toUpperCase();
    final safeCurrency = currency.isEmpty ? 'USD' : currency;

    return FinanceTransaction(
      id: asString(json['id']),
      kind: kind,
      amountMinor: asInt(json['amountMinor']),
      currency: safeCurrency,
      atMs: asInt(json['atMs']),
      groupId: json['groupId'] is String ? json['groupId'] as String : null,
      accountId: json['accountId'] is String ? json['accountId'] as String : null,
      fromAccountId: json['fromAccountId'] is String ? json['fromAccountId'] as String : null,
      toAccountId: json['toAccountId'] is String ? json['toAccountId'] as String : null,
      categoryId: json['categoryId'] is String ? json['categoryId'] as String : null,
      note: json['note'] is String ? json['note'] as String : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'kind': kind.name,
      'amountMinor': amountMinor,
      'currency': currency,
      'atMs': atMs,
      'groupId': groupId,
      'accountId': accountId,
      'fromAccountId': fromAccountId,
      'toAccountId': toAccountId,
      'categoryId': categoryId,
      'note': note,
    };
  }
}

class FinanceCategory {
  final String id;
  final String name;
  final FinanceTransactionKind kind; // income or expense
  final int? colorValue;
  final String? icon;

  const FinanceCategory({
    required this.id,
    required this.name,
    required this.kind,
    required this.colorValue,
    required this.icon,
  });

  factory FinanceCategory.fromJson(Map<String, dynamic> json) {
    String asString(dynamic v, {String fallback = ''}) => (v is String ? v : fallback);
    int? asIntOrNull(dynamic v) => v is num ? v.toInt() : (v is int ? v : null);

    final k = asString(json['kind']).trim().toLowerCase();
    final kind = k == 'income' ? FinanceTransactionKind.income : FinanceTransactionKind.expense;

    return FinanceCategory(
      id: asString(json['id']),
      name: asString(json['name']),
      kind: kind,
      colorValue: asIntOrNull(json['colorValue']),
      icon: json['icon'] is String ? json['icon'] as String : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'kind': kind == FinanceTransactionKind.income ? 'income' : 'expense',
      'colorValue': colorValue,
      'icon': icon,
    };
  }
}

enum FinanceBudgetPeriod {
  monthly,
}

class FinanceBudget {
  final String id;
  final String categoryId;
  final FinanceBudgetPeriod period;
  final int limitMinor;
  final String currency;
  final int startsAtMs;

  const FinanceBudget({
    required this.id,
    required this.categoryId,
    required this.period,
    required this.limitMinor,
    required this.currency,
    required this.startsAtMs,
  });

  factory FinanceBudget.fromJson(Map<String, dynamic> json) {
    String asString(dynamic v, {String fallback = ''}) => (v is String ? v : fallback);
    int asInt(dynamic v, {int fallback = 0}) => (v is num ? v.toInt() : (v is int ? v : fallback));

    final p = asString(json['period']).trim().toLowerCase();
    final period = p == 'monthly' ? FinanceBudgetPeriod.monthly : FinanceBudgetPeriod.monthly;

    final currency = asString(json['currency'], fallback: 'USD').trim().toUpperCase();
    final safeCurrency = currency.isEmpty ? 'USD' : currency;

    return FinanceBudget(
      id: asString(json['id']),
      categoryId: asString(json['categoryId']),
      period: period,
      limitMinor: asInt(json['limitMinor']),
      currency: safeCurrency,
      startsAtMs: asInt(json['startsAtMs']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'categoryId': categoryId,
      'period': period.name,
      'limitMinor': limitMinor,
      'currency': currency,
      'startsAtMs': startsAtMs,
    };
  }
}

enum FinanceGoalType {
  incomeMonthly,
  netWorth,
}

class FinanceGoal {
  final String id;
  final FinanceGoalType type;
  final int targetMinor;
  final String currency;
  final int createdAtMs;
  final int? dueAtMs;
  final int? archivedAtMs;

  const FinanceGoal({
    required this.id,
    required this.type,
    required this.targetMinor,
    required this.currency,
    required this.createdAtMs,
    required this.dueAtMs,
    required this.archivedAtMs,
  });

  bool get isArchived => archivedAtMs != null;

  factory FinanceGoal.fromJson(Map<String, dynamic> json) {
    String asString(dynamic v, {String fallback = ''}) => (v is String ? v : fallback);
    int asInt(dynamic v, {int fallback = 0}) => (v is num ? v.toInt() : (v is int ? v : fallback));

    final t = asString(json['type']).trim().toLowerCase();
    final type = switch (t) {
      'incomemonthly' => FinanceGoalType.incomeMonthly,
      'income_monthly' => FinanceGoalType.incomeMonthly,
      'networth' => FinanceGoalType.netWorth,
      'net_worth' => FinanceGoalType.netWorth,
      _ => FinanceGoalType.netWorth,
    };

    final currency = asString(json['currency'], fallback: 'USD').trim().toUpperCase();
    final safeCurrency = currency.isEmpty ? 'USD' : currency;

    return FinanceGoal(
      id: asString(json['id']),
      type: type,
      targetMinor: asInt(json['targetMinor']),
      currency: safeCurrency,
      createdAtMs: asInt(json['createdAtMs']),
      dueAtMs: json['dueAtMs'] is num ? (json['dueAtMs'] as num).toInt() : json['dueAtMs'] as int?,
      archivedAtMs: json['archivedAtMs'] is num ? (json['archivedAtMs'] as num).toInt() : json['archivedAtMs'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'targetMinor': targetMinor,
      'currency': currency,
      'createdAtMs': createdAtMs,
      'dueAtMs': dueAtMs,
      'archivedAtMs': archivedAtMs,
    };
  }
}

enum EmploymentStatus {
  employed,
  unemployed,
  student,
  selfEmployed,
}

enum EmploymentPayPeriod {
  weekly,
  monthly,
  yearly,
}

class EmploymentState {
  final EmploymentStatus status;
  final String? employer;
  final String? role;
  final int? payMinor;
  final String? payCurrency;
  final EmploymentPayPeriod? payPeriod;
  final int? startedAtMs;
  final int? updatedAtMs;

  const EmploymentState({
    required this.status,
    required this.employer,
    required this.role,
    required this.payMinor,
    required this.payCurrency,
    required this.payPeriod,
    required this.startedAtMs,
    required this.updatedAtMs,
  });

  factory EmploymentState.initial() {
    return const EmploymentState(
      status: EmploymentStatus.unemployed,
      employer: null,
      role: null,
      payMinor: null,
      payCurrency: null,
      payPeriod: null,
      startedAtMs: null,
      updatedAtMs: null,
    );
  }

  factory EmploymentState.fromJson(Map<String, dynamic> json) {
    String asString(dynamic v) => v is String ? v : '';
    int? asIntOrNull(dynamic v) => v is num ? v.toInt() : (v is int ? v : null);

    final s = asString(json['status']).trim().toLowerCase();
    final status = switch (s) {
      'employed' => EmploymentStatus.employed,
      'student' => EmploymentStatus.student,
      'self_employed' => EmploymentStatus.selfEmployed,
      'selfemployed' => EmploymentStatus.selfEmployed,
      'unemployed' => EmploymentStatus.unemployed,
      _ => EmploymentStatus.unemployed,
    };

    final p = asString(json['payPeriod']).trim().toLowerCase();
    final payPeriod = switch (p) {
      'weekly' => EmploymentPayPeriod.weekly,
      'monthly' => EmploymentPayPeriod.monthly,
      'yearly' => EmploymentPayPeriod.yearly,
      _ => null,
    };

    final currency = (json['payCurrency'] is String ? (json['payCurrency'] as String) : '').trim().toUpperCase();

    return EmploymentState(
      status: status,
      employer: json['employer'] is String ? json['employer'] as String : null,
      role: json['role'] is String ? json['role'] as String : null,
      payMinor: asIntOrNull(json['payMinor']),
      payCurrency: currency.isEmpty ? null : currency,
      payPeriod: payPeriod,
      startedAtMs: asIntOrNull(json['startedAtMs']),
      updatedAtMs: asIntOrNull(json['updatedAtMs']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'status': status.name,
      'employer': employer,
      'role': role,
      'payMinor': payMinor,
      'payCurrency': payCurrency,
      'payPeriod': payPeriod?.name,
      'startedAtMs': startedAtMs,
      'updatedAtMs': updatedAtMs,
    };
  }

  EmploymentState copyWith({
    EmploymentStatus? status,
    String? employer,
    String? role,
    int? payMinor,
    String? payCurrency,
    EmploymentPayPeriod? payPeriod,
    int? startedAtMs,
    int? updatedAtMs,
  }) {
    return EmploymentState(
      status: status ?? this.status,
      employer: employer ?? this.employer,
      role: role ?? this.role,
      payMinor: payMinor ?? this.payMinor,
      payCurrency: payCurrency ?? this.payCurrency,
      payPeriod: payPeriod ?? this.payPeriod,
      startedAtMs: startedAtMs ?? this.startedAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}
