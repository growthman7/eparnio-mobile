import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';
import '../domain/models.dart';

/// Demo data so every screen has real content before the API is connected.
const categories = <Category>[
  Category('salary', 'Salaire', TxKind.income, Icons.work_outline_rounded, Tone.lime),
  Category('business', 'Activité commerciale', TxKind.income, Icons.storefront_outlined, Tone.teal),
  Category('freelance', 'Freelance', TxKind.income, Icons.laptop_mac_rounded, Tone.sky),
  Category('other_in', 'Autre revenu', TxKind.income, Icons.add_card_outlined, Tone.leaf),
  Category('housing', 'Logement', TxKind.expense, Icons.home_outlined, Tone.indigo),
  Category('food', 'Alimentation', TxKind.expense, Icons.shopping_basket_outlined, Tone.amber),
  Category('transport', 'Transport', TxKind.expense, Icons.directions_bus_outlined, Tone.sky),
  Category('health', 'Santé', TxKind.expense, Icons.favorite_border_rounded, Tone.rose),
  Category('education', 'Éducation', TxKind.expense, Icons.school_outlined, Tone.teal),
  Category('telecom', 'Communication', TxKind.expense, Icons.wifi_rounded, Tone.indigo),
  Category('leisure', 'Loisirs', TxKind.expense, Icons.sports_esports_outlined, Tone.rose, group: CategoryGroup.wants),
  Category('shopping', 'Achats', TxKind.expense, Icons.shopping_bag_outlined, Tone.amber, group: CategoryGroup.wants),
  Category('subs', 'Abonnements', TxKind.expense, Icons.subscriptions_outlined, Tone.indigo, group: CategoryGroup.wants),
  Category('bills', 'Factures', TxKind.expense, Icons.receipt_long_outlined, Tone.leaf),
  Category('family', 'Famille', TxKind.expense, Icons.diversity_3_outlined, Tone.amber),
  Category('other', 'Autres', TxKind.expense, Icons.more_horiz_rounded, Tone.muted, group: CategoryGroup.wants),
];

Category categoryById(String? id) =>
    categories.firstWhere((c) => c.id == id, orElse: () => categories.last);

const accounts = <Account>[
  Account(id: 'wave', name: 'Wave', type: AccountType.mobileMoney, initialBalance: 96500, color: Tone.sky),
  Account(id: 'orange', name: 'Orange Money', type: AccountType.mobileMoney, initialBalance: 41000, color: Tone.amber),
  Account(id: 'bank', name: 'Compte courant', type: AccountType.bank, initialBalance: 512000, color: Tone.lime),
  Account(id: 'cash', name: 'Espèces', type: AccountType.cash, initialBalance: 35000, color: Tone.leaf),
  Account(
      id: 'reserve',
      name: "Fonds d'urgence",
      type: AccountType.savings,
      initialBalance: 300000,
      protectedReserve: true,
      color: Tone.teal),
];

List<Tx> seedTransactions(DateTime today) {
  final txs = <Tx>[];
  var n = 0;
  void add(TxKind k, String acc, int amount, DateTime date, String label,
      {String? cat, String? to, TxStatus status = TxStatus.confirmed, int fee = 0, String? debt}) {
    // Confirmed operations cannot be in the future.
    if (status == TxStatus.confirmed && date.isAfter(today)) return;
    txs.add(Tx(
      id: 'seed-${n++}',
      kind: k,
      accountId: acc,
      toAccountId: to,
      amount: amount,
      date: date,
      categoryId: cat,
      label: label,
      status: status,
      fee: fee,
      debtId: debt,
    ));
  }

  // Recurring month pattern over the current and two previous months.
  for (final m in [0, 1, 2]) {
    DateTime on(int day, [int h = 10]) => DateTime(today.year, today.month - m, day, h, (day * 7) % 60);
    add(TxKind.income, 'bank', 450000, on(1, 8), 'Salaire', cat: 'salary');
    add(TxKind.expense, 'bank', 125000, on(2, 9), 'Loyer Cocody', cat: 'housing');
    add(TxKind.transfer, 'bank', 60000, on(2, 12), 'Vers Wave', to: 'wave');
    add(TxKind.expense, 'wave', 15000, on(3, 18), 'Forfait internet', cat: 'telecom');
    add(TxKind.expense, 'cash', 4500, on(3, 8), 'Gbaka & taxi', cat: 'transport');
    add(TxKind.expense, 'cash', 22500, on(2, 17), 'Marché de Treichville', cat: 'food');
    add(TxKind.expense, 'orange', 9800, on(6), 'Facture CIE', cat: 'bills');
    add(TxKind.expense, 'wave', 18000, on(10, 19), 'Courses Prosuma', cat: 'food');
    add(TxKind.expense, 'orange', 6500, on(14, 21), 'Ciné & sortie', cat: 'leisure');
    add(TxKind.income, 'wave', 85000, on(15, 16), 'Mission design', cat: 'freelance');
    add(TxKind.expense, 'cash', 30000, on(18), 'Aide à la famille', cat: 'family');
    add(TxKind.expense, 'wave', 3500, on(20), 'Abonnement musique', cat: 'subs');
    add(TxKind.expense, 'bank', 27000, on(22), 'Pharmacie', cat: 'health');
    add(TxKind.expense, 'wave', 7000, on(25, 9), 'Transport du mois', cat: 'transport');
  }
  add(TxKind.expense, 'wave', 12500, DateTime(today.year, today.month, today.day, 0, 5).isAfter(today) ? today : today.subtract(const Duration(minutes: 40)), 'Déjeuner maquis', cat: 'food');
  add(TxKind.expense, 'orange', 38000, today.subtract(const Duration(days: 9)), 'Baskets', cat: 'shopping');
  // Planned items: they never move a real balance.
  final next = DateTime(today.year, today.month + 1, 1, 8);
  add(TxKind.income, 'bank', 450000, next, 'Salaire (attendu)', cat: 'salary', status: TxStatus.planned);
  add(TxKind.expense, 'bank', 125000, next.add(const Duration(days: 1)), 'Loyer (prévu)', cat: 'housing', status: TxStatus.planned);
  add(TxKind.expense, 'bank', 45000, today.add(const Duration(days: 12)), 'Échéance prêt moto',
      status: TxStatus.planned, debt: 'moto-loan');
  return txs;
}

List<Goal> seedGoals(DateTime today) => [
      Goal(
        id: 'emergency',
        name: "Fonds d'urgence",
        icon: Icons.health_and_safety_outlined,
        color: Tone.teal,
        target: 900000,
        priority: 1,
        emergency: true,
        contributions: [Contribution(300000, today.subtract(const Duration(days: 120)))],
      ),
      Goal(
        id: 'moto',
        name: 'Moto Yamaha',
        icon: Icons.two_wheeler_rounded,
        color: Tone.indigo,
        target: 850000,
        targetDate: DateTime(today.year + 1, 6, 1),
        contributions: [
          Contribution(250000, today.subtract(const Duration(days: 75))),
          Contribution(90000, today.subtract(const Duration(days: 40))),
          Contribution(75000, today.subtract(const Duration(days: 9))),
        ],
      ),
      Goal(
        id: 'school',
        name: 'Rentrée scolaire',
        icon: Icons.backpack_outlined,
        color: Tone.amber,
        target: 250000,
        targetDate: DateTime(today.year + 1, 9, 1),
        priority: 1,
        contributions: [Contribution(120000, today.subtract(const Duration(days: 30)))],
      ),
    ];

const seedBudget = Budget(id: 'month', name: 'Budget du mois', amount: 380000, limits: {
  'housing': 130000,
  'food': 70000,
  'transport': 25000,
  'telecom': 20000,
  'leisure': 25000,
  'shopping': 30000,
  'family': 40000,
});

List<Debt> seedDebts(DateTime today) => [
      Debt(
          id: 'moto-loan',
          creditor: 'Prêt moto — Coopec',
          principal: 540000,
          monthly: 45000,
          ratePermille: 90,
          nextDue: today.add(const Duration(days: 12))),
      Debt(
          id: 'family',
          creditor: 'Avance de Tonton Yao',
          principal: 100000,
          monthly: 20000,
          ratePermille: 0,
          nextDue: today.add(const Duration(days: 20))),
    ];
