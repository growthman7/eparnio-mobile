import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../shared/widgets/ui.dart';
import '../planning/planning_forms.dart';

class DebtsScreen extends ConsumerWidget {
  const DebtsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(storeProvider);
    int repaid(String id) => s.txs.where((t) => t.debtId == id && t.isConfirmed).fold(0, (a, t) => a + t.amount);
    final total = s.debts.fold(0, (a, d) => a + d.principal - repaid(d.id));
    return ScreenScaffold(
      title: 'Dettes',
      action: RoundButton(icon: Icons.add_rounded, label: 'Nouvelle dette', onTap: () => showNewDebt(context)),
      children: [
        Text('Reste à rembourser', style: tt(context).labelMedium),
        Text(fcfa(total), style: tt(context).displayMedium),
        const SizedBox(height: Space.sm),
        Text('Chaque remboursement est compté une seule fois, comme sortie liée à la dette.', style: tt(context).bodyMedium),
        const SizedBox(height: Space.xl),
        for (final (i, d) in s.debts.indexed)
          FlipIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const IconBubble(Icons.event_repeat_rounded, color: Tone.rose),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.creditor, style: tt(context).titleMedium),
                        Text(d.ratePermille == 0 ? 'Sans intérêts' : 'Taux ${d.ratePermille ~/ 10},${d.ratePermille % 10} %',
                            style: tt(context).labelMedium),
                      ]),
                    ),
                    Tag('Le ${dayFmt.format(d.nextDue)}', color: Tone.warn),
                  ]),
                  const SizedBox(height: Space.lg),
                  ProgressLine(value: repaid(d.id) / d.principal, color: Tone.rose),
                  const SizedBox(height: Space.sm),
                  Row(children: [
                    Expanded(child: Text('Mensualité ${fcfa(d.monthly)}', style: tt(context).labelMedium)),
                    Text('Reste ${fcfa(d.principal - repaid(d.id))}', style: tt(context).labelMedium),
                  ]),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}
