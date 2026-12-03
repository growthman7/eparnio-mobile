import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';
import '../planning/planning_forms.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(storeProvider);
    final spent = s.monthByCategory;
    final income = s.monthFlows.income;
    // 50/30/20 is a configurable starting point, not a rule (spec §7).
    int group(CategoryGroup g) =>
        spent.entries.where((e) => categoryById(e.key).group == g).fold(0, (a, e) => a + e.value);
    final rows = [
      ('Besoins', 50, group(CategoryGroup.needs), Tone.indigo),
      ('Envies', 30, group(CategoryGroup.wants), Tone.rose),
      ('Épargne', 20, s.goals.fold(0, (a, g) => a + g.contributions.where((c) => !c.date.isBefore(s.monthStart)).fold(0, (x, c) => x + c.amount)), Tone.lime),
    ];
    var i = 0;
    return ScreenScaffold(
      title: 'Budgets',
      action: RoundButton(icon: Icons.tune_rounded, label: 'Modifier les plafonds', onTap: () => showEditBudget(context)),
      children: [
        FlipIn(
          index: i++,
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Répartition 50/30/20', style: tt(context).titleMedium),
              Text('Sur ${fcfa(income)} de revenus ce mois. Modifiable dans votre profil.', style: tt(context).bodyMedium),
              const SizedBox(height: Space.lg),
              for (final (label, target, used, color) in rows) ...[
                Row(children: [
                  Expanded(child: Text('$label · $target %', style: tt(context).titleMedium)),
                  Text('${fcfaCompact(used)} / ${fcfaCompact(income * target ~/ 100)}', style: tt(context).labelMedium),
                ]),
                const SizedBox(height: Space.sm),
                ProgressLine(value: income == 0 ? 0 : used / (income * target / 100), color: color, height: 8),
                const SizedBox(height: Space.lg),
              ],
            ]),
          ),
        ),
        FlipIn(index: i++, child: SectionHeader('Plafonds · ${s.budget.name}', action: 'Modifier', onAction: () => showEditBudget(context))),
        if (s.budget.limits.isEmpty)
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Aucun plafond pour ce mois', style: tt(context).titleMedium),
              Text('Fixez un montant par catégorie : EPARNIO vous prévient avant de le dépasser.', style: tt(context).bodyMedium),
              const SizedBox(height: Space.md),
              FilledButton(onPressed: () => showEditBudget(context), child: const Text('Fixer mes plafonds')),
            ]),
          ),
        for (final e in s.budget.limits.entries)
          FlipIn(
            index: i++,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: _LimitRow(cat: categoryById(e.key), limit: e.value, used: spent[e.key] ?? 0, alertPct: s.budget.alertPct),
            ),
          ),
      ],
    );
  }
}

class _LimitRow extends StatelessWidget {
  const _LimitRow({required this.cat, required this.limit, required this.used, required this.alertPct});
  final Category cat;
  final int limit, used, alertPct;
  @override
  Widget build(BuildContext context) {
    final p = pct(used, limit);
    final over = used > limit;
    final color = over ? Tone.danger : (p >= alertPct ? Tone.warn : cat.color);
    return Panel(
      padding: const EdgeInsets.all(Space.lg),
      child: Row(children: [
        IconBubble(cat.icon, color: cat.color, size: 44),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(cat.name, style: tt(context).titleMedium)),
              if (over) const Tag('Dépassé', color: Tone.danger) else if (p >= alertPct) const Tag('Seuil atteint', color: Tone.warn),
            ]),
            const SizedBox(height: Space.sm),
            ProgressLine(value: used / limit, color: color),
            const SizedBox(height: Space.sm),
            Text(
              over ? '${fcfa(used - limit)} au-dessus du plafond de ${fcfa(limit)}' : 'Reste ${fcfa(limit - used)} sur ${fcfa(limit)}',
              style: tt(context).labelMedium,
            ),
          ]),
        ),
      ]),
    );
  }
}
