import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/theme/tokens.dart';
import '../../data/api/mappers.dart' show goalIcons;
import '../../data/seed.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';

/// Creation forms for goals, the monthly budget and debts. Saved locally first,
/// then queued for sync like operations.

const freePlanActiveGoals = 3;

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => child,
    );

Future<void> showNewGoal(BuildContext context) => _sheet(context, const _GoalSheet());
Future<void> showEditGoal(BuildContext context, Goal g) => _sheet(context, _GoalSheet(goal: g));
Future<void> showEditBudget(BuildContext context) => _sheet(context, const _BudgetSheet());
Future<void> showNewDebt(BuildContext context) => _sheet(context, const _DebtSheet());
Future<void> showEditDebt(BuildContext context, Debt d) => _sheet(context, _DebtSheet(debt: d));
Future<void> showRepayDebt(BuildContext context, Debt d) => _sheet(context, _RepaySheet(debt: d));

/// Short list of actions on a goal or a debt.
Future<void> showActions(BuildContext context, String title, List<(IconData, String, VoidCallback, bool)> actions) =>
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.md),
            child: Text(title, style: tt(context).titleLarge),
          ),
          for (final (icon, label, onTap, danger) in actions)
            ListTile(
              leading: Icon(icon, color: danger ? Tone.danger : Tone.text),
              title: Text(label, style: tt(context).titleMedium!.copyWith(color: danger ? Tone.danger : null)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.tile)),
              onTap: () {
                Navigator.pop(c);
                onTap();
              },
            ),
        ]),
      ),
    );

/// Archiving is reversible on the server but leaves the app's lists: ask first.
Future<bool> confirmArchive(BuildContext context, {required String title, required String body, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    ) ==
    true;

/// Sheet frame shared by the three forms: title, fields, error, primary action.
class _Form extends StatelessWidget {
  const _Form({required this.title, required this.children, required this.action, required this.onSave, this.error});
  final String title, action;
  final List<Widget> children;
  final VoidCallback onSave;
  final String? error;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xxl + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: tt(context).titleLarge),
            const SizedBox(height: Space.lg),
            ...children,
            if (error != null) ...[
              const SizedBox(height: Space.sm),
              Text(error!, style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(onPressed: onSave, child: Text(action)),
          ]),
        ),
      );
}

class _Chips<T> extends StatelessWidget {
  const _Chips({required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
        for (final (v, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: v == value,
            onSelected: (_) => onChanged(v),
            showCheckmark: false,
            backgroundColor: Tone.surfaceHigh,
            selectedColor: Tone.lime,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            labelStyle: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: v == value ? Tone.onLime : Tone.text),
          ),
      ]);
}

Widget _label(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
      child: Text(text, style: tt(context).labelMedium),
    );

// --- Goal ------------------------------------------------------------------------

class _GoalSheet extends ConsumerStatefulWidget {
  const _GoalSheet({this.goal});
  final Goal? goal;
  @override
  ConsumerState<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends ConsumerState<_GoalSheet> {
  final _name = TextEditingController();
  final _target = TextEditingController();
  String _icon = 'savings';
  int? _months = 12; // null = no deadline
  int _priority = 2;
  bool _emergency = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final g = widget.goal;
    if (g == null) return;
    final today = ref.read(storeProvider).today;
    _name.text = g.name;
    _target.text = '${g.target}';
    _icon = ref.read(storeProvider.notifier).goalIconKey(g);
    if (_icon == 'emergency') _icon = 'savings';
    _priority = g.priority;
    _emergency = g.emergency;
    // Closest deadline option; an existing date further away than 2 years stays "2 ans".
    _months = g.targetDate == null
        ? null
        : const [3, 6, 12, 24].firstWhere(
            (m) => !DateTime(today.year, today.month + m, 1).isBefore(g.targetDate!),
            orElse: () => 24,
          );
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  void _save() {
    final s = ref.read(storeProvider);
    final target = parseAmount(_target.text) ?? 0;
    final error = _name.text.trim().isEmpty
        ? 'Donnez un nom à l\'objectif.'
        : target <= 0
            ? 'Indiquez le montant à atteindre.'
            : widget.goal == null && s.goals.where((g) => !g.reached).length >= freePlanActiveGoals
                ? 'L\'offre gratuite permet trois objectifs actifs. Terminez-en un ou passez à Premium.'
                : null;
    if (error != null) return setState(() => _error = error);
    final now = s.today;
    final n = ref.read(storeProvider.notifier);
    final date = _months == null ? null : DateTime(now.year, now.month + _months!, 1);
    final icon = _emergency ? 'emergency' : _icon;
    if (widget.goal case final g?) {
      n.updateGoal(g.id, name: _name.text.trim(), iconKey: icon, target: target, targetDate: date,
          priority: _priority, emergency: _emergency);
    } else {
      n.createGoal(name: _name.text.trim(), iconKey: icon, target: target, targetDate: date,
          priority: _priority, emergency: _emergency);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => _Form(
        title: widget.goal == null ? 'Nouvel objectif' : 'Modifier l\'objectif',
        action: widget.goal == null ? 'Créer l\'objectif' : 'Enregistrer',
        onSave: _save,
        error: _error,
        children: [
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
            for (final MapEntry(key: k, value: (icon, color)) in goalIcons.entries)
              if (k != 'emergency')
                Semantics(
                  button: true,
                  selected: _icon == k,
                  child: GestureDetector(
                    onTap: () => setState(() => _icon = k),
                    child: AnimatedContainer(
                      duration: Motion.fast,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: _icon == k ? Tone.lime : Colors.transparent, width: 2),
                      ),
                      child: IconBubble(icon, color: color, size: 44),
                    ),
                  ),
                ),
          ]),
          const SizedBox(height: Space.lg),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom (ex. Moto, Loyer d\'avance)')),
          const SizedBox(height: Space.md),
          TextField(
            controller: _target,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Montant à atteindre', suffixText: 'FCFA'),
          ),
          _label(context, 'Échéance'),
          _Chips<int?>(
            options: const [(3, '3 mois'), (6, '6 mois'), (12, '1 an'), (24, '2 ans'), (null, 'Sans date')],
            value: _months,
            onChanged: (v) => setState(() => _months = v),
          ),
          _label(context, 'Priorité'),
          _Chips<int>(
            options: const [(1, 'Haute'), (2, 'Normale'), (3, 'Basse')],
            value: _priority,
            onChanged: (v) => setState(() => _priority = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _emergency,
            onChanged: (v) => setState(() => _emergency = v),
            activeThumbColor: Tone.onLime,
            activeTrackColor: Tone.lime,
            title: Text('Fonds d\'urgence', style: tt(context).titleMedium),
            subtitle: Text('Servi en premier lors des répartitions.', style: tt(context).bodyMedium),
          ),
        ],
      );
}

// --- Monthly budget ----------------------------------------------------------------

class _BudgetSheet extends ConsumerStatefulWidget {
  const _BudgetSheet();
  @override
  ConsumerState<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<_BudgetSheet> {
  final _caps = <String, TextEditingController>{};
  late int _alert;
  String? _error;

  List<Category> get _expenseCats => categories.where((c) => c.kind == TxKind.expense).toList();

  @override
  void initState() {
    super.initState();
    final b = ref.read(storeProvider).budget;
    _alert = b.alertPct;
    for (final c in _expenseCats) {
      final v = b.limits[c.id];
      _caps[c.id] = TextEditingController(text: v == null ? '' : '$v')..addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _caps.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, int> get _limits => {
        for (final e in _caps.entries)
          if ((parseAmount(e.value.text) ?? 0) > 0) e.key: parseAmount(e.value.text)!
      };

  void _save() {
    final limits = _limits;
    if (limits.isEmpty) return setState(() => _error = 'Fixez au moins un plafond.');
    ref.read(storeProvider.notifier).saveBudget(
          amount: limits.values.fold(0, (a, v) => a + v),
          limits: limits,
          alertPct: _alert,
        );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final total = _limits.values.fold(0, (a, v) => a + v);
    return _Form(
      title: 'Budget du mois',
      action: 'Enregistrer le budget',
      onSave: _save,
      error: _error,
      children: [
        Text('Total : ${fcfa(total)}', style: tt(context).titleMedium),
        Text('Laissez vide une catégorie sans plafond.', style: tt(context).bodyMedium),
        const SizedBox(height: Space.md),
        for (final c in _expenseCats)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Row(children: [
              IconBubble(c.icon, color: c.color, size: 40),
              const SizedBox(width: Space.md),
              Expanded(child: Text(c.name, style: tt(context).titleMedium)),
              SizedBox(
                width: 160,
                child: TextField(
                  controller: _caps[c.id],
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.end,
                  decoration: const InputDecoration(hintText: '0', suffixText: 'FCFA', isDense: true),
                ),
              ),
            ]),
          ),
        _label(context, 'M\'alerter à'),
        _Chips<int>(
          options: const [(70, '70 %'), (80, '80 %'), (90, '90 %')],
          value: _alert,
          onChanged: (v) => setState(() => _alert = v),
        ),
      ],
    );
  }
}

// --- Debt ----------------------------------------------------------------------------

class _DebtSheet extends ConsumerStatefulWidget {
  const _DebtSheet({this.debt});
  final Debt? debt;
  @override
  ConsumerState<_DebtSheet> createState() => _DebtSheetState();
}

class _DebtSheetState extends ConsumerState<_DebtSheet> {
  final _creditor = TextEditingController();
  final _principal = TextEditingController();
  final _monthly = TextEditingController();
  final _rate = TextEditingController();
  int? _dueInDays = 30; // null = keep the current due date (edit only)
  String? _error;

  @override
  void initState() {
    super.initState();
    final d = widget.debt;
    if (d == null) return;
    _creditor.text = d.creditor;
    _principal.text = '${d.principal}';
    _monthly.text = '${d.monthly}';
    _rate.text = d.ratePermille == 0 ? '' : '${d.ratePermille ~/ 10},${d.ratePermille % 10}';
    _dueInDays = null;
  }

  @override
  void dispose() {
    for (final c in [_creditor, _principal, _monthly, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  /// "9", "9,5" or "9.5" (%) -> per mille, integer.
  int? _ratePermille() {
    final t = _rate.text.trim().replaceAll(',', '.').replaceAll('%', '').trim();
    if (t.isEmpty) return 0;
    final v = double.tryParse(t);
    return v == null || v < 0 || v > 100 ? null : (v * 10).round();
  }

  void _save() {
    final principal = parseAmount(_principal.text) ?? 0;
    final monthly = parseAmount(_monthly.text) ?? 0;
    final rate = _ratePermille();
    final error = _creditor.text.trim().isEmpty
        ? 'Indiquez à qui vous devez cet argent.'
        : principal <= 0
            ? 'Indiquez le montant restant dû.'
            : rate == null
                ? 'Taux invalide : un nombre entre 0 et 100.'
                : monthly > principal
                    ? 'La mensualité dépasse le montant dû.'
                    : null;
    if (error != null) return setState(() => _error = error);
    final n = ref.read(storeProvider.notifier);
    final due = _dueInDays == null ? widget.debt!.nextDue : ref.read(storeProvider).today.add(Duration(days: _dueInDays!));
    if (widget.debt case final d?) {
      n.updateDebt(d.id, creditor: _creditor.text.trim(), principal: principal, monthly: monthly, ratePermille: rate!, nextDue: due);
    } else {
      n.createDebt(creditor: _creditor.text.trim(), principal: principal, monthly: monthly, ratePermille: rate!, nextDue: due);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => _Form(
        title: widget.debt == null ? 'Nouvelle dette' : 'Modifier la dette',
        action: widget.debt == null ? 'Ajouter la dette' : 'Enregistrer',
        onSave: _save,
        error: _error,
        children: [
          TextField(controller: _creditor, decoration: const InputDecoration(labelText: 'Créancier (ex. Coopec, Tonton Yao)')),
          const SizedBox(height: Space.md),
          TextField(
            controller: _principal,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: widget.debt == null ? 'Montant restant dû' : 'Montant emprunté', suffixText: 'FCFA'),
          ),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _monthly,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Mensualité', suffixText: 'FCFA'),
              ),
            ),
            const SizedBox(width: Space.md),
            SizedBox(
              width: 110,
              child: TextField(
                controller: _rate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Taux/an', suffixText: '%', hintText: '0'),
              ),
            ),
          ]),
          _label(context, 'Prochaine échéance'),
          _Chips<int?>(
            options: [
              if (widget.debt != null) (null, 'Le ${dayFmt.format(widget.debt!.nextDue)}'),
              (7, 'Dans 1 semaine'),
              (15, 'Dans 15 jours'),
              (30, 'Dans 1 mois'),
            ],
            value: _dueInDays,
            onChanged: (v) => setState(() => _dueInDays = v),
          ),
        ],
      );
}

// --- Repayment ---------------------------------------------------------------------

/// Amount already repaid on a debt: confirmed expenses linked to it, counted once.
int repaidOn(AppState s, String debtId) =>
    s.txs.where((t) => t.debtId == debtId && t.isConfirmed).fold(0, (a, t) => a + t.amount);

class _RepaySheet extends ConsumerStatefulWidget {
  const _RepaySheet({required this.debt});
  final Debt debt;
  @override
  ConsumerState<_RepaySheet> createState() => _RepaySheetState();
}

class _RepaySheetState extends ConsumerState<_RepaySheet> {
  final _amount = TextEditingController();
  late String _account;
  String? _error;

  int get _left => widget.debt.principal - repaidOn(ref.read(storeProvider), widget.debt.id);

  @override
  void initState() {
    super.initState();
    final s = ref.read(storeProvider);
    final accs = s.activeAccounts;
    _account = accs.isNotEmpty ? accs.first.id : '';
    final m = widget.debt.monthly;
    _amount.text = '${m > 0 && m < _left ? m : _left}';
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final v = parseAmount(_amount.text) ?? 0;
    final error = _account.isEmpty
        ? 'Ajoutez d\'abord un compte.'
        : v <= 0
            ? 'Indiquez le montant remboursé.'
            : v > _left
                ? 'Il ne reste que ${fcfa(_left)} à rembourser.'
                : null;
    if (error != null) return setState(() => _error = error);
    ref.read(storeProvider.notifier).repayDebt(widget.debt, accountId: _account, amount: v);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(v == _left
          ? 'Dette soldée. Vous pouvez l\'archiver.'
          : 'Remboursement enregistré. Prochaine échéance dans un mois.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final accs = ref.watch(storeProvider).activeAccounts;
    return _Form(
      title: 'Rembourser ${widget.debt.creditor}',
      action: 'Enregistrer le remboursement',
      onSave: _save,
      error: _error,
      children: [
        Text('Reste ${fcfa(_left)}. Compté une seule fois, comme sortie liée à la dette.', style: tt(context).bodyMedium),
        const SizedBox(height: Space.lg),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Montant', suffixText: 'FCFA'),
        ),
        _label(context, 'Payé depuis'),
        _Chips<String>(
          options: [for (final a in accs) (a.id, a.name)],
          value: _account,
          onChanged: (v) => setState(() => _account = v),
        ),
      ],
    );
  }
}

//Modifier mes données
Future<void> showEditProfile(BuildContext context) => _sheet(context, const _ProfileSheet());

class _ProfileSheet extends ConsumerStatefulWidget {
  const _ProfileSheet();
  @override
  ConsumerState<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends ConsumerState<_ProfileSheet> {
  final _username = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = ref.read(storeProvider);
    _username.text = s.userName;
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  void _save() {
    final username = _username.text.trim();
    if (username.isEmpty) return setState(() => _error = 'Le nom d\'utilisateur ne peut pas être vide.');
    ref.read(storeProvider.notifier).updateUserName(ref.read(storeProvider).userId, username);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => _Form(
        title: 'Modifier mes données',
        action: 'Enregistrer',
        onSave: _save,
        error: _error,
        children: [
          TextField(
            controller: _username,
            decoration: const InputDecoration(labelText: 'Nom d\'utilisateur'),
          ),
        ],
      );
}

// --- 50/30/20 split ------------------------------------------------------------------

Future<void> showEditSplit(BuildContext context) => _sheet(context, const _SplitSheet());

class _SplitSheet extends ConsumerStatefulWidget {
  const _SplitSheet();
  @override
  ConsumerState<_SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends ConsumerState<_SplitSheet> {
  late final _fields = () {
    final sp = ref.read(storeProvider).split;
    return [for (final v in [sp.needs, sp.wants, sp.savings]) TextEditingController(text: '$v')];
  }();
  String? _error;

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  List<int> get _values => [for (final c in _fields) parseAmount(c.text) ?? 0];

  void _save() {
    final v = _values;
    final sum = v.fold(0, (a, b) => a + b);
    if (sum != 100) return setState(() => _error = 'Le total doit faire 100 % (actuellement $sum %).');
    ref.read(storeProvider.notifier).setSplit(v[0], v[1], v[2]);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sum = _values.fold(0, (a, b) => a + b);
    return _Form(
      title: 'Répartition des revenus',
      action: 'Enregistrer',
      onSave: _save,
      error: _error,
      children: [
        Text('Chaque revenu est réparti entre ces trois parts. Total : $sum %', style: tt(context).bodyMedium),
        const SizedBox(height: Space.md),
        for (final (i, (label, hint)) in const [
          ('Besoins', 'Logement, alimentation, transport, santé, factures…'),
          ('Envies', 'Loisirs, achats, abonnements…'),
          ('Épargne', 'Mis de côté dans Épargne'),
        ].indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: tt(context).titleMedium),
                  Text(hint, style: tt(context).labelSmall),
                ]),
              ),
              SizedBox(
                width: 96,
                child: TextField(
                  controller: _fields[i],
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.end,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: const InputDecoration(suffixText: '%', isDense: true),
                ),
              ),
            ]),
          ),
      ],
    );
  }
}
