/// Deterministic purchase & credit engine (mirror of eparnio-api/apps/simulator/engine.py),
/// so the simulator works offline. All money is int (XOF).
library;

enum Verdict { affordableNow, withGoalImpact, wait, notAffordable }

class Situation {
  const Situation({
    required this.liquidity,
    required this.upcomingEssentials,
    required this.debtDue,
    required this.goalCommitments,
    required this.monthlyCapacity,
    this.safetyMargin = 0,
  });
  final int liquidity, upcomingEssentials, debtDue, goalCommitments, monthlyCapacity, safetyMargin;

  /// Obligations are subtracted exactly once.
  int get mobilisable => liquidity - upcomingEssentials - debtDue - safetyMargin;
}

class PurchaseResult {
  const PurchaseResult(this.verdict, this.price, this.mobilisable, this.goalImpact, this.waitUntil);
  final Verdict verdict;
  final int price, mobilisable, goalImpact;
  final DateTime? waitUntil;
  int get afterPurchase => mobilisable - price;
}

DateTime addMonths(DateTime d, int m) {
  final total = d.month - 1 + m;
  return DateTime(d.year + total ~/ 12, total % 12 + 1, d.day.clamp(1, 28));
}

PurchaseResult simulatePurchase(int price, Situation s, DateTime today) {
  final mob = s.mobilisable;
  final free = mob - s.goalCommitments;
  if (price <= free) return PurchaseResult(Verdict.affordableNow, price, mob, 0, null);
  if (price <= mob) return PurchaseResult(Verdict.withGoalImpact, price, mob, price - free, null);
  if (s.monthlyCapacity > 0) {
    final missing = price - (free > 0 ? free : 0);
    final months = (missing + s.monthlyCapacity - 1) ~/ s.monthlyCapacity;
    if (months <= 36) return PurchaseResult(Verdict.wait, price, mob, 0, addMonths(today, months));
  }
  return PurchaseResult(Verdict.notAffordable, price, mob, 0, null);
}

class CreditRow {
  const CreditRow(this.n, this.date, this.installment, this.interest, this.capital, this.remaining);
  final int n, installment, interest, capital, remaining;
  final DateTime date;
}

class CreditPlan {
  const CreditPlan(this.financed, this.installment, this.totalInterest, this.fees, this.rows);
  final int financed, installment, totalInterest, fees;
  final List<CreditRow> rows;
  int get totalCost => totalInterest + fees;
}

/// Constant installment. Rate is annual in basis points (1200 = 12 %) to stay exact;
/// intermediate maths uses a scaled integer fixed-point (1e12) to avoid binary floats.
CreditPlan simulateCredit({
  required int price,
  required int downPayment,
  required int rateBps,
  required int months,
  int fees = 0,
  required DateTime start,
}) {
  final principal = price - downPayment;
  if (principal <= 0 || months <= 0) {
    throw ArgumentError('Montant financé et durée doivent être positifs.');
  }
  final scale = BigInt.from(10).pow(12);
  // monthly rate r = bps / 10000 / 12, scaled
  final r = BigInt.from(rateBps) * scale ~/ BigInt.from(120000);
  int roundDiv(BigInt a, BigInt b) => ((a * BigInt.two + b) ~/ (b * BigInt.two)).toInt();
  int installment;
  if (r == BigInt.zero) {
    installment = (principal * 2 + months) ~/ (months * 2);
  } else {
    // (1+r)^n scaled
    var pow = scale;
    for (var i = 0; i < months; i++) {
      pow = pow * (scale + r) ~/ scale;
    }
    // P * r * pow / (pow - 1)
    installment = roundDiv(BigInt.from(principal) * r * pow ~/ scale, pow - scale);
  }
  var balance = principal, totalInterest = 0;
  final rows = <CreditRow>[];
  for (var n = 1; n <= months; n++) {
    final interest = roundDiv(BigInt.from(balance) * r, scale);
    final pay = n < months ? installment : balance + interest;
    final capital = pay - interest;
    balance -= capital;
    totalInterest += interest;
    rows.add(CreditRow(n, addMonths(start, n), pay, interest, capital, balance));
  }
  return CreditPlan(principal, installment, totalInterest, fees, rows);
}

/// [amount] split by percentages (summing to 100); savings gets the rounding remainder so the parts add up exactly.
({int needs, int wants, int savings}) splitAmount(int amount, ({int needs, int wants, int savings}) pct) {
  final n = amount * pct.needs ~/ 100, w = amount * pct.wants ~/ 100;
  return (needs: n, wants: w, savings: amount - n - w);
}

/// Months until each goal is reached when [perMonth] of savings funds them one after the other,
/// in the given order. Null when nothing is saved.
List<int>? goalMonths(List<int> missingInOrder, int perMonth) {
  if (perMonth <= 0) return null;
  var total = 0;
  return [
    for (final m in missingInOrder) (total += m) == 0 ? 0 : (total + perMonth - 1) ~/ perMonth,
  ];
}
