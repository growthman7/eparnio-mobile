import 'package:eparnio_mobile/core/money/money.dart';
import 'package:eparnio_mobile/domain/ledger.dart';
import 'package:eparnio_mobile/domain/models.dart';
import 'package:eparnio_mobile/domain/simulator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const wave = Account(id: 'w', name: 'Wave', type: AccountType.mobileMoney, initialBalance: 100000);
  const bank = Account(id: 'b', name: 'Banque', type: AccountType.bank, initialBalance: 500000);
  const reserve = Account(id: 'r', name: 'Urgence', type: AccountType.savings, initialBalance: 300000, protectedReserve: true);
  final d = DateTime(2026, 12, 2);

  Tx tx(TxKind k, int amount, {String acc = 'w', String? to, TxStatus st = TxStatus.confirmed, int fee = 0}) =>
      Tx(id: '$k$amount$st', kind: k, accountId: acc, toAccountId: to, amount: amount, date: d, status: st, fee: fee);

  group('Ledger (spec §7)', () {
    test('planned operations never move the real balance', () {
      final txs = [tx(TxKind.expense, 10000, st: TxStatus.planned), tx(TxKind.income, 50000, st: TxStatus.planned)];
      expect(Ledger.balance(wave, txs), 100000);
    });

    test('transfer moves both accounts and is neither income nor expense', () {
      final txs = [tx(TxKind.transfer, 40000, to: 'b')];
      expect(Ledger.balance(wave, txs), 60000);
      expect(Ledger.balance(bank, txs), 540000);
      final f = Ledger.flows(txs, DateTime(2026, 12, 1), DateTime(2027, 1, 1));
      expect((f.income, f.expense), (0, 0));
    });

    test('fees are debited once, from the source', () {
      final txs = [tx(TxKind.transfer, 10000, to: 'b', fee: 100)];
      expect(Ledger.balance(wave, txs), 89900);
      expect(Ledger.balance(bank, txs), 510000);
    });

    test('protected reserve can be excluded from mobilisable money', () {
      expect(Ledger.total([wave, bank, reserve], const []), 900000);
      expect(Ledger.total([wave, bank, reserve], const [], excludeProtected: true), 600000);
    });
  });

  group('Purchase simulator', () {
    const s = Situation(
        liquidity: 500000, upcomingEssentials: 150000, debtDue: 50000, goalCommitments: 100000, monthlyCapacity: 80000);
    test('four verdicts', () {
      expect(simulatePurchase(150000, s, d).verdict, Verdict.affordableNow);
      final r = simulatePurchase(250000, s, d);
      expect((r.verdict, r.goalImpact), (Verdict.withGoalImpact, 50000));
      expect(simulatePurchase(400000, s, d).verdict, Verdict.wait);
      const broke = Situation(
          liquidity: 500000, upcomingEssentials: 150000, debtDue: 50000, goalCommitments: 100000, monthlyCapacity: 0);
      expect(simulatePurchase(400000, broke, d).verdict, Verdict.notAffordable);
    });

    test('a balance above the price is not enough', () {
      const s2 = Situation(
          liquidity: 450000, upcomingEssentials: 150000, debtDue: 50000, goalCommitments: 100000, monthlyCapacity: 80000);
      expect(simulatePurchase(400000, s2, d).verdict, isNot(Verdict.affordableNow));
    });
  });

  group('Credit (integer maths, same result as the Django engine)', () {
    test('12 % over 12 months on 1 000 000', () {
      final p = simulateCredit(price: 1200000, downPayment: 200000, rateBps: 1200, months: 12, start: d);
      expect(p.installment, 88849);
      expect(p.rows.last.remaining, 0);
      expect(p.rows.fold(0, (a, r) => a + r.capital), 1000000);
    });
    test('zero rate', () {
      final p = simulateCredit(price: 120000, downPayment: 0, rateBps: 0, months: 12, start: d);
      expect(p.totalInterest, 0);
      expect(p.installment, 10000);
    });
  });

  group('Money formatting', () {
    test('XOF grouping and parsing', () {
      expect(fcfa(1250000), '1\u202F250\u202F000 FCFA');
      expect(fcfa(-4500), '−4\u202F500 FCFA');
      expect(parseAmount('150 000'), 150000);
      expect(parseAmount('abc'), isNull);
    });
  });
}
