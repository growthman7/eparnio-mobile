import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../domain/ledger.dart';
import '../domain/models.dart';
import '../domain/simulator.dart';
import 'seed.dart' as seed;

/// One pending operation in the offline queue (spec §9).
class SyncOp {
  const SyncOp(this.opId, this.entity, this.recordId, this.state);
  final String opId, entity, recordId;
  final SyncState state;
}

class AppState {
  const AppState({
    required this.today,
    required this.userName,
    required this.accounts,
    required this.txs,
    required this.goals,
    required this.budget,
    required this.debts,
    required this.queue,
    this.online = true,
  });
  final DateTime today;
  final String userName;
  final List<Account> accounts;
  final List<Tx> txs;
  final List<Goal> goals;
  final Budget budget;
  final List<Debt> debts;
  final List<SyncOp> queue;
  final bool online;

  DateTime get monthStart => DateTime(today.year, today.month, 1);
  DateTime get monthEnd => DateTime(today.year, today.month + 1, 1);

  int get realTotal => Ledger.total(accounts, txs);
  int balanceOf(Account a) => Ledger.balance(a, txs);
  ({int income, int expense}) get monthFlows => Ledger.flows(txs, monthStart, monthEnd);
  Map<String, int> get monthByCategory => Ledger.spentByCategory(txs, monthStart, monthEnd);
  int get savedInGoals => goals.fold(0, (s, g) => s + g.saved);

  /// Inputs of the purchase simulator, derived once from the ledger.
  Situation get situation {
    final window = today.add(const Duration(days: 30));
    var essentials = 0, debtDue = 0;
    for (final t in txs) {
      if (t.isConfirmed || t.kind != TxKind.expense || t.date.isAfter(window) || t.date.isBefore(today)) continue;
      // A debt installment is counted once, as debt, never also as an expense.
      if (t.debtId != null) {
        debtDue += t.amount;
      } else {
        essentials += t.amount;
      }
    }
    for (final d in debts) {
      final alreadyPlanned = txs.any((t) => t.debtId == d.id && !t.isConfirmed);
      if (!alreadyPlanned && !d.nextDue.isAfter(window)) debtDue += d.monthly;
    }
    var goalCommit = 0;
    for (final g in goals) {
      if (g.targetDate == null || g.reached) continue;
      final months = (g.targetDate!.difference(today).inDays ~/ 30).clamp(1, 600);
      goalCommit += g.missing ~/ months;
    }
    final f = Ledger.flows(txs, today.subtract(const Duration(days: 90)), today.add(const Duration(days: 1)));
    return Situation(
      liquidity: Ledger.total(accounts, txs, excludeProtected: true),
      upcomingEssentials: essentials,
      debtDue: debtDue,
      goalCommitments: goalCommit,
      monthlyCapacity: (f.income - f.expense) ~/ 3,
      safetyMargin: f.expense ~/ 30 * 7, // one week of average spending
    );
  }

  AppState copyWith({List<Tx>? txs, List<Goal>? goals, List<SyncOp>? queue, bool? online}) => AppState(
        today: today,
        userName: userName,
        accounts: accounts,
        txs: txs ?? this.txs,
        goals: goals ?? this.goals,
        budget: budget,
        debts: debts,
        queue: queue ?? this.queue,
        online: online ?? this.online,
      );
}

class Store extends Notifier<AppState> {
  static const _uuid = Uuid();

  @override
  AppState build() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    return AppState(
      today: today,
      userName: 'Awa',
      accounts: seed.accounts,
      txs: seed.seedTransactions(today),
      goals: seed.seedGoals(today),
      budget: seed.seedBudget,
      debts: seed.seedDebts(today),
      queue: const [],
    );
  }

  /// Creates an operation locally with a device UUID; it is queued for sync and never dropped silently.
  void addTx({
    required TxKind kind,
    required String accountId,
    required int amount,
    String? toAccountId,
    String? categoryId,
    String label = '',
    TxStatus status = TxStatus.confirmed,
  }) {
    final id = _uuid.v4();
    final tx = Tx(
      id: id,
      kind: kind,
      accountId: accountId,
      toAccountId: toAccountId,
      amount: amount,
      categoryId: kind == TxKind.transfer ? null : categoryId,
      label: label,
      status: status,
      date: DateTime.now(),
      sync: SyncState.pending,
    );
    state = state.copyWith(
      txs: [tx, ...state.txs],
      queue: [...state.queue, SyncOp(_uuid.v4(), 'transaction', id, SyncState.pending)],
    );
  }

  void confirmTx(String id) {
    state = state.copyWith(
      txs: [for (final t in state.txs) t.id == id ? t.copyWith(status: TxStatus.confirmed, sync: SyncState.pending, version: t.version + 1) : t],
      queue: [...state.queue, SyncOp(_uuid.v4(), 'transaction', id, SyncState.pending)],
    );
  }

  void contribute(String goalId, int amount) {
    state = state.copyWith(goals: [
      for (final g in state.goals) g.id == goalId ? g.withContribution(Contribution(amount, DateTime.now())) : g
    ]);
  }

  void setOnline(bool v) => state = state.copyWith(online: v);

  /// Opportunistic sync: marks queued ops as synced. Real transport goes through /api/v1/sync/push/.
  Future<void> syncNow() async {
    if (!state.online || state.queue.isEmpty) return;
    state = state.copyWith(queue: [for (final o in state.queue) SyncOp(o.opId, o.entity, o.recordId, SyncState.inFlight)]);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final ids = state.queue.map((o) => o.recordId).toSet();
    state = state.copyWith(
      queue: const [],
      txs: [for (final t in state.txs) ids.contains(t.id) ? t.copyWith(sync: SyncState.synced) : t],
    );
  }
}

final storeProvider = NotifierProvider<Store, AppState>(Store.new);
