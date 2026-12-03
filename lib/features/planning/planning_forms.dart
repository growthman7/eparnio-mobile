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
Future<void> showEditBudget(BuildContext context) => _sheet(context, const _BudgetSheet());
Future<void> showNewDebt(BuildContext context) => _sheet(context, const _DebtSheet());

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
  const _GoalSheet();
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
            : s.goals.where((g) => !g.reached).length >= freePlanActiveGoals
                ? 'L\'offre gratuite permet trois objectifs actifs. Terminez-en un ou passez à Premium.'
                : null;
    if (error != null) return setState(() => _error = error);
    final now = s.today;
    ref.read(storeProvider.notifier).createGoal(
          name: _name.text.trim(),
          iconKey: _emergency ? 'emergency' : _icon,
          target: target,
          targetDate: _months == null ? null : DateTime(now.year, now.month + _months!, 1),
          priority: _priority,
          emergency: _emergency,
        );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => _Form(
        title: 'Nouvel objectif',
        action: 'Créer l\'objectif',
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
  const _DebtSheet();
  @override
  ConsumerState<_DebtSheet> createState() => _DebtSheetState();
}

class _DebtSheetState extends ConsumerState<_DebtSheet> {
  final _creditor = TextEditingController();
  final _principal = TextEditingController();
  final _monthly = TextEditingController();
  final _rate = TextEditingController();
  int _dueInDays = 30;
  String? _error;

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
    ref.read(storeProvider.notifier).createDebt(
          creditor: _creditor.text.trim(),
          principal: principal,
          monthly: monthly,
          ratePermille: rate!,
          nextDue: ref.read(storeProvider).today.add(Duration(days: _dueInDays)),
        );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => _Form(
        title: 'Nouvelle dette',
        action: 'Ajouter la dette',
        onSave: _save,
        error: _error,
        children: [
          TextField(controller: _creditor, decoration: const InputDecoration(labelText: 'Créancier (ex. Coopec, Tonton Yao)')),
          const SizedBox(height: Space.md),
          TextField(
            controller: _principal,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Montant restant dû', suffixText: 'FCFA'),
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
          _Chips<int>(
            options: const [(7, 'Dans 1 semaine'), (15, 'Dans 15 jours'), (30, 'Dans 1 mois')],
            value: _dueInDays,
            onChanged: (v) => setState(() => _dueInDays = v),
          ),
        ],
      );
}
