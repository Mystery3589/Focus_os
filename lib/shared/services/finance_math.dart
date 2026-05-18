import 'dart:math' as math;

import '../models/finance.dart';

/// Finance math helpers.
///
/// Goals:
/// - Keep UI dumb (no balance math in widgets).
/// - Treat amounts as integer minor units.
/// - Be defensive and deterministic for backups/tests.
class FinanceMath {
  // Currency minor-unit exponent (ISO 4217-ish). Default to 2.
  // We can extend this as-needed.
  static const Map<String, int> _currencyDecimals = {
    'BHD': 3,
    'IQD': 3,
    'JOD': 3,
    'KWD': 3,
    'LYD': 3,
    'OMR': 3,
    'TND': 3,
    'CLP': 0,
    'DJF': 0,
    'GNF': 0,
    'ISK': 0,
    'JPY': 0,
    'KMF': 0,
    'KRW': 0,
    'PYG': 0,
    'RWF': 0,
    'UGX': 0,
    'VND': 0,
    'VUV': 0,
    'XAF': 0,
    'XOF': 0,
    'XPF': 0,
  };

  static int decimalsForCurrency(String currencyCode) {
    final c = currencyCode.trim().toUpperCase();
    return _currencyDecimals[c] ?? 2;
  }

  static int _pow10i(int exp) {
    var out = 1;
    for (var i = 0; i < exp; i++) {
      out *= 10;
    }
    return out;
  }

  /// Formats minor units into a human-readable string with currency-correct decimals.
  ///
  /// Example (USD): 12345 -> "123.45".
  /// Example (JPY): 12345 -> "12345".
  static String formatMinor(int minor, {required String currency}) {
    final d = decimalsForCurrency(currency);
    final sign = minor < 0 ? '-' : '';
    final v = minor.abs();
    if (d == 0) return '$sign$v';

    final denom = _pow10i(d);
    final whole = v ~/ denom;
    final frac = (v % denom).toString().padLeft(d, '0');
    return '$sign$whole.$frac';
  }

  /// Parses a decimal string into minor units for [currency].
  ///
  /// Accepts:
  /// - leading/trailing whitespace
  /// - commas as thousands separators
  /// - optional leading '+'/'-'
  ///
  /// Returns null if parsing fails.
  static int? parseToMinor(String input, {required String currency}) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final d = decimalsForCurrency(currency);

    // Remove commas/spaces in-between digits.
    final cleaned = trimmed.replaceAll(',', '');

    // Normalize leading +.
    final normalized = cleaned.startsWith('+') ? cleaned.substring(1) : cleaned;

    final negative = normalized.startsWith('-');
    final body = negative ? normalized.substring(1) : normalized;
    if (body.isEmpty) return null;

    if (d == 0) {
      final asInt = int.tryParse(body);
      if (asInt == null) return null;
      return negative ? -asInt : asInt;
    }

    final parts = body.split('.');
    if (parts.length > 2) return null;

    final wholeStr = parts[0].isEmpty ? '0' : parts[0];
    final whole = int.tryParse(wholeStr);
    if (whole == null) return null;

    final fracStr = parts.length == 2 ? parts[1] : '';
    if (fracStr.length > d) {
      // Too precise for the currency.
      return null;
    }
    final paddedFrac = fracStr.padRight(d, '0');
    final frac = int.tryParse(paddedFrac.isEmpty ? '0' : paddedFrac);
    if (frac == null) return null;

    final denom = _pow10i(d);
    final minor = whole * denom + frac;
    return negative ? -minor : minor;
  }

  /// Computes the derived balance for an account:
  /// opening balance + (incomes - expenses) affecting that account.
  ///
  /// Transfer legs are just income/expense transactions with a shared groupId.
  static int accountBalanceMinor(FinanceState finance, String accountId) {
    final acc = finance.accounts.where((a) => a.id == accountId).cast<FinanceAccount?>().firstWhere(
          (a) => a != null,
          orElse: () => null,
        );
    if (acc == null) return 0;

    var total = acc.effectiveOpeningBalanceMinor;
    for (final t in finance.transactions) {
      if (t.accountId != accountId) continue;
      if (t.kind == FinanceTransactionKind.income) {
        total += t.amountMinor.abs();
      } else if (t.kind == FinanceTransactionKind.expense) {
        total -= t.amountMinor.abs();
      }
      // Transfer kind is not expected for account-attached entries in our chosen model.
    }
    return total;
  }

  /// Sums balances by currency for accounts matching [predicate].
  static Map<String, int> sumAccountBalancesByCurrency(
    FinanceState finance, {
    required bool Function(FinanceAccount a) predicate,
  }) {
    final out = <String, int>{};
    for (final a in finance.accounts) {
      if (!predicate(a)) continue;
      final c = a.currency.trim().toUpperCase();
      if (c.isEmpty) continue;
      final bal = accountBalanceMinor(finance, a.id);
      out[c] = (out[c] ?? 0) + bal;
    }
    return out;
  }

  /// Converts [amountMinor] from [fromCurrency] to [toCurrency] using [rate].
  ///
  /// [rate] semantics: 1 fromCurrency (in major units) = rate toCurrency (in major units).
  ///
  /// Uses half-up rounding.
  static int convertMinor({
    required int amountMinor,
    required String fromCurrency,
    required String toCurrency,
    required double rate,
  }) {
    final fromD = decimalsForCurrency(fromCurrency);
    final toD = decimalsForCurrency(toCurrency);

    final fromDenom = _pow10i(fromD);
    final toDenom = _pow10i(toD);

    final majorFrom = amountMinor / fromDenom;
    final majorTo = majorFrom * rate;
    final minorTo = majorTo * toDenom;

    // Half-up rounding.
    final rounded = minorTo.isNegative ? -_roundHalfUp(minorTo.abs()) : _roundHalfUp(minorTo);
    return rounded;
  }

  static int _roundHalfUp(double v) {
    final floorV = v.floorToDouble();
    final frac = v - floorV;
    if (frac > 0.5) return v.ceil();
    if (frac < 0.5) return v.floor();
    // Exactly .5
    return floorV.toInt() + 1;
  }

  /// Finds a direct FX rate entry (base->quote) in [finance.fxRates].
  /// Returns null if no usable rate exists.
  static FinanceFxRate? findRate(FinanceState finance, {required String base, required String quote}) {
    final b = base.trim().toUpperCase();
    final q = quote.trim().toUpperCase();
    if (b.isEmpty || q.isEmpty || b == q) return null;

    FinanceFxRate? best;
    for (final r in finance.fxRates) {
      if (r.baseCurrency.toUpperCase() != b) continue;
      if (r.quoteCurrency.toUpperCase() != q) continue;
      if (r.rate <= 0) continue;
      if (best == null || r.asOfMs > best.asOfMs) {
        best = r;
      }
    }
    return best;
  }

  /// Converts using the best available cached FX rate. Returns null if missing.
  static int? convertMinorUsingCache(
    FinanceState finance, {
    required int amountMinor,
    required String fromCurrency,
    required String toCurrency,
  }) {
    final from = fromCurrency.trim().toUpperCase();
    final to = toCurrency.trim().toUpperCase();
    if (from == to) return amountMinor;

    // Direct rate from->to.
    final direct = findRate(finance, base: from, quote: to);
    if (direct != null) {
      return convertMinor(amountMinor: amountMinor, fromCurrency: from, toCurrency: to, rate: direct.rate);
    }

    // If we only have baseCurrency table (common), attempt via base.
    final base = finance.baseCurrency.trim().toUpperCase();
    if (base.isEmpty) return null;

    // from -> base (need inverse), then base -> to.
    final baseToFrom = findRate(finance, base: base, quote: from);
    final baseToTo = findRate(finance, base: base, quote: to);
    if (baseToFrom == null || baseToTo == null) return null;

    final rateFromToBase = 1.0 / baseToFrom.rate;
    final tmp = convertMinor(amountMinor: amountMinor, fromCurrency: from, toCurrency: base, rate: rateFromToBase);
    return convertMinor(amountMinor: tmp, fromCurrency: base, toCurrency: to, rate: baseToTo.rate);
  }

  /// Returns a stable string key for grouping days.
  static String dayKeyYmd(int atMs) {
    try {
      final dt = DateTime.fromMillisecondsSinceEpoch(atMs);
      final y = dt.year.toString().padLeft(4, '0');
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      return '$y-$m-$d';
    } catch (_) {
      return 'unknown';
    }
  }

  static int clampInt(int v, {int min = -0x3fffffff, int max = 0x3fffffff}) {
    return math.min(max, math.max(min, v));
  }
}
