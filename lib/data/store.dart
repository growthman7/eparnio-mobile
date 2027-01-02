import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/config.dart';
import '../core/theme/tokens.dart';
import '../domain/ledger.dart';
import '../domain/models.dart';
import '../domain/simulator.dart';
import 'api/api_client.dart';
import 'api/mappers.dart';
import 'api/token_store.dart';
import 'local/local_db.dart';
import 'seed.dart' as seed;

enum AppMode { demo, connected }

/// One operation in the offline queue (spec §9). Never dropped silently:
/// it leaves the queue only when the server confirmed it or the user chose to discard it.
class SyncOp {
  const SyncOp({
    required this.opId,
    required this.recordId,
    this.entity = 'transaction',
    this.action = 'upsert',
    this.state = SyncState.pending,
    this.baseVersion,
    this.error,
    this.server,
  });
  final String opId, recordId, entity, action;
  final SyncState state;
  final int? baseVersion; // server version the edit was based on; null = new record or "keep mine"
  final String? error;
  final Map<String, dynamic>? server; // server copy returned on conflict

  SyncOp copyWith({SyncState? state, String? error, Map<String, dynamic>? server, bool clearBase = false}) => SyncOp(
        opId: opId,
        recordId: recordId,
        entity: entity,
        action: action,
        state: state ?? this.state,
        baseVersion: clearBase ? null : baseVersion,
        error: error,
        server: server ?? this.server,
      );

  Map<String, dynamic> toMap() => {
        'op_id': opId,
        'record_id': recordId,
        'entity': entity,
        'action': action,
        'state': state.name,
        'base_version': baseVersion,
        'error': error,
        'server': server,
      };

  factory SyncOp.fromMap(Map<String, dynamic> m) => SyncOp(
        opId: m['op_id'] as String,
        recordId: m['record_id'] as String,
        entity: m['entity'] as String? ?? 'transaction',
        action: m['action'] as String? ?? 'upsert',
        state: SyncState.values.byName(m['state'] as String),
        baseVersion: m['base_version'] as int?,
        error: m['error'] as String?,
        server: (m['server'] as Map?)?.cast<String, dynamic>(),
      );
}

class AppState {
  const AppState({
    required this.today,
    required this.userId,
    required this.userName,
    required this.accounts,
    required this.txs,
    required this.goals,
    required this.budget,
    required this.debts,
    required this.queue,
    this.mode = AppMode.demo,
    this.online = true,
    this.syncing = false,
    this.syncMessage,
    this.split = (needs: 50, wants: 30, savings: 20),
  });
  final DateTime today;
  final String userId;
  final String userName;
  final List<Account> accounts;
  final List<Tx> txs;
  final List<Goal> goals;
  final Budget budget;
  final List<Debt> debts;
  final List<SyncOp> queue;
  final AppMode mode;
  final bool online, syncing;
  final String? syncMessage;

  /// Share of income given to needs, wants and savings, in % (sums to 100). Editable.
  final ({int needs, int wants, int savings}) split;

  /// [amount] split by [split]; savings gets the rounding remainder so the parts add up exactly.
  ({int needs, int wants, int savings}) allocate(int amount) => splitAmount(amount, split);

  List<Account> get savingsAccounts => activeAccounts.where((a) => a.type == AccountType.savings).toList();
  int get savingsBalance => savingsAccounts.fold(0, (s, a) => s + balanceOf(a));

  /// Net amount moved into savings accounts this month (deposits minus withdrawals).
  int get monthSaved {
    final ids = savingsAccounts.map((a) => a.id).toSet();
    var net = 0;
    for (final t in txs) {
      if (t.kind != TxKind.transfer || !t.isConfirmed || t.date.isBefore(monthStart)) continue;
      if (ids.contains(t.toAccountId)) net += t.amount;
      if (ids.contains(t.accountId)) net -= t.amount;
    }
    return net;
  }

  DateTime get monthStart => DateTime(today.year, today.month, 1);
  DateTime get monthEnd => DateTime(today.year, today.month + 1, 1);

  List<Account> get activeAccounts => accounts.where((a) => !a.archived).toList();
  String accountName(String id) => accounts.where((a) => a.id == id).firstOrNull?.name ?? 'Compte';
  List<SyncOp> get needsDecision => queue.where((o) => o.state == SyncState.conflict || o.state == SyncState.error).toList();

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

  AppState copyWith({
    String? userName,
    List<Account>? accounts,
    List<Tx>? txs,
    List<Goal>? goals,
    Budget? budget,
    List<Debt>? debts,
    List<SyncOp>? queue,
    AppMode? mode,
    bool? online,
    bool? syncing,
    String? syncMessage,
    bool clearMessage = false,
    ({int needs, int wants, int savings})? split,
  }) =>
      AppState(
        today: today,
        userId: userId,
        userName: userName ?? this.userName,
        accounts: accounts ?? this.accounts,
        txs: txs ?? this.txs,
        goals: goals ?? this.goals,
        budget: budget ?? this.budget,
        debts: debts ?? this.debts,
        queue: queue ?? this.queue,
        mode: mode ?? this.mode,
        online: online ?? this.online,
        syncing: syncing ?? this.syncing,
        syncMessage: clearMessage ? null : (syncMessage ?? this.syncMessage),
        split: split ?? this.split,
      );
}

final tokenStoreProvider = Provider((_) => TokenStore());
final apiProvider = Provider((ref) => ApiClient(ref.read(tokenStoreProvider)));

class Store extends Notifier<AppState> {
  static const _uuid = Uuid();
  LocalDb? _db;
  CategoryMap? _cats;
  final _ready = Completer<void>();

  /// Planning records (goals, contributions, budgets, debts, accounts) as API-shaped JSON tagged with `entity`.
  /// They are the source of truth in connected mode; the state lists are derived from them.
  final _docs = <String, Map<String, dynamic>>{};

  ApiClient get _api => ref.read(apiProvider);
  Future<void> get ready => _ready.future;

  @override
  AppState build() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    Future.microtask(_init);
    return _demoState(today);
  }

  AppState _demoState(DateTime today) => AppState(
        today: today,
        userId: 'demo_user',
        userName: 'Awa',
        accounts: seed.accounts,
        txs: seed.seedTransactions(today),
        goals: seed.seedGoals(today),
        budget: seed.seedBudget,
        debts: seed.seedDebts(today),
        queue: const [],
      );

  static const _noBudget = Budget(id: 'month', name: 'Budget du mois', amount: 0, limits: {});

  AppState _emptyConnected(String name) => AppState(
        today: state.today,
        userId: state.userId,
        userName: name,
        accounts: const [],
        txs: const [],
        goals: const [],
        budget: _noBudget,
        debts: const [],
        queue: const [],
        mode: AppMode.connected,
      );

  Future<void> _init() async {
    try {
      _db = await LocalDb.open();
      if (AppConfig.apiEnabled) await ref.read(tokenStoreProvider).load();
      final connected = AppConfig.apiEnabled && ref.read(tokenStoreProvider).hasSession;
      final queue = [for (final m in await _db!.all('sync_queue')) SyncOp.fromMap(m)];
      final local = [for (final m in await _db!.all('transactions')) Tx.fromMap(m)];
      if (connected) {
        final accs = [for (final m in await _db!.all('accounts')) accountFromJson(m)];
        for (final d in await _db!.all('planning')) {
          _docs[d['id'] as String] = d;
        }
        state = _emptyConnected(await _db!.meta('user_name') ?? '').copyWith(accounts: accs, txs: _sorted(local), queue: queue);
        _applyPlanning();
        unawaited(syncNow());
        if (state.userName.isEmpty) unawaited(_refreshName());
      } else {
        // Demo: the sample data plus anything the user created on this device.
        state = state.copyWith(txs: _sorted([...local, ...state.txs]), queue: queue);
      }
      if (await _db!.meta('split') case final sp?) {
        final p = sp.split(',').map(int.parse).toList();
        state = state.copyWith(split: (needs: p[0], wants: p[1], savings: p[2]));
      }
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  List<Tx> _sorted(List<Tx> l) => l..sort((a, b) => b.date.compareTo(a.date));

  Future<void> _saveTx(Tx t) async => _db?.put('transactions', t.id, t.toMap());
  Future<void> _saveOp(SyncOp o) async => _db?.put('sync_queue', o.opId, o.toMap());

  // --- Session ----------------------------------------------------------------
  Future<void> login({required String email, required String password}) async {
    await _api.login(email: email, password: password);
    await _startSession();
  }

  Future<void> register({required String email, required String password, required String name}) async {
    await _api.register(email: email, password: password, fullName: name);
    await _startSession();
  }

  /// Web keeps the local database in memory only: fetch the name again after a reload.
  Future<void> _refreshName() async {
    try {
      final p = await _api.profile();
      final name = (p['full_name'] as String? ?? '').split(' ').first;
      await _db?.setMeta('user_name', name);
      state = state.copyWith(userName: name);
    } catch (_) {/* offline: keep the placeholder */}
  }

  Future<void> _startSession() async {
    await ready;
    for (final t in tables) {
      await _db?.clear(t);
    }
    await _db?.setMeta('last_pull', null);
    _docs.clear();
    final p = await _api.profile();
    final name = (p['full_name'] as String? ?? '').split(' ').first;
    await _db?.setMeta('user_name', name);
    state = _emptyConnected(name);
    await syncNow();
  }

  Future<void> logout() async {
    await _api.logout();
    for (final t in tables) {
      await _db?.clear(t);
    }
    _cats = null;
    _docs.clear();
    state = _demoState(state.today);
  }

  // --- Writes (local first) -----------------------------------------------------
  /// Creates an operation locally with a device UUID; it is queued for sync and never dropped silently.
  void addTx({
    required TxKind kind,
    required String accountId,
    required int amount,
    DateTime? date,
    String? toAccountId,
    String? categoryId,
    String label = '',
    TxStatus status = TxStatus.confirmed,
    String? debtId,

  }) {
    final tx = Tx(
      id: _uuid.v4(),
      kind: kind,
      accountId: accountId,
      toAccountId: toAccountId,
      amount: amount,
      categoryId: kind == TxKind.transfer ? null : categoryId,
      label: label,
      status: status,
      date: date ?? DateTime.now(),
      debtId: debtId,
      sync: SyncState.pending,
    );
    final op = SyncOp(opId: _uuid.v4(), recordId: tx.id);
    state = state.copyWith(txs: [tx, ...state.txs], queue: [...state.queue, op]);
    unawaited(_saveTx(tx));
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  void confirmTx(String id) {
    final old = state.txs.firstWhere((t) => t.id == id);
    final tx = old.copyWith(status: TxStatus.confirmed, sync: SyncState.pending, version: old.version + 1);
    final op = SyncOp(opId: _uuid.v4(), recordId: id, baseVersion: old.sync == SyncState.synced ? old.version : null);
    state = state.copyWith(txs: [for (final t in state.txs) t.id == id ? tx : t], queue: [...state.queue, op]);
    unawaited(_saveTx(tx));
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  /// Rewrites an operation (kind, amount, account, category, label, planned or not); date and debt link are kept.
  void updateTx(String id, {required TxKind kind, required String accountId, String? toAccountId, required int amount,
      String? categoryId, String label = '', DateTime? date, required TxStatus status}) {
    final old = state.txs.firstWhere((t) => t.id == id);
    final tx = Tx(
      id: id, kind: kind, accountId: accountId, toAccountId: toAccountId, amount: amount, fee: old.fee,
      categoryId: categoryId, label: label, status: status, date: date ?? old.date, debtId: old.debtId,
      sync: SyncState.pending, version: old.version + 1,
    );
    final op = SyncOp(opId: _uuid.v4(), recordId: id, baseVersion: old.sync == SyncState.synced ? old.version : null);
    state = state.copyWith(txs: [for (final t in state.txs) t.id == id ? tx : t], queue: [...state.queue, op]);
    unawaited(_saveTx(tx));
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  /// Removes an operation here at once; the server marks it deleted (balances recomputed there too).
  void deleteTx(String id) {
    final old = state.txs.firstWhere((t) => t.id == id);
    final dropped = state.queue.where((o) => o.recordId == id).toList();
    for (final o in dropped) {
      unawaited(_db?.remove('sync_queue', o.opId));
    }
    final op = SyncOp(opId: _uuid.v4(), recordId: id, action: 'delete',
        baseVersion: old.sync == SyncState.synced ? old.version : null);
    state = state.copyWith(
      txs: state.txs.where((t) => t.id != id).toList(),
      queue: [...state.queue.where((o) => o.recordId != id), op],
    );
    unawaited(_db?.remove('transactions', id));
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  /// --- Accounts ---------------------------------------------------------------
  void deleteAccount(String id) {
    final dropped = state.queue.where((o) => o.recordId == id).toList();
    for (final o in dropped) {
      unawaited(_db?.remove('sync_queue', o.opId));
    }
    final op = SyncOp(opId: _uuid.v4(), recordId: id, entity: 'account', action: 'delete');
    _docs.remove(id);
    state = state.copyWith(
      accounts: state.accounts.where((x) => x.id != id).toList(),
      queue: [...state.queue.where((o) => o.recordId != id), op],
    );
    unawaited(_db?.remove('accounts', id));
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  Future<String?> createAccount({required String name, required AccountType type, required int initial, bool protectedReserve = false}) async {
    if (state.mode == AppMode.demo) {
      final a = Account(id: _uuid.v4(), name: name, type: type, initialBalance: initial, protectedReserve: protectedReserve, color: Tone.amber);
      state = state.copyWith(accounts: [...state.accounts, a]);
      return null;
    }
    try {
      final j = await _api.createAccount({
        'id': _uuid.v4(),
        'name': name,
        'type': accountTypeKey(type),
        'initial_balance': initial,
        'is_protected_reserve': protectedReserve,
      });
      await _db?.put('accounts', j['id'] as String, j);
      state = state.copyWith(accounts: [...state.accounts, accountFromJson(j)]);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  void contribute(String goalId, int amount) {
    if (state.mode == AppMode.connected) {
      _queuePlanning('contribution', {
        'id': _uuid.v4(),
        'goal': goalId,
        'amount': amount,
        'contributed_on': day(DateTime.now()),
        'note': '',
      });
      return;
    }
    state = state.copyWith(goals: [
      for (final g in state.goals) g.id == goalId ? g.withContribution(Contribution(amount, DateTime.now())) : g
    ]);
  }

  void createGoal({
    required String name,
    required String iconKey,
    required int target,
    DateTime? targetDate,
    int priority = 2,
    bool emergency = false,
  }) {
    final id = _uuid.v4();
    if (state.mode == AppMode.demo) {
      final (icon, color) = goalIcons[iconKey]!;
      final g = Goal(id: id, name: name, icon: icon, color: color, target: target, targetDate: targetDate,
          priority: priority, emergency: emergency);
      state = state.copyWith(goals: [...state.goals, g]);
      return;
    }
    _queuePlanning('goal', {
      'id': id,
      'name': name,
      'icon': iconKey,
      'target_amount': target,
      'target_date': targetDate == null ? null : day(targetDate),
      'priority': priority,
      'status': 'active',
      'is_emergency_fund': emergency,
    });
  }

  /// The monthly budget: total and caps per category (local category slugs).
  void saveBudget({required int amount, required Map<String, int> limits, int alertPct = 80}) {
    final old = state.budget;
    final id = old.id == 'month' && state.mode == AppMode.connected ? _uuid.v4() : old.id;
    final b = Budget(id: id, name: old.name, amount: amount, limits: limits, alertPct: alertPct);
    if (state.mode == AppMode.demo) {
      state = state.copyWith(budget: b);
      return;
    }
    _queuePlanning('budget', _budgetDoc(b));
  }

  void createDebt({required String creditor, required int principal, required int monthly, required int ratePermille,
      required DateTime nextDue}) {
    final id = _uuid.v4();
    if (state.mode == AppMode.demo) {
      final d = Debt(id: id, creditor: creditor, principal: principal, monthly: monthly, ratePermille: ratePermille,
          nextDue: nextDue);
      state = state.copyWith(debts: [...state.debts, d]);
      return;
    }
    _queuePlanning('debt', {
      'id': id,
      'creditor': creditor,
      'principal': principal,
      'annual_rate': ratePercent(ratePermille),
      'start_date': day(DateTime.now()),
      'monthly_installment': monthly,
      'next_due_date': day(nextDue),
    });
  }

  /// Edits a goal. Its contributions are untouched (they are an immutable history).
  void updateGoal(String id, {required String name, required String iconKey, required int target, DateTime? targetDate,
      required int priority, required bool emergency}) {
    if (state.mode == AppMode.demo) {
      final (icon, color) = goalIcons[iconKey]!;
      state = state.copyWith(goals: [
        for (final g in state.goals)
          g.id == id
              ? Goal(id: id, name: name, icon: icon, color: color, target: target, targetDate: targetDate,
                  priority: priority, emergency: emergency, contributions: g.contributions)
              : g
      ]);
      return;
    }
    _queuePlanning('goal', {
      ..._docs[id]!,
      'name': name,
      'icon': iconKey,
      'target_amount': target,
      'target_date': targetDate == null ? null : day(targetDate),
      'priority': priority,
      'is_emergency_fund': emergency,
    });
  }

  /// Archived goals leave the list; contributions stay on the server for the history.
  void archiveGoal(String id) {
    if (state.mode == AppMode.demo) {
      state = state.copyWith(goals: state.goals.where((g) => g.id != id).toList());
      return;
    }
    _queuePlanning('goal', {..._docs[id]!, 'status': 'archived'});
  }

  /// Deletes a goal and its contributions for good (server included).
  void deleteGoal(String id) {
    if (state.mode == AppMode.demo) {
      state = state.copyWith(goals: state.goals.where((g) => g.id != id).toList());
      return;
    }
    final gone = {id, ..._docs.values.where((d) => d['goal'] == id).map((d) => d['id'] as String)};
    final dropped = state.queue.where((o) => gone.contains(o.recordId)).toList();
    for (final r in gone) {
      _docs.remove(r);
      unawaited(_db?.remove('planning', r));
    }
    for (final o in dropped) {
      unawaited(_db?.remove('sync_queue', o.opId));
    }
    // shortcut: other devices keep the goal until they log in again (pull has no tombstones); add them if multi-device matters.
    final op = SyncOp(opId: _uuid.v4(), recordId: id, entity: 'goal', action: 'delete');
    state = state.copyWith(queue: [...state.queue.where((o) => !gone.contains(o.recordId)), op]);
    _applyPlanning();
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  void updateDebt(String id, {required String creditor, required int principal, required int monthly,
      required int ratePermille, required DateTime nextDue}) {
    if (state.mode == AppMode.demo) {
      state = state.copyWith(debts: [
        for (final d in state.debts)
          d.id == id
              ? Debt(id: id, creditor: creditor, principal: principal, monthly: monthly, ratePermille: ratePermille,
                  nextDue: nextDue)
              : d
      ]);
      return;
    }
    _queuePlanning('debt', {
      ..._docs[id]!,
      'creditor': creditor,
      'principal': principal,
      'monthly_installment': monthly,
      'annual_rate': ratePercent(ratePermille),
      'next_due_date': day(nextDue),
    });
  }

  void deleteDebt(String id) {
    if (state.mode == AppMode.demo) {
      state = state.copyWith(debts: state.debts.where((d) => d.id != id).toList());
      return;
    }
    final dropped = state.queue.where((o) => o.recordId == id).toList();
    for (final o in dropped) {
      unawaited(_db?.remove('sync_queue', o.opId));
    }
    _docs.remove(id);
    unawaited(_db?.remove('planning', id));
    final op = SyncOp(opId: _uuid.v4(), recordId: id, entity: 'debt', action: 'delete');
    state = state.copyWith(queue: [...state.queue.where((o) => o.recordId != id), op]);
    _applyPlanning();
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  /// Repaid or abandoned: hidden, kept on the server with its repayments.
  void archiveDebt(String id) {
    if (state.mode == AppMode.demo) {
      state = state.copyWith(debts: state.debts.where((d) => d.id != id).toList());
      return;
    }
    _queuePlanning('debt', {..._docs[id]!, 'archived': true});
  }

  ///Profile procedure
  void updateUserName(String userId, String name) {
    if (state.mode == AppMode.demo) {
      state = state.copyWith(userName: name);
      return;
    }
    _queuePlanning('profile', {'full_name': name, 'user_id': userId});
    
  }

  /// One repayment = one expense linked to the debt (counted once), then the next due date moves on a month.
  void repayDebt(Debt d, {required String accountId, required int amount}) {
    addTx(kind: TxKind.expense, accountId: accountId, amount: amount, label: 'Remboursement ${d.creditor}', debtId: d.id);
    final next = DateTime(d.nextDue.year, d.nextDue.month + 1, d.nextDue.day);
    updateDebt(d.id, creditor: d.creditor, principal: d.principal, monthly: d.monthly, ratePermille: d.ratePermille,
        nextDue: next);
  }

  /// Key of a goal's pictogram, to prefill the edit form.
  String goalIconKey(Goal g) =>
      _docs[g.id]?['icon'] as String? ??
      goalIcons.entries.where((e) => e.value.$1 == g.icon).firstOrNull?.key ??
      (g.emergency ? 'emergency' : 'savings');

  // Budget docs keep the caps by local slug (`_limits`) so they render offline, before categories load.
  Map<String, dynamic> _budgetDoc(Budget b) => {
        'entity': 'budget',
        'id': b.id,
        'name': b.name,
        'amount': b.amount,
        'alert_threshold_pct': b.alertPct,
        '_limits': b.limits,
      };

  Budget _budgetFromDoc(Map<String, dynamic> d) => Budget(
        id: d['id'] as String,
        name: d['name'] as String,
        amount: (d['amount'] as num).toInt(),
        alertPct: (d['alert_threshold_pct'] as num?)?.toInt() ?? 80,
        limits: {for (final e in (d['_limits'] as Map).entries) e.key as String: (e.value as num).toInt()},
      );

  /// Local first: keep the record, queue it, show it, then try to send it.
  void _queuePlanning(String entity, Map<String, dynamic> doc) {
    final d = {...doc, 'entity': entity};
    final op = SyncOp(opId: _uuid.v4(), recordId: d['id'] as String, entity: entity);
    _docs[op.recordId] = d;
    state = state.copyWith(queue: [...state.queue, op]);
    _applyPlanning();
    unawaited(_db?.put('planning', op.recordId, d));
    unawaited(_saveOp(op).then((_) => syncNow()));
  }

  Future<void> _putDoc(Map<String, dynamic> d) async {
    _docs[d['id'] as String] = d;
    await _db?.put('planning', d['id'] as String, d);
  }

  /// Stores a server goal; its contributions become separate records (pending local ones are kept).
  Future<void> _storeGoal(Map<String, dynamic> j) async {
    final contributions = (j['contributions'] as List? ?? const []).cast<Map<String, dynamic>>();
    final goal = {...j}..remove('contributions');
    await _putDoc({...goal, 'entity': 'goal'});
    final serverIds = contributions.map((c) => c['id']).toSet();
    final pending = state.queue.map((o) => o.recordId).toSet();
    final stale = _docs.values
        .where((d) => d['entity'] == 'contribution' && d['goal'] == j['id'])
        .where((d) => !serverIds.contains(d['id']) && !pending.contains(d['id']))
        .map((d) => d['id'] as String)
        .toList();
    for (final id in stale) {
      _docs.remove(id);
      await _db?.remove('planning', id);
    }
    for (final c in contributions) {
      await _putDoc({...c, 'goal': j['id'], 'entity': 'contribution'});
    }
  }

  Future<void> _storeServer(String entity, Map<String, dynamic> j, CategoryMap cats) async => switch (entity) {
        'goal' || 'contribution' => _storeGoal(j),
        'budget' => _putDoc(_budgetDoc(budgetFromJson(j, cats))),
        _ => _putDoc({...j, 'entity': entity}),
      };

  /// Rebuilds goals, budget and debts from the planning records.
  void _applyPlanning() {
    if (state.mode != AppMode.connected) return;
    List<Map<String, dynamic>> of(String e) => _docs.values.where((d) => d['entity'] == e).toList();
    final contributions = of('contribution');
    final budgets = of('budget');
    state = state.copyWith(
      goals: [
        for (final g in of('goal'))
          if (g['status'] != 'archived')
            goalFromJson(g, contributions.where((c) => c['goal'] == g['id']).toList())
      ],
      budget: budgets.isEmpty ? _noBudget : _budgetFromDoc(budgets.last),
      debts: [for (final d in of('debt')) if (d['archived'] != true) debtFromJson(d)],
    );
  }

  /// Payload sent for one queued operation, built from the current local record.
  Map<String, dynamic>? _payload(SyncOp o, CategoryMap cats) {
    if (o.action == 'delete') return {'id': o.recordId};
    if (o.entity == 'transaction') {
      final t = state.txs.where((x) => x.id == o.recordId).firstOrNull;
      return t == null ? null : txToJson(t, cats);
    }
    final d = _docs[o.recordId];
    if (d == null) return null;
    if (o.entity == 'budget') return budgetToJson(_budgetFromDoc(d), cats, state.today);
    return {...d}..remove('entity');
  }

  // shortcut: the split is kept on this device only; sync it with the profile if users switch phones.
  void setSplit(int needs, int wants, int savings) {
    state = state.copyWith(split: (needs: needs, wants: wants, savings: savings));
    unawaited(_db?.setMeta('split', '$needs,$wants,$savings'));
  }

  /// Puts money aside (deposit) or takes it back (withdraw): a move between [accountId] and the
  /// savings account, created on first use. Returns an error message, or null.
  Future<String?> moveSavings({required int amount, required String accountId, required bool deposit}) async {
    if (state.savingsAccounts.isEmpty) {
      final err = await createAccount(name: 'Épargne', type: AccountType.savings, initial: 0);
      if (err != null) return err;
    }
    final saving = state.savingsAccounts.first.id;
    addTx(
      kind: TxKind.transfer,
      accountId: deposit ? accountId : saving,
      toAccountId: deposit ? saving : accountId,
      amount: amount,
      label: deposit ? 'Mise de côté' : "Retrait d'épargne",
    );
    return null;
  }

  void setOnline(bool v) {
    state = state.copyWith(online: v);
    if (v) unawaited(syncNow());
  }

  // --- Conflicts -----------------------------------------------------------------
  /// keepMine: resend the local version over the server one. Otherwise adopt the server copy.
  Future<void> resolve(String opId, {required bool keepMine}) async {
    final op = state.queue.firstWhere((o) => o.opId == opId);
    if (keepMine) {
      final again = op.copyWith(state: SyncState.pending, clearBase: true);
      await _saveOp(again);
      state = state.copyWith(queue: [for (final o in state.queue) o.opId == opId ? again : o]);
      await syncNow();
      return;
    }
    await _db?.remove('sync_queue', opId);
    if (op.entity != 'transaction') {
      // Drop the refused local record; the next full pull restores the server's copy, if any.
      _docs.remove(op.recordId);
      await _db?.remove('planning', op.recordId);
      await _db?.setMeta('last_pull', null);
      state = state.copyWith(queue: state.queue.where((o) => o.opId != opId).toList());
      _applyPlanning();
      unawaited(syncNow());
      return;
    }
    var txs = state.txs;
    if (op.server != null && _cats != null) {
      final serverTx = txFromJson(op.server!, _cats!);
      await _saveTx(serverTx);
      txs = _sorted([serverTx, ...txs.where((t) => t.id != serverTx.id)]); // also restores a refused delete
    } else {
      await _db?.remove('transactions', op.recordId);
      txs = txs.where((t) => t.id != op.recordId).toList();
    }
    state = state.copyWith(txs: txs, queue: state.queue.where((o) => o.opId != opId).toList());
  }

  // --- Sync ----------------------------------------------------------------------
  bool _running = false;

  /// Opportunistic sync: at launch, on resume, after each write, and on demand.
  /// Push the queue to POST /sync/push/, then pull server changes since the last pull.
  Future<void> syncNow() async {
    if (_running || !state.online) return;
    _running = true;
    state = state.copyWith(syncing: true, clearMessage: true);
    try {
      if (state.mode == AppMode.demo) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        for (final o in state.queue) {
          await _db?.remove('sync_queue', o.opId);
        }
        final ids = state.queue.map((o) => o.recordId).toSet();
        final txs = [for (final t in state.txs) ids.contains(t.id) ? t.copyWith(sync: SyncState.synced) : t];
        for (final t in txs.where((t) => ids.contains(t.id))) {
          await _saveTx(t);
        }
        state = state.copyWith(queue: const [], txs: txs);
        return;
      }
      await _syncConnected();
    } on ApiException catch (e) {
      state = state.copyWith(syncMessage: e.message);
    } finally {
      _running = false;
      state = state.copyWith(syncing: false);
    }
  }

  Future<void> _syncConnected() async {
    _cats ??= CategoryMap(await _api.list('/categories/'));
    final cats = _cats!;

    // 1. Push.
    final toSend = state.queue.where((o) => o.state != SyncState.conflict).toList();
    if (toSend.isNotEmpty) {
      final ops = [
        for (final o in toSend)
          if (_payload(o, cats) case final payload?)
            {
              'op_id': o.opId,
              'entity': o.entity,
              'action': o.action,
              'base_version': o.baseVersion,
              'payload': payload,
            }
      ];
      final res = await _api.push(ops);
      final results = {for (final r in res['results'] as List) r['op_id'] as String: r as Map<String, dynamic>};
      var queue = state.queue;
      var txs = state.txs;
      for (final o in toSend) {
        final r = results[o.opId];
        if (r == null) continue;
        switch (r['status']) {
          case 'synced':
            await _db?.remove('sync_queue', o.opId);
            queue = queue.where((q) => q.opId != o.opId).toList();
            final server = r['server'] as Map<String, dynamic>?;
            if (server != null && o.entity != 'transaction') {
              await _storeServer(o.entity, server, cats);
            } else if (server != null) {
              final t = txFromJson(server, cats);
              final local = txs.firstWhere((x) => x.id == t.id);
              final merged = Tx(
                id: t.id, kind: t.kind, status: t.status, accountId: t.accountId, toAccountId: t.toAccountId,
                amount: t.amount, fee: t.fee, categoryId: t.categoryId ?? local.categoryId, label: t.label,
                date: local.date, debtId: t.debtId, version: t.version, sync: SyncState.synced, // keep local time of day
              );
              await _saveTx(merged);
              txs = [for (final x in txs) x.id == t.id ? merged : x];
            }
          case 'conflict':
            final c = o.copyWith(state: SyncState.conflict, error: 'Modifiée sur un autre appareil', server: r['server'] as Map<String, dynamic>?);
            await _saveOp(c);
            queue = [for (final q in queue) q.opId == o.opId ? c : q];
            txs = [for (final x in txs) x.id == o.recordId ? x.copyWith(sync: SyncState.conflict) : x];
          default:
            final err = r['errors'];
            final msg = err is Map ? err.values.expand((v) => v is List ? v : [v]).join(' ') : '$err';
            final e = o.copyWith(state: SyncState.error, error: msg);
            await _saveOp(e);
            queue = [for (final q in queue) q.opId == o.opId ? e : q];
            txs = [for (final x in txs) x.id == o.recordId ? x.copyWith(sync: SyncState.error) : x];
        }
      }
      state = state.copyWith(queue: queue, txs: txs);
      _applyPlanning();
    }

    // 2. Pull.
    final pulled = await _api.pull(await _db?.meta('last_pull'));
    final pendingIds = state.queue.map((o) => o.recordId).toSet();
    final accounts = {for (final a in state.accounts) a.id: a};
    for (final j in (pulled['accounts'] as List).cast<Map<String, dynamic>>()) {
      await _db?.put('accounts', j['id'] as String, j);
      accounts[j['id'] as String] = accountFromJson(j);
    }
    final txs = {for (final t in state.txs) t.id: t};
    for (final j in (pulled['transactions'] as List).cast<Map<String, dynamic>>()) {
      final id = j['id'] as String;
      if (pendingIds.contains(id)) continue; // local edit not yet accepted: never overwrite silently
      if (j['deleted'] == true) {
        txs.remove(id);
        await _db?.remove('transactions', id);
        continue;
      }
      final t = txFromJson(j, cats);
      txs[id] = t;
      await _saveTx(t);
    }
    for (final (entity, key) in [('goal', 'goals'), ('budget', 'budgets'), ('debt', 'debts')]) {
      for (final j in (pulled[key] as List? ?? const []).cast<Map<String, dynamic>>()) {
        if (pendingIds.contains(j['id'])) continue;
        await _storeServer(entity, j, cats);
      }
    }
    _applyPlanning();
    await _db?.setMeta('last_pull', pulled['server_time'] as String);
    state = state.copyWith(accounts: accounts.values.toList(), txs: _sorted(txs.values.toList()));
  }
}

final storeProvider = NotifierProvider<Store, AppState>(Store.new);

/// Small helper so widgets can show the sync state with one colour.
Color syncColor(AppState s) => s.needsDecision.isNotEmpty
    ? Tone.warn
    : (s.queue.isEmpty ? Tone.lime : Tone.sky);
