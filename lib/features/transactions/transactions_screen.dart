import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';

enum _Filter { all, income, expense, transfer, planned }

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});
  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  _Filter _filter = _Filter.all;
  String _q = '';

  bool _match(Tx t) {
    final f = switch (_filter) {
      _Filter.all => t.isConfirmed,
      _Filter.income => t.isConfirmed && t.kind == TxKind.income,
      _Filter.expense => t.isConfirmed && t.kind == TxKind.expense,
      _Filter.transfer => t.kind == TxKind.transfer,
      _Filter.planned => !t.isConfirmed,
    };
    if (!f) return false;
    if (_q.isEmpty) return true;
    final hay = '${t.label} ${categoryById(t.categoryId).name}'.toLowerCase();
    return hay.contains(_q.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(storeProvider);
    final list = s.txs.where(_match).toList()..sort((a, b) => b.date.compareTo(a.date));
    // Group by day.
    final groups = <String, List<Tx>>{};
    for (final t in list) {
      groups.putIfAbsent(longFmt.format(t.date), () => []).add(t);
    }
    const labels = {
      _Filter.all: 'Tout',
      _Filter.income: 'Revenus',
      _Filter.expense: 'Dépenses',
      _Filter.transfer: 'Transferts',
      _Filter.planned: 'Prévues',
    };
    var i = 0;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 130),
        children: [
          Text('Opérations', style: tt(context).headlineMedium),
          const SizedBox(height: Space.lg),
          TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Rechercher un libellé, une catégorie'),
          ),
          const SizedBox(height: Space.md),
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final f in _Filter.values)
                Padding(
                  padding: const EdgeInsets.only(right: Space.sm),
                  child: ChoiceChip(
                    label: Text(labels[f]!),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                    showCheckmark: false,
                    backgroundColor: Tone.surface,
                    selectedColor: Tone.lime,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    labelStyle: TextStyle(
                        fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: _filter == f ? Tone.onLime : Tone.text),
                  ),
                ),
            ]),
          ),
          if (s.queue.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Panel(
              color: Tone.sky.withValues(alpha: 0.12),
              padding: const EdgeInsets.all(Space.lg),
              child: Row(children: [
                const Icon(Icons.cloud_upload_outlined, color: Tone.sky),
                const SizedBox(width: Space.md),
                Expanded(child: Text('${s.queue.length} opération(s) en attente de synchronisation', style: tt(context).titleMedium)),
                TextButton(onPressed: () => ref.read(storeProvider.notifier).syncNow(), child: const Text('Synchroniser')),
              ]),
            ),
          ],
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Column(children: [
                const Coin3D(size: 90, rotY: 0.5, rotX: 0.3, layers: 10, cut: Tone.bg),
                const SizedBox(height: Space.lg),
                Text('Aucune opération ici', style: tt(context).titleMedium),
                Text('Modifiez le filtre ou ajoutez une opération avec le bouton +.', style: tt(context).bodyMedium, textAlign: TextAlign.center),
              ]),
            ),
          for (final e in groups.entries) ...[
            FlipIn(
              index: i++,
              child: Padding(
                padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
                child: Text(e.key, style: tt(context).labelMedium),
              ),
            ),
            FlipIn(
              index: i++,
              child: Panel(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
                child: Column(children: [
                  for (final t in e.value)
                    TxTile(
                      t,
                      accountName: accounts.firstWhere((a) => a.id == t.accountId).name,
                      onTap: t.isConfirmed ? null : () => _confirm(t),
                    ),
                ]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _confirm(Tx t) => showModalBottomSheet<void>(
        context: context,
        builder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xxl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Confirmer « ${t.label} » ?', style: tt(context).titleLarge),
            const SizedBox(height: Space.sm),
            Text('Une fois confirmée, l\'opération modifiera le solde réel du compte.', style: tt(context).bodyMedium),
            const SizedBox(height: Space.xl),
            FilledButton(
              onPressed: () {
                ref.read(storeProvider.notifier).confirmTx(t.id);
                Navigator.pop(context);
              },
              child: Text(t.kind == TxKind.income ? 'Marquer comme reçu' : 'Marquer comme payé'),
            ),
          ]),
        ),
      );
}
