import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  List<AppNotification> _build(AppState s) {
    final out = <AppNotification>[];
    for (final d in s.debts) {
      out.add(AppNotification('Échéance le ${dayFmt.format(d.nextDue)}', '${d.creditor} : ${fcfa(d.monthly)}',
          Icons.event_repeat_rounded, Tone.rose, s.today));
    }
    final spent = s.monthByCategory;
    s.budget.limits.forEach((cat, limit) {
      final used = spent[cat] ?? 0;
      if (used * 100 >= limit * s.budget.alertPct) {
        out.add(AppNotification(
            used > limit ? 'Budget ${categoryById(cat).name} dépassé' : 'Budget ${categoryById(cat).name} à ${pct(used, limit)} %',
            'Dépensé ${fcfa(used)} sur ${fcfa(limit)}.',
            Icons.donut_large_rounded,
            used > limit ? Tone.danger : Tone.warn,
            s.today));
      }
    });
    for (final t in s.txs.where((t) => !t.isConfirmed && t.kind == TxKind.income)) {
      out.add(AppNotification('Revenu attendu le ${dayFmt.format(t.date)}', '${t.label} : ${fcfa(t.amount)}',
          Icons.south_west_rounded, Tone.lime, s.today));
    }
    for (final g in s.goals.where((g) => g.reached)) {
      out.add(AppNotification('Objectif atteint', g.name, Icons.emoji_events_outlined, Tone.lime, s.today));
    }
    return out;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = _build(ref.watch(storeProvider));
    return ScreenScaffold(
      title: 'Notifications',
      children: [
        for (final (i, n) in items.indexed)
          FlipIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Panel(
                padding: const EdgeInsets.all(Space.lg),
                child: Row(children: [
                  IconBubble(n.icon, color: n.color),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.title, style: tt(context).titleMedium),
                      Text(n.body, style: tt(context).bodyMedium),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}
