import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart' show categories;
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';
import '../planning/planning_forms.dart' show showActions, confirmArchive;

Future<void> showAddTransaction(BuildContext context, {TxKind kind = TxKind.expense, Tx? editing}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddTransactionSheet(initialKind: editing?.kind ?? kind, editing: editing),
    );

/// Tap on an operation (home or Opérations): confirm if planned, edit, delete.
void showTxActions(BuildContext context, WidgetRef ref, Tx t) {
  final n = ref.read(storeProvider.notifier);
  final name = t.label.isNotEmpty ? t.label : (t.kind == TxKind.income ? 'Revenu' : t.kind == TxKind.expense ? 'Dépense' : 'Épargne');
  showActions(context, name, [
    if (!t.isConfirmed)
      (Icons.check_circle_outline_rounded, t.kind == TxKind.income ? 'Marquer comme reçu' : 'Marquer comme payé',
          () => n.confirmTx(t.id), false),
    // Savings moves are edited by deleting and redoing them from the Épargne screen.
    if (t.kind != TxKind.transfer) (Icons.edit_outlined, 'Modifier', () => showAddTransaction(context, editing: t), false),
    (
      Icons.delete_outline_rounded,
      'Supprimer',
      () async {
        final ok = await confirmArchive(context,
            title: 'Supprimer « $name » ?',
            body: t.isConfirmed
                ? "L'opération est effacée et le solde du compte est recalculé."
                : "L'opération prévue est effacée.",
            action: 'Supprimer');
        if (ok) n.deleteTx(t.id);
      },
      true,
    ),
  ]);
}

/// Delete an account: confirm, then delete all its operations and recalculate the other accounts' balances.
void showAccountActions(BuildContext context, WidgetRef ref, Account a) {
  final n = ref.read(storeProvider.notifier);
  showActions(context, a.name, [
    (
      Icons.delete_outline_rounded,
      'Supprimer le compte',
      () async {
        final ok = await confirmArchive(context,
            title: 'Supprimer « ${a.name} » ?',
            body: 'Le compte est effacé et toutes ses opérations sont supprimées. '
                'Le solde des autres comptes est recalculé.',
            action: 'Supprimer');
        if (ok) n.deleteAccount(a.id);
      },
      true,
    ),
  ]);
}
/// The account is archived, not deleted, so that its operations remain in the history.
/// The account can be restored in the Accounts screen.

class AddTransactionSheet extends ConsumerStatefulWidget {
  const AddTransactionSheet({super.key, this.initialKind = TxKind.expense, this.editing});
  final TxKind initialKind;
  final Tx? editing;
  @override
  ConsumerState<AddTransactionSheet> createState() => _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  late TxKind _kind = widget.initialKind;
  final _amount = TextEditingController();
  final _label = TextEditingController();
  late String _account;
  late String _to;

  @override
  void initState() {
    super.initState();
    // Money comes in or goes out of a spending account, not the savings one (see the Épargne screen).
    final accs = ref.read(storeProvider).activeAccounts.where((a) => a.type != AccountType.savings);
    _account = accs.isNotEmpty ? accs.first.id : '';
    _to = accs.length > 1 ? accs.first.id : _account;
    if (widget.editing case final e?) {
      _account = e.accountId;
      _amount.text = '${e.amount}';
      _label.text = e.label;
      _category = e.categoryId;
      _planned = !e.isConfirmed;
      _date = e.date;
    }
  }
  String? _category;
  bool _planned = false;
  String? _error;
  DateTime? _date;


  @override
  void dispose() {
    _amount.dispose();
    _label.dispose();
    super.dispose();
  }

  /// Account types offered when the user has no account of that type yet.
  static const _quickTypes = [AccountType.cash, AccountType.mobileMoney, AccountType.bank];

  Future<void> _save() async {
    final amount = parseAmount(_amount.text);
    if (amount == null || amount == 0) {
      return setState(() => _error = 'Saisissez un montant supérieur à 0.');
    }
    if (_account.isEmpty) {
      return setState(() => _error = _kind == TxKind.income
          ? 'Où arrive cet argent ? Espèces, Mobile Money, banque…'
          : 'D\'où part cet argent ? Espèces, Mobile Money, banque…');
    }
    if (_account.startsWith('type:')) {
      // No account of this type yet: create it with a zero opening balance, then record on it.
      final type = AccountType.values.byName(_account.substring(5));
      final n = ref.read(storeProvider.notifier);
      final err = await n.createAccount(name: type.label, type: type, initial: 0);
      if (!mounted) return;
      if (err != null) return setState(() => _error = err);
      _account = ref.read(storeProvider).accounts.lastWhere((a) => a.type == type).id;
    }

    if (_kind == TxKind.transfer && _to.isEmpty) {
      return setState(() => _error = 'Choisissez un compte de destination.');
    }

    if (_kind == TxKind.transfer && _to == _account) {
      return setState(() => _error = 'Choisissez un compte de destination différent.');
    }

    if (_kind != TxKind.transfer && _category == null) {
      return setState(() => _error = 'Choisissez une catégorie.');
    }
    if (widget.editing case final e?) {
      ref.read(storeProvider.notifier).updateTx(e.id,
          kind: _kind,
          accountId: _account,
          toAccountId: _kind == TxKind.transfer ? _to : null,
          amount: amount,
          categoryId: _category,
          label: _label.text.trim(),
          date: _date,
          status: _planned ? TxStatus.planned : TxStatus.confirmed);
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Opération modifiée.')));
      return;
    }
    ref.read(storeProvider.notifier).addTx(
          kind: _kind,
          accountId: _account,
          toAccountId: _kind == TxKind.transfer ? _to : null,
          amount: amount,
          categoryId: _category,
          label: _label.text.trim(),
          date: _date,
          status: _planned ? TxStatus.planned : TxStatus.confirmed,
        );
    final s = ref.read(storeProvider);
    final a = s.allocate(amount);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text(_planned
          ? 'Opération prévue enregistrée. Elle ne modifie pas votre solde réel.'
          : _kind == TxKind.income
              // The 50/30/20 split is applied to every income; it is a guide, the money stays on the account.
              ? 'Revenu réparti : ${fcfa(a.needs)} besoins · ${fcfa(a.wants)} envies · ${fcfa(a.savings)} épargne. '
                  'Modifiable dans Budgets.'
              : s.online
                  ? 'Opération enregistrée.'
                  : 'Enregistré hors ligne, synchronisation dès que possible.'),
    ));
  }

  Widget _accountPicker(String label, String value, ValueChanged<String> onChanged) {
    final accs = ref.watch(storeProvider).activeAccounts.where((a) => a.type != AccountType.savings).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: tt(context).labelMedium),
        const SizedBox(height: Space.sm),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final a in accs)
              Padding(
                padding: const EdgeInsets.only(right: Space.sm),
                child: ChoiceChip(
                  label: Text(a.name),
                  avatar: Icon(a.type.icon, size: 18, color: value == a.id ? Tone.onLime : a.color),
                  selected: value == a.id,
                  onSelected: (_) => onChanged(a.id),
                  showCheckmark: false,
                  backgroundColor: Tone.surfaceHigh,
                  selectedColor: Tone.lime,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(
                      fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: value == a.id ? Tone.onLime : Tone.text),
                ),
              ),
            for (final t in _quickTypes.where((t) => !accs.any((a) => a.type == t)))
              Padding(
                padding: const EdgeInsets.only(right: Space.sm),
                child: ChoiceChip(
                  label: Text(t.label),
                  avatar: Icon(t.icon, size: 18, color: value == 'type:${t.name}' ? Tone.onLime : Tone.muted),
                  selected: value == 'type:${t.name}',
                  onSelected: (_) => onChanged('type:${t.name}'),
                  showCheckmark: false,
                  backgroundColor: Tone.surfaceHigh,
                  selectedColor: Tone.lime,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(
                      fontFamily: 'Manrope',
                      fontWeight: FontWeight.w700,
                      color: value == 'type:${t.name}' ? Tone.onLime : Tone.text),
                ),
              ),
          ]),
        ),
      ],
    );
  }

  Widget _categoryGrid(Iterable<Category> cats) => GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: Space.sm,
        crossAxisSpacing: Space.sm,
        childAspectRatio: 0.9,
        children: [
          for (final c in cats)
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _category = c.id),
              child: AnimatedContainer(
                duration: Motion.fast,
                decoration: BoxDecoration(
                  color: _category == c.id ? c.color.withValues(alpha: 0.18) : Tone.surfaceHigh,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _category == c.id ? c.color : Colors.transparent, width: 1.5),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(c.icon, color: c.color),
                  const SizedBox(height: 6),
                  Text(c.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tt(context).labelSmall!.copyWith(color: Tone.text)),
                ]),
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final cats = categories.where((c) => c.kind == _kind).toList();
    final income = _kind == TxKind.income;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xxl),
        children: [
          SegmentedButton<TxKind>(
            segments: const [
              ButtonSegment(value: TxKind.expense, label: Text('Dépense')),
              ButtonSegment(value: TxKind.income, label: Text('Revenu')),
              ButtonSegment(value: TxKind.transfer, label: Text('Transfert')),
            ],
            selected: {_kind},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() {
              _kind = v.first;
              _category = null;
              _error = null;
              if (_kind == TxKind.transfer && _account.startsWith('type:')) _account = '';
            }),
            style: SegmentedButton.styleFrom(
              backgroundColor: Tone.surfaceHigh,
              selectedBackgroundColor: Tone.lime,
              selectedForegroundColor: Tone.onLime,
              foregroundColor: Tone.text,
              side: BorderSide.none,
              textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: Space.xl),
          if (_kind == TxKind.transfer)
            _accountPicker('Transférer depuis', _account, (v) => setState(() => _account = v)),
          const SizedBox(height: Space.sm),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: tt(context).displayMedium!.copyWith(color: income ? Tone.lime : Tone.text),
            decoration: InputDecoration(
              hintText: 'Saisissez le montant',
              hintStyle: tt(context).titleLarge!.copyWith(color: Tone.faint),
              suffixText: 'FCFA',
              filled: true,
              fillColor: Tone.surfaceHigh,
              contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xl),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radii.field),
                borderSide: const BorderSide(color: Tone.line, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radii.field),
                borderSide: const BorderSide(color: Tone.lime, width: 2),
              ),
            ),
          ),
          const SizedBox(height: Space.lg),
          if (_kind != TxKind.transfer) ...[
            _accountPicker(income ? 'Reçu sur' : 'Payé avec', _account, (v) => setState(() => _account = v)),
            const SizedBox(height: Space.lg),
            if (income) ...[
              Text('Catégorie', style: tt(context).labelMedium),
              const SizedBox(height: Space.sm),
              _categoryGrid(cats),
            ] else
              for (final (group, title) in [
                (CategoryGroup.needs, 'Besoins · dépenses essentielles'),
                (CategoryGroup.wants, 'Envies · dépenses non essentielles'),
              ]) ...[
                Text(title, style: tt(context).labelMedium),
                const SizedBox(height: Space.sm),
                _categoryGrid(cats.where((c) => c.group == group)),
                const SizedBox(height: Space.md),
              ],
            const SizedBox(height: Space.lg),
            TextField(controller: _label, decoration: const InputDecoration(labelText: 'Libellé (facultatif)')),
            //Ajouter un champ pour la date de l'opération, par défaut aujourd'hui, mais modifiable.
            const SizedBox(height: Space.lg),
            TextField(
              readOnly: true, // Empêche la saisie au clavier
              controller: TextEditingController(
                text: _date == null
                    ? ''
                    : '${_date!.day.toString().padLeft(2, '0')}/${_date!.month.toString().padLeft(2, '0')}/${_date!.year}',
              ),
              decoration: const InputDecoration(
                labelText: 'Date',
                suffixIcon: Icon(Icons.calendar_today_rounded),
              ),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date ?? DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setState(() => _date = picked);
                }
              },
            ),
            const SizedBox(height: Space.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _planned,
              onChanged: (v) => setState(() => _planned = v),
              activeThumbColor: Tone.onLime,
              activeTrackColor: Tone.lime,
              title: Text('Opération prévue', style: tt(context).titleMedium),
              subtitle: Text('Pas encore payée ou reçue : le solde réel ne change pas.', style: tt(context).bodyMedium),
            ),
          ] else ...[
            const SizedBox(height: Space.lg),
            _accountPicker('Transférer vers', _to, (v) => setState(() => _to = v)),
            const SizedBox(height: Space.md),
            Text('Un transfert entre vos comptes n\'est ni un revenu ni une dépense.', style: tt(context).labelMedium),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(_error!, style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
            ),
          const SizedBox(height: Space.lg),
          FilledButton(onPressed: _save, child: Text(widget.editing == null ? 'Enregistrer' : 'Enregistrer les modifications')),
        ],
      ),
    );
  }
}
