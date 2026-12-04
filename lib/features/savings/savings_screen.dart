import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';

/// The savings space: real money set aside on a savings account, separate from day-to-day accounts.
class SavingsScreen extends ConsumerWidget {
  const SavingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(storeProvider);
    final ids = s.savingsAccounts.map((a) => a.id).toSet();
    final moves = s.txs.where((t) => ids.contains(t.accountId) || ids.contains(t.toAccountId)).toList();
    final target = s.allocate(s.monthFlows.income).savings;
    return ScreenScaffold(
      title: 'Épargne',
      children: [
        Text('Mon épargne', style: tt(context).labelMedium),
        Text(fcfa(s.savingsBalance), style: tt(context).displayMedium),
        const SizedBox(height: Space.sm),
        Text(
          'Ce mois : ${fcfa(s.monthSaved)} mis de côté sur ${fcfa(target)} prévus (${s.split.savings} % de vos revenus).',
          style: tt(context).bodyMedium,
        ),
        const SizedBox(height: Space.md),
        ProgressLine(value: target == 0 ? 0 : s.monthSaved / target, color: Tone.lime, height: 8),
        const SizedBox(height: Space.xl),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _move(context, deposit: true),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Mettre de côté'),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: s.savingsBalance > 0 ? () => _move(context, deposit: false) : null,
              icon: const Icon(Icons.remove_rounded),
              label: const Text('Retirer'),
            ),
          ),
        ]),
        const SectionHeader('Mouvements'),
        if (moves.isEmpty)
          Text('Aucun mouvement. Mettez une première somme de côté.', style: tt(context).bodyMedium)
        else
          for (final t in moves)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Panel(
                padding: const EdgeInsets.all(Space.lg),
                child: Row(children: [
                  IconBubble(ids.contains(t.toAccountId) ? Icons.south_west_rounded : Icons.north_east_rounded,
                      color: ids.contains(t.toAccountId) ? Tone.lime : Tone.warn, size: 40),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.label, style: tt(context).titleMedium),
                      Text(
                        '${dayFmt.format(t.date)} · ${ids.contains(t.toAccountId) ? 'depuis' : 'vers'} '
                        '${s.accountName(ids.contains(t.toAccountId) ? t.accountId : t.toAccountId!)}',
                        style: tt(context).labelMedium,
                      ),
                    ]),
                  ),
                  Text(fcfa(ids.contains(t.toAccountId) ? t.amount : -t.amount, signed: true),
                      style: tt(context).titleMedium),
                ]),
              ),
            ),
      ],
    );
  }

  void _move(BuildContext context, {required bool deposit}) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _MoveSheet(deposit: deposit),
      );
}

class _MoveSheet extends ConsumerStatefulWidget {
  const _MoveSheet({required this.deposit});
  final bool deposit;
  @override
  ConsumerState<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends ConsumerState<_MoveSheet> {
  final _amount = TextEditingController();
  String _account = '';
  bool _busy = false;
  String? _error;

  List<Account> get _accounts =>
      ref.read(storeProvider).activeAccounts.where((a) => a.type != AccountType.savings).toList();

  @override
  void initState() {
    super.initState();
    if (_accounts.isNotEmpty) _account = _accounts.first.id;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = ref.read(storeProvider);
    final v = parseAmount(_amount.text) ?? 0;
    final from = s.accounts.where((a) => a.id == _account).firstOrNull;
    final error = _account.isEmpty
        ? 'Ajoutez d\'abord un compte (espèces, Mobile Money, banque) en saisissant un revenu.'
        : v <= 0
            ? 'Indiquez un montant.'
            : widget.deposit && from != null && v > s.balanceOf(from)
                ? 'Solde insuffisant sur ${from.name} (${fcfa(s.balanceOf(from))}).'
                : !widget.deposit && v > s.savingsBalance
                    ? 'Votre épargne est de ${fcfa(s.savingsBalance)}.'
                    : null;
    if (error != null) return setState(() => _error = error);
    setState(() => _busy = true);
    final err = await ref.read(storeProvider.notifier).moveSavings(amount: v, accountId: _account, deposit: widget.deposit);
    if (!mounted) return;
    if (err != null) {
      return setState(() {
        _busy = false;
        _error = err;
      });
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xxl + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.deposit ? 'Mettre de côté' : 'Retirer de l\'épargne', style: tt(context).titleLarge),
          const SizedBox(height: Space.lg),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            style: tt(context).headlineMedium,
            decoration: const InputDecoration(labelText: 'Montant', suffixText: 'FCFA'),
          ),
          const SizedBox(height: Space.lg),
          Text(widget.deposit ? 'Depuis' : 'Vers', style: tt(context).labelMedium),
          const SizedBox(height: Space.sm),
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
            for (final a in _accounts)
              ChoiceChip(
                label: Text(a.name),
                avatar: Icon(a.type.icon, size: 18, color: _account == a.id ? Tone.onLime : a.color),
                selected: _account == a.id,
                onSelected: (_) => setState(() => _account = a.id),
                showCheckmark: false,
                backgroundColor: Tone.surfaceHigh,
                selectedColor: Tone.lime,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                labelStyle: TextStyle(
                    fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: _account == a.id ? Tone.onLime : Tone.text),
              ),
          ]),
          if (_error != null) ...[
            const SizedBox(height: Space.sm),
            Text(_error!, style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
          ],
          const SizedBox(height: Space.lg),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(widget.deposit ? 'Mettre de côté' : 'Retirer'),
          ),
        ]),
      );
}
