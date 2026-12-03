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
    };
