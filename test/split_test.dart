import 'package:eparnio_mobile/data/store.dart';
import 'package:eparnio_mobile/domain/models.dart';
import 'package:eparnio_mobile/domain/simulator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const wave = Account(id: 'w', name: 'Wave', type: AccountType.mobileMoney, initialBalance: 100000, color: Colors.blue);
  const save = Account(id: 's', name: 'Épargne', type: AccountType.savings, initialBalance: 0, color: Colors.green);
  Tx move(String from, String to, int amount) => Tx(
      id: '$from$to$amount', kind: TxKind.transfer, accountId: from, toAccountId: to, amount: amount,
      date: DateTime(2026, 12, 3));
  AppState state({List<Tx> txs = const [], ({int needs, int wants, int savings}) split = (needs: 50, wants: 30, savings: 20)}) =>
      AppState(
        today: DateTime(2026, 12, 4), userName: 'A', accounts: const [wave, save], txs: txs, goals: const [],
        budget: const Budget(id: 'b', name: 'B', amount: 0, limits: {}), debts: const [], queue: const [], split: split,
      );

  test('the split always adds up to the income, rounding goes to savings', () {
    final a = state(split: (needs: 33, wants: 33, savings: 34)).allocate(100001);
    expect(a.needs + a.wants + a.savings, 100001);
    expect(state().allocate(150000), (needs: 75000, wants: 45000, savings: 30000));
  });

  test('savings: deposits minus withdrawals this month, balance on the savings account', () {
    final s = state(txs: [move('w', 's', 30000), move('s', 'w', 5000)]);
    expect(s.monthSaved, 25000);
    expect(s.savingsBalance, 25000);
    expect(s.realTotal, 100000); // moving money aside does not change what you own
  });

  test('salary simulation: goals are reached one after the other with the savings part', () {
    final a = splitAmount(300000, (needs: 50, wants: 30, savings: 20));
    expect(a, (needs: 150000, wants: 90000, savings: 60000));
    expect(goalMonths([120000, 100000, 0], a.savings), [2, 4, 4]); // 220 000 needs 3.7 months → 4
    expect(goalMonths([50000], 0), isNull);
  });
}
