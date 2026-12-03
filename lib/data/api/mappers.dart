import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../domain/models.dart';
import '../seed.dart';

/// Converts between API JSON and app models. Category ids differ (int on the server, slug locally),
/// so a name-based map is built once from GET /categories/.
class CategoryMap {
  CategoryMap(List<dynamic> remote) {
    for (final r in remote) {
      final local = categories.where((c) => c.name == r['name']).firstOrNull;
      if (local != null) {
        _toLocal[r['id'] as int] = local.id;
        _toRemote[local.id] = r['id'] as int;
      }
    }
  }
  final _toLocal = <int, String>{};
  final _toRemote = <String, int>{};
  String? local(dynamic remoteId) => remoteId == null ? null : _toLocal[remoteId];
  int? remote(String? localId) => localId == null ? null : _toRemote[localId];
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _accountTypes = {
  'cash': AccountType.cash,
  'bank': AccountType.bank,
  'mobile_money': AccountType.mobileMoney,
  'savings': AccountType.savings,
  'custom': AccountType.custom,
};

String accountTypeKey(AccountType t) => _accountTypes.entries.firstWhere((e) => e.value == t).key;

Color _colorFor(AccountType t) => switch (t) {
      AccountType.mobileMoney => Tone.sky,
      AccountType.bank => Tone.lime,
      AccountType.cash => Tone.leaf,
      AccountType.savings => Tone.teal,
      AccountType.custom => Tone.amber,
    };

Account accountFromJson(Map<String, dynamic> j) {
  final type = _accountTypes[j['type']] ?? AccountType.custom;
  return Account(
    id: j['id'] as String,
    name: j['name'] as String,
    type: type,
    currency: j['currency'] as String? ?? 'XOF',
    initialBalance: (j['initial_balance'] as num).toInt(),
    protectedReserve: j['is_protected_reserve'] == true,
    archived: j['archived'] == true,
    color: _colorFor(type),
  );
}

Tx txFromJson(Map<String, dynamic> j, CategoryMap cats) => Tx(
      id: j['id'] as String,
      kind: TxKind.values.byName(j['kind'] as String),
      status: j['status'] == 'planned' ? TxStatus.planned : TxStatus.confirmed,
      accountId: j['account'] as String,
      toAccountId: j['to_account'] as String?,
      amount: (j['amount'] as num).toInt(),
      fee: (j['fee'] as num?)?.toInt() ?? 0,
      categoryId: cats.local(j['category']),
      label: j['label'] as String? ?? '',
      date: DateTime.parse(j['occurred_on'] as String),
      debtId: j['debt'] as String?,
      version: (j['version'] as num?)?.toInt() ?? 1,
      sync: SyncState.synced,
    );

Map<String, dynamic> txToJson(Tx t, CategoryMap cats) => {
      'id': t.id,
      'kind': t.kind.name,
      'status': t.status.name,
      'account': t.accountId,
      'to_account': t.toAccountId,
      'amount': t.amount,
      'fee': t.fee,
      'category': cats.remote(t.categoryId),
      'label': t.label,
      'occurred_on': _day(t.date),
      'debt': t.debtId,
    };

// --- Planning: goals, contributions, budgets, debts ---------------------------------

/// Goal pictograms. The server stores the key; the app draws the icon and its colour.
const goalIcons = <String, (IconData, Color)>{
  'savings': (Icons.savings_outlined, Tone.lime),
  'emergency': (Icons.health_and_safety_outlined, Tone.teal),
  'moto': (Icons.two_wheeler_rounded, Tone.indigo),
  'car': (Icons.directions_car_outlined, Tone.sky),
  'home': (Icons.home_outlined, Tone.amber),
  'school': (Icons.backpack_outlined, Tone.amber),
  'travel': (Icons.flight_takeoff_rounded, Tone.sky),
  'phone': (Icons.smartphone_rounded, Tone.indigo),
  'business': (Icons.storefront_outlined, Tone.leaf),
  'party': (Icons.celebration_outlined, Tone.rose),
};

String day(DateTime d) => _day(d);
DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String);

Goal goalFromJson(Map<String, dynamic> j, List<Map<String, dynamic>> contributions) {
  final (icon, color) = goalIcons[j['icon']] ?? goalIcons['savings']!;
  return Goal(
    id: j['id'] as String,
    name: j['name'] as String,
    icon: icon,
    color: color,
    target: (j['target_amount'] as num).toInt(),
    targetDate: _date(j['target_date']),
    priority: (j['priority'] as num?)?.toInt() ?? 2,
    emergency: j['is_emergency_fund'] == true,
    contributions: [
      for (final c in contributions) Contribution((c['amount'] as num).toInt(), DateTime.parse(c['contributed_on'] as String))
    ],
  );
}

/// The app works with one monthly budget whose caps are per category.
Budget budgetFromJson(Map<String, dynamic> j, CategoryMap cats) => Budget(
      id: j['id'] as String,
      name: j['name'] as String,
      amount: (j['amount'] as num).toInt(),
      alertPct: (j['alert_threshold_pct'] as num?)?.toInt() ?? 80,
      limits: {
        for (final l in (j['lines'] as List? ?? const []).cast<Map<String, dynamic>>())
          if (cats.local(l['category']) != null) cats.local(l['category'])!: (l['limit'] as num).toInt()
      },
    );

Map<String, dynamic> budgetToJson(Budget b, CategoryMap cats, DateTime today) {
  final start = DateTime(today.year, today.month, 1);
  final end = DateTime(today.year, today.month + 1, 0);
  return {
    'id': b.id,
    'name': b.name,
    'period': 'monthly',
    'start': _day(start),
    'end': _day(end),
    'amount': b.amount,
    'alert_threshold_pct': b.alertPct,
    'lines': [
      for (final e in b.limits.entries)
        if (cats.remote(e.key) != null) {'category': cats.remote(e.key), 'limit': e.value}
    ],
  };
}

/// Rates: the API stores a percentage ("9.0000"), the app per mille (90) to stay integer.
Debt debtFromJson(Map<String, dynamic> j) => Debt(
      id: j['id'] as String,
      creditor: j['creditor'] as String,
      principal: (j['principal'] as num).toInt(),
      monthly: (j['monthly_installment'] as num?)?.toInt() ?? 0,
      ratePermille: (double.parse('${j['annual_rate'] ?? 0}') * 10).round(),
      nextDue: _date(j['next_due_date']) ?? _date(j['start_date'])!,
    );

String ratePercent(int permille) => '${permille ~/ 10}.${permille % 10}';
