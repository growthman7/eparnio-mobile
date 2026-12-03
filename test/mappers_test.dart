import 'package:eparnio_mobile/data/api/mappers.dart';
import 'package:eparnio_mobile/domain/ledger.dart';
import 'package:eparnio_mobile/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cats = CategoryMap([
    {'id': 7, 'name': 'Alimentation'},
    {'id': 9, 'name': 'Transport'},
  ]);

  test('debt rate: API percentage <-> app per mille, no float drift', () {
    final d = debtFromJson({
      'id': 'd1', 'creditor': 'Coopec', 'principal': 540000, 'annual_rate': '9.5000',
      'monthly_installment': 45000, 'start_date': '2026-11-01', 'next_due_date': '2027-01-05',
    });
    expect(d.ratePermille, 95);
    expect(ratePercent(d.ratePermille), '9.5');
    expect(d.nextDue, DateTime(2027, 1, 5));
  });

  test('budget caps go out as remote category ids and come back as slugs', () {
    const b = Budget(id: 'b1', name: 'Budget du mois', amount: 95000, limits: {'food': 70000, 'transport': 25000});
    final j = budgetToJson(b, cats, DateTime(2026, 2, 10));
    expect(j['start'], '2026-02-01');
    expect(j['end'], '2026-02-28');
    expect(j['lines'], [{'category': 7, 'limit': 70000}, {'category': 9, 'limit': 25000}]);
    expect(budgetFromJson(j, cats).limits, b.limits);
  });

  test('goal keeps its contributions as a virtual allocation', () {
    final g = goalFromJson(
      {'id': 'g1', 'name': 'Moto', 'icon': 'moto', 'target_amount': 600000, 'target_date': null, 'priority': 1},
      [
        {'amount': 50000, 'contributed_on': '2026-11-02'},
        {'amount': 25000, 'contributed_on': '2026-12-01'},
      ],
    );
    expect(g.saved, 75000);
    expect(g.missing, 525000);
    expect(g.targetDate, isNull);
  });

  test('a debt repayment is sent with its debt and kept out of spending categories', () {
    final t = Tx(
      id: 't1', kind: TxKind.expense, accountId: 'a1', amount: 30000, label: 'Remboursement Coopec',
      date: DateTime(2026, 12, 3), debtId: 'd1',
    );
    expect(txToJson(t, cats)['debt'], 'd1');
    final spent = Ledger.spentByCategory([t], DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect(spent, isEmpty);
  });
}
