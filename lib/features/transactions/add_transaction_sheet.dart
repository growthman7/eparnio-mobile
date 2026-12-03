import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart' show categories;
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';

Future<void> showAddTransaction(BuildContext context, {TxKind kind = TxKind.expense}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddTransactionSheet(initialKind: kind),
    );

class AddTransactionSheet extends ConsumerStatefulWidget {
  const AddTransactionSheet({super.key, this.initialKind = TxKind.expense});
  final TxKind initialKind;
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
    final accs = ref.read(storeProvider).activeAccounts;
    _account = accs.isNotEmpty ? accs.first.id : '';
    _to = accs.length > 1 ? accs[1].id : _account;
  }
  String? _category;
  bool _planned = false;
  String? _error;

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
    if (_kind == TxKind.transfer && _to == _account) {
      return setState(() => _error = 'Choisissez deux comptes différents.');
    }
    if (_kind != TxKind.transfer && _category == null) {
      return setState(() => _error = 'Choisissez une catégorie.');
    }
    ref.read(storeProvider.notifier).addTx(
          kind: _kind,
          accountId: _account,
          toAccountId: _kind == TxKind.transfer ? _to : null,
          amount: amount,
          categoryId: _category,
          label: _label.text.trim(),
          status: _planned ? TxStatus.planned : TxStatus.confirmed,
        );
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(_planned
          ? 'Opération prévue enregistrée. Elle ne modifie pas votre solde réel.'
          : ref.read(storeProvider).online
              ? 'Opération enregistrée.'
              : 'Enregistré hors ligne, synchronisation dès que possible.'),
    ));
  }

  Widget _accountPicker(String label, String value, ValueChanged<String> onChanged, {bool types = false}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: tt(context).labelMedium),
          const SizedBox(height: Space.sm),
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final a in ref.watch(storeProvider).activeAccounts)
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
              if (types)
                for (final t in _quickTypes.where((t) => !ref.watch(storeProvider).activeAccounts.any((a) => a.type == t)))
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

  @override
  Widget build(BuildContext context) {
    final cats = categories.where((c) => c.kind == _kind).toList();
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
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: tt(context).displayMedium,
            decoration: const InputDecoration(
              hintText: '0',
              suffixText: 'FCFA',
              filled: false,
              border: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
          const SizedBox(height: Space.lg),
          _accountPicker(
            switch (_kind) { TxKind.income => 'Reçu sur', TxKind.expense => 'Payé avec', TxKind.transfer => 'Depuis' },
            _account,
            (v) => setState(() => _account = v),
            types: _kind != TxKind.transfer,
          ),
          if (_kind == TxKind.transfer) ...[
            const SizedBox(height: Space.lg),
            _accountPicker('Vers', _to, (v) => setState(() => _to = v)),
            const SizedBox(height: Space.md),
            Text('Un transfert entre vos comptes n\'est ni un revenu ni une dépense.', style: tt(context).labelMedium),
          ] else ...[
            const SizedBox(height: Space.lg),
            Text('Catégorie', style: tt(context).labelMedium),
            const SizedBox(height: Space.sm),
            GridView.count(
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
            ),
          ],
          const SizedBox(height: Space.lg),
          TextField(controller: _label, decoration: const InputDecoration(labelText: 'Libellé (facultatif)')),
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
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(_error!, style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
            ),
          const SizedBox(height: Space.lg),
          FilledButton(onPressed: _save, child: const Text('Enregistrer')),
        ],
      ),
    );
  }
}
