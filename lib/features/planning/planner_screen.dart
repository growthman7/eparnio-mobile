import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';

/// Savings planner (spec §6.8): proposes, explains, and only records after explicit confirmation.
class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});
  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  int _available = 100000;

  Map<String, int> _propose(List<Goal> goals, DateTime today) {
    final weights = <String, int>{};
    for (final g in goals.where((g) => !g.reached)) {
      final months = g.targetDate == null ? 12 : (g.targetDate!.difference(today).inDays ~/ 30).clamp(1, 600);
      weights[g.id] = (4 - g.priority) * 10 + (g.emergency ? 30 : 0) + (24 - months).clamp(0, 24);
    }
    final total = weights.values.fold(0, (a, b) => a + b);
    final out = <String, int>{};
    var left = _available;
    for (final g in goals.where((g) => weights.containsKey(g.id))) {
      final share = [g.missing, _available * weights[g.id]! ~/ (total == 0 ? 1 : total), left].reduce((a, b) => a < b ? a : b);
      out[g.id] = share;
      left -= share;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(storeProvider);
    final plan = _propose(s.goals, s.today);
    final allocated = plan.values.fold(0, (a, b) => a + b);
    return ScreenScaffold(
      title: 'Répartir mon épargne',
      children: [
        Text('Montant disponible à répartir', style: tt(context).labelMedium),
        const SizedBox(height: Space.sm),
        Text(fcfa(_available), style: tt(context).displayMedium),
        Slider(
          value: _available.toDouble(),
          min: 10000,
          max: 500000,
          divisions: 49,
          activeColor: Tone.lime,
          inactiveColor: Tone.line,
          label: fcfa(_available),
          onChanged: (v) => setState(() => _available = v.round()),
        ),
        const SectionHeader('Proposition'),
        for (final (i, g) in s.goals.indexed)
          FlipIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Panel(
                padding: const EdgeInsets.all(Space.lg),
                child: Row(children: [
                  IconBubble(g.icon, color: g.color),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(g.name, style: tt(context).titleMedium),
                      Text('Priorité ${g.priority}${g.emergency ? ' · fonds d\'urgence' : ''} · manque ${fcfaCompact(g.missing)}',
                          style: tt(context).labelMedium),
                    ]),
                  ),
                  Text(fcfa(plan[g.id] ?? 0), style: tt(context).titleMedium!.copyWith(color: g.color)),
                ]),
              ),
            ),
          ),
        Panel(
          color: Tone.surfaceHigh,
          padding: const EdgeInsets.all(Space.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Hypothèses', style: tt(context).titleMedium),
            const SizedBox(height: Space.sm),
            Text(
              '• Pondération par priorité, urgence de la date cible et fonds d\'urgence.\n'
              '• Non réparti : ${fcfa(_available - allocated)}.\n'
              '• Rien n\'est enregistré sans votre confirmation.',
              style: tt(context).bodyMedium,
            ),
          ]),
        ),
        const SizedBox(height: Space.xl),
        FilledButton(
          onPressed: allocated == 0
              ? null
              : () {
                  final n = ref.read(storeProvider.notifier);
                  plan.forEach((id, v) {
                    if (v > 0) n.contribute(id, v);
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('${fcfa(allocated)} répartis entre vos objectifs.')));
                },
          child: const Text('Confirmer cette répartition'),
        ),
      ],
    );
  }
}
