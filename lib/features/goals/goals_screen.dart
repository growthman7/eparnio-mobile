import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';
import '../dashboard/dashboard_screen.dart';
import '../planning/planner_screen.dart';
import '../planning/planning_forms.dart';

/// Estimated reach date from the last 90 days of contributions (null = no recent rhythm).
DateTime? estimateReach(Goal g, DateTime today) {
  if (g.reached) return today;
  final recent = g.contributions.where((c) => c.date.isAfter(today.subtract(const Duration(days: 90))));
  final sum = recent.fold(0, (s, c) => s + c.amount);
  if (sum <= 0) return null;
  final days = (g.missing * 90 + sum - 1) ~/ sum;
  return today.add(Duration(days: days));
}

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(storeProvider);
    // Saved-in-goals history (monthly points) for the trend line.
    final points = <int>[];
    for (var d = 120; d >= 0; d -= 10) {
      final cut = s.today.subtract(Duration(days: d));
      points.add(s.goals.fold(0, (sum, g) => sum + g.contributions.where((c) => !c.date.isAfter(cut)).fold(0, (a, c) => a + c.amount)));
    }
    final thisMonth = s.goals.fold(
        0, (sum, g) => sum + g.contributions.where((c) => !c.date.isBefore(s.monthStart)).fold(0, (a, c) => a + c.amount));
    var i = 0;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 130),
        children: [
          Row(children: [
            Expanded(child: Text('Objectifs', style: tt(context).headlineMedium)),
            RoundButton(
              icon: Icons.add_rounded,
              label: 'Nouvel objectif',
              onTap: () => showNewGoal(context),
            ),
          ]),
          const SizedBox(height: Space.xl),
          FlipIn(
            index: i++,
            child: Tilt3D(
              maxAngle: 0.08,
              child: Panel(
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    flex: 5,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Total épargné', style: tt(context).titleMedium),
                      const SizedBox(height: Space.sm),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(fcfa(s.savedInGoals), style: tt(context).headlineMedium),
                      ),
                      const SizedBox(height: 4),
                      Text('${fcfa(thisMonth, signed: true)} ce mois', style: tt(context).labelMedium),
                    ]),
                  ),
                  Expanded(flex: 4, child: TrendLine(points, height: 70)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          FlipIn(
            index: i++,
            child: Text(
              'Montants affectés virtuellement : ils restent sur vos comptes et ne sont pas comptés deux fois.',
              style: tt(context).labelMedium!.copyWith(color: Tone.faint),
            ),
          ),
          FlipIn(
            index: i++,
            child: SectionHeader('Mes objectifs',
                action: 'Répartir', onAction: () => Navigator.of(context).push(DoorRoute(const PlannerScreen()))),
          ),
          if (s.goals.isEmpty)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Aucun objectif pour l\'instant', style: tt(context).titleMedium),
                Text('Une moto, un loyer d\'avance, un fonds d\'urgence : fixez un montant, EPARNIO estime la date.',
                    style: tt(context).bodyMedium),
                const SizedBox(height: Space.md),
                FilledButton(onPressed: () => showNewGoal(context), child: const Text('Créer un objectif')),
              ]),
            ),
          for (final g in s.goals)
            FlipIn(
              index: i++,
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Column(children: [
                  GoalCard(
                    goal: g,
                    onTap: () => showActions(context, g.name, [
                      (Icons.add_card_outlined, 'Alimenter', () => _contribute(context, ref, g), false),
                      (Icons.edit_outlined, 'Modifier', () => showEditGoal(context, g), false),
                      (
                        Icons.archive_outlined,
                        'Archiver',
                        () async {
                          final ok = await confirmArchive(context,
                              title: 'Archiver « ${g.name} » ?',
                              body: 'Il quitte la liste et libère une place d\'objectif actif. '
                                  'Les ${fcfa(g.saved)} affectés restent sur vos comptes.',
                              action: 'Archiver');
                          if (ok) ref.read(storeProvider.notifier).archiveGoal(g.id);
                        },
                        true,
                      ),
                      (
                        Icons.delete_outline_rounded,
                        'Supprimer',
                        () async {
                          final ok = await confirmArchive(context,
                              title: 'Supprimer « ${g.name} » ?',
                              body: 'L\'objectif et l\'historique de ses versements sont effacés définitivement. '
                                  'Vos comptes ne changent pas.',
                              action: 'Supprimer');
                          if (ok) ref.read(storeProvider.notifier).deleteGoal(g.id);
                        },
                        true,
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
                    child: Row(children: [
                      Icon(Icons.flag_outlined, size: 15, color: g.color),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(_reachText(g, s.today), style: tt(context).labelMedium),
                      ),
                      if (g.emergency) const Tag('Prioritaire', color: Tone.teal),
                    ]),
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  String _reachText(Goal g, DateTime today) {
    if (g.reached) return 'Objectif atteint';
    final d = estimateReach(g, today);
    final est = d == null ? 'Ajoutez une contribution pour estimer la date' : 'Atteint vers le ${longFmt.format(d)} (estimation)';
    return g.targetDate == null ? est : '$est · cible ${longFmt.format(g.targetDate!)}';
  }

  void _contribute(BuildContext context, WidgetRef ref, Goal g) {
    final ctrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xxl + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Alimenter « ${g.name} »', style: tt(context).titleLarge),
          const SizedBox(height: Space.sm),
          Text('Il manque ${fcfa(g.missing)}.', style: tt(context).bodyMedium),
          const SizedBox(height: Space.lg),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Montant', suffixText: 'FCFA'),
          ),
          const SizedBox(height: Space.lg),
          FilledButton(
            onPressed: () {
              final v = parseAmount(ctrl.text);
              if (v == null || v == 0) return;
              ref.read(storeProvider.notifier).contribute(g.id, v);
              Navigator.pop(context);
            },
            child: const Text('Ajouter la contribution'),
          ),
        ]),
      ),
    );
  }
}
