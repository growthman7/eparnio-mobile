import 'package:flutter/material.dart';

enum AccountType {
  cash('Espèces', Icons.payments_outlined),
  bank('Banque', Icons.account_balance_outlined),
  mobileMoney('Mobile Money', Icons.phone_iphone_rounded),
  savings('Épargne', Icons.savings_outlined),
  custom('Personnalisé', Icons.wallet_outlined);

  const AccountType(this.label, this.icon);
  final String label;
  final IconData icon;
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.initialBalance,
    this.currency = 'XOF',
    this.protectedReserve = false,
    this.archived = false,
    this.color = const Color(0xFFC6F432),
  });
  final String id, name, currency;
  final AccountType type;
  final int initialBalance;
  final bool protectedReserve, archived;
  final Color color;
}

enum TxKind { income, expense, transfer }

enum TxStatus { planned, confirmed }

/// Local sync state of a record created or edited on the device (spec §9).
enum SyncState { pending, inFlight, synced, error, conflict }

enum CategoryGroup { needs, wants, savings }

class Category {
  const Category(this.id, this.name, this.kind, this.icon, this.color, {this.group = CategoryGroup.needs});
  final String id, name;
  final TxKind kind;
  final IconData icon;
  final Color color;
  final CategoryGroup group;
}

class Tx {
  const Tx({
    required this.id,
    required this.kind,
    required this.accountId,
    required this.amount,
    required this.date,
    this.status = TxStatus.confirmed,
    this.toAccountId,
    this.fee = 0,
    this.categoryId,
    this.label = '',
    this.debtId,
    this.sync = SyncState.synced,
    this.version = 1,
  });
  final String id, accountId;
  final String? toAccountId, categoryId, debtId;
  final TxKind kind;
  final TxStatus status;
  final int amount, fee, version;
  final DateTime date;
  final String label;
  final SyncState sync;

  bool get isConfirmed => status == TxStatus.confirmed;

  /// Local (SQLite) representation; categories keep their local slug.
  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind.name,
        'status': status.name,
        'account': accountId,
        'to_account': toAccountId,
        'amount': amount,
        'fee': fee,
        'category': categoryId,
        'label': label,
        'date': date.toIso8601String(),
        'debt': debtId,
        'sync': sync.name,
        'version': version,
      };

  factory Tx.fromMap(Map<String, dynamic> m) => Tx(
        id: m['id'] as String,
        kind: TxKind.values.byName(m['kind'] as String),
        status: TxStatus.values.byName(m['status'] as String),
        accountId: m['account'] as String,
        toAccountId: m['to_account'] as String?,
        amount: m['amount'] as int,
        fee: m['fee'] as int? ?? 0,
        categoryId: m['category'] as String?,
        label: m['label'] as String? ?? '',
        date: DateTime.parse(m['date'] as String),
        debtId: m['debt'] as String?,
        sync: SyncState.values.byName(m['sync'] as String? ?? 'synced'),
        version: m['version'] as int? ?? 1,
      );

  Tx copyWith({TxStatus? status, SyncState? sync, int? version}) => Tx(
        id: id,
        kind: kind,
        accountId: accountId,
        amount: amount,
        date: date,
        status: status ?? this.status,
        toAccountId: toAccountId,
        fee: fee,
        categoryId: categoryId,
        label: label,
        debtId: debtId,
        sync: sync ?? this.sync,
        version: version ?? this.version,
      );
}

class Contribution {
  const Contribution(this.amount, this.date);
  final int amount;
  final DateTime date;
}

class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.target,
    this.targetDate,
    this.priority = 2,
    this.emergency = false,
    this.contributions = const [],
  });
  final String id, name;
  final IconData icon;
  final Color color;
  final int target, priority;
  final DateTime? targetDate;
  final bool emergency;
  final List<Contribution> contributions;

  /// Virtual allocation: never added to an account balance a second time (spec §7).
  int get saved => contributions.fold(0, (s, c) => s + c.amount);
  int get missing => (target - saved).clamp(0, target);
  bool get reached => saved >= target;

  Goal withContribution(Contribution c) => Goal(
        id: id,
        name: name,
        icon: icon,
        color: color,
        target: target,
        targetDate: targetDate,
        priority: priority,
        emergency: emergency,
        contributions: [...contributions, c],
      );
}

class Budget {
  const Budget({required this.id, required this.name, required this.amount, required this.limits,
      this.alertPct = 80});
  final String id, name;
  final int amount, alertPct;
  final Map<String, int> limits; // categoryId -> monthly cap
}

class Debt {
  const Debt({
    required this.id,
    required this.creditor,
    required this.principal,
    required this.monthly,
    required this.ratePermille,
    required this.nextDue,
  });
  final String id, creditor;
  final int principal, monthly;
  final int ratePermille; // annual rate in ‰ to stay integer (120 = 12 %)
  final DateTime nextDue;
}

class AppNotification {
  const AppNotification(this.title, this.body, this.icon, this.color, this.when);
  final String title, body;
  final IconData icon;
  final Color color;
  final DateTime when;
}
