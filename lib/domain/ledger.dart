import 'models.dart';

/// Financial rules (spec §7), kept out of widgets and fully unit-tested.
abstract final class Ledger {
  /// Signed movement a transaction applies to [accountId]. Planned → 0.
  static int movement(Tx t, String accountId) {
    if (!t.isConfirmed) return 0;
    switch (t.kind) {
      case TxKind.income:
        return t.accountId == accountId ? t.amount - t.fee : 0;
      case TxKind.expense:
        return t.accountId == accountId ? -(t.amount + t.fee) : 0;
      case TxKind.transfer:
        var m = 0;
        if (t.accountId == accountId) m -= t.amount + t.fee;
        if (t.toAccountId == accountId) m += t.amount;
        return m;
    }
  }

  static int balance(Account a, Iterable<Tx> txs) =>
      txs.fold(a.initialBalance, (s, t) => s + movement(t, a.id));

  /// Sum of real balances of active XOF accounts. Never mixes currencies.
  static int total(Iterable<Account> accounts, Iterable<Tx> txs, {bool excludeProtected = false}) => accounts
      .where((a) => !a.archived && a.currency == 'XOF' && !(excludeProtected && a.protectedReserve))
      .fold(0, (s, a) => s + balance(a, txs));

  /// Confirmed income/expense in [from, to). Transfers are neither.
  static ({int income, int expense}) flows(Iterable<Tx> txs, DateTime from, DateTime to) {
    var inc = 0, exp = 0;
    for (final t in txs) {
      if (!t.isConfirmed || t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      if (t.kind == TxKind.income) inc += t.amount;
      if (t.kind == TxKind.expense) exp += t.amount;
    }
    return (income: inc, expense: exp);
  }

  static Map<String, int> spentByCategory(Iterable<Tx> txs, DateTime from, DateTime to) {
    final m = <String, int>{};
    for (final t in txs) {
      if (t.kind != TxKind.expense || !t.isConfirmed || t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      if (t.debtId != null) continue; // a repayment counts against the debt, not a spending category
      final k = t.categoryId ?? 'other';
      m[k] = (m[k] ?? 0) + t.amount;
    }
    return m;
  }

  /// Daily closing balance over the last [days] days, for the trend line.
  static List<int> history(Iterable<Account> accounts, List<Tx> txs, DateTime today, int days) {
    final out = <int>[];
    for (var d = days - 1; d >= 0; d--) {
      final cut = DateTime(today.year, today.month, today.day + 1 - d);
      out.add(total(accounts, txs.where((t) => t.date.isBefore(cut))));
    }
    return out;
  }
}
