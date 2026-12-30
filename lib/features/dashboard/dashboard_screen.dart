import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart' show categoryById;
import '../../data/store.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';
import '../../shared/widgets/logo_mark.dart';
import '../../shared/widgets/ui.dart';
import '../accounts/accounts_screen.dart';
import '../budgets/budgets_screen.dart';
import '../savings/savings_screen.dart';
import '../notifications/notifications_screen.dart';
import '../simulator/simulator_screen.dart';
import '../transactions/add_transaction_sheet.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;

  String _greeting(DateTime now) => now.hour < 12 ? 'Bonjour' : (now.hour < 18 ? 'Bon après-midi' : 'Bonsoir');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(storeProvider);
    final flows = s.monthFlows;
    final recent = s.txs.where((t) => t.isConfirmed).take(4).toList();
    final upcoming = s.txs.where((t) => !t.isConfirmed).toList()..sort((a, b) => a.date.compareTo(b.date));
    final spent = flows.expense;
    final i = _Counter();
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 130),
        children: [
          FlipIn(
            index: i.next,
            child: Row(children: [
              Avatar(s.userName),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${_greeting(s.today)}, ${s.userName}', style: tt(context).titleLarge),
                  Text('Voici où en est votre argent', style: tt(context).labelMedium),
                ]),
              ),
              RoundButton(
                icon: Icons.notifications_none_rounded,
                label: 'Notifications',
                badge: true,
                onTap: () => Navigator.of(context).push(DoorRoute(const NotificationsScreen())),
              ),
            ]),
          ),
          const SizedBox(height: Space.xxl),
          FlipIn(index: i.next, child: _BalanceCarousel(state: s)),
          const SizedBox(height: Space.xl),
          FlipIn(
            index: i.next,
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _Quick(Icons.north_west_rounded, 'Opérations', () => showAddTransaction(context, kind: TxKind.income)),
              _Quick(Icons.swap_horiz_rounded, 'Transfert', () => showAddTransaction(context, kind: TxKind.transfer)),
              _Quick(Icons.savings_outlined, 'Épargne', () => Navigator.of(context).push(DoorRoute(const SavingsScreen()))),
              _Quick(Icons.donut_large_rounded, 'Budgets',
                  () => Navigator.of(context).push(DoorRoute(const BudgetsScreen()))),
            ]),
          ),
          const SizedBox(height: Space.xl),
          FlipIn(
            index: i.next,
            child: Row(children: [
              Expanded(child: _FlowTile('Revenus du mois', flows.income, Icons.south_west_rounded, Tone.lime)),
              const SizedBox(width: Space.md),
              Expanded(child: _FlowTile('Dépenses du mois', flows.expense, Icons.north_east_rounded, Tone.amber)),
            ]),
          ),
          const SizedBox(height: Space.md),
          FlipIn(index: i.next, child: _SimulatorTeaser()),
          FlipIn(
            index: i.next,
            child: SectionHeader('Budget du mois',
                action: 'Détails', onAction: () => Navigator.of(context).push(DoorRoute(const BudgetsScreen()))),
          ),
          FlipIn(index: i.next, child: _BudgetPanel(spent: spent, budget: s.budget, byCat: s.monthByCategory)),
          FlipIn(index: i.next, child: SectionHeader('Mes objectifs', action: 'Tout voir', onAction: () => onOpenTab(2))),
          for (final g in s.goals.take(2))
            FlipIn(index: i.next, child: Padding(padding: const EdgeInsets.only(bottom: Space.md), child: GoalCard(goal: g))),
          if (upcoming.isNotEmpty) ...[
            FlipIn(index: i.next, child: const SectionHeader('À venir')),
            FlipIn(
              index: i.next,
              child: Panel(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                child: Column(children: [for (final t in upcoming.take(3)) TxTile(t, accountName: s.accountName(t.accountId), onTap: () => showTxActions(context, ref, t))]),
              ),
            ),
          ],
          FlipIn(index: i.next, child: SectionHeader('Récemment', action: 'Historique', onAction: () => onOpenTab(1))),
          FlipIn(
            index: i.next,
            child: Panel(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
              child: Column(children: [for (final t in recent) TxTile(t, accountName: s.accountName(t.accountId), onTap: () => showTxActions(context, ref, t))]),
            ),
          ),
        ],
      ),
    );
  }
}

class _Counter {
  int _i = 0;
  int get next => _i++;
}

/// Total card first, then one card per account; pages rotate away in depth.
class _BalanceCarousel extends StatefulWidget {
  const _BalanceCarousel({required this.state});
  final AppState state;
  @override
  State<_BalanceCarousel> createState() => _BalanceCarouselState();
}

class _BalanceCarouselState extends State<_BalanceCarousel> {
  int _page = 0;
  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final history = Ledger.history(s.accounts, s.txs, s.today, 30);
    final change = history.last - history.first;
    final cards = <Widget>[
      _LimeCard(total: s.realTotal, change: change, history: history, count: s.activeAccounts.length),
      for (final a in s.activeAccounts) _AccountCard(account: a, balance: s.balanceOf(a)),
    ];
    return Column(children: [
      Carousel3D(items: cards, height: 214, onPage: (p) => setState(() => _page = p)),
      const SizedBox(height: Space.md),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < cards.length; i++)
          AnimatedContainer(
            duration: Motion.base,
            curve: Motion.outExpo,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == _page ? 22 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == _page ? Tone.lime : Tone.line, borderRadius: BorderRadius.circular(6)),
          ),
      ]),
    ]);
  }
}

class _LimeCard extends StatelessWidget {
  const _LimeCard({required this.total, required this.change, required this.history, required this.count});
  final int total, change, count;
  final List<int> history;
  @override
  Widget build(BuildContext context) {
    const dark = Tone.onLime;
    return Tilt3D(
      child: Container(
        padding: const EdgeInsets.all(Space.xl),
        decoration: BoxDecoration(
          color: Tone.lime,
          borderRadius: BorderRadius.circular(Radii.card),
          boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 26, offset: Offset(0, 14))],
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            right: -70,
            top: -90,
            child: Container(width: 220, height: 220, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x12000000))),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const LogoMark(size: 24, coin: dark, cut: Tone.lime),
              const SizedBox(width: 8),
              Text('Solde réel', style: tt(context).titleMedium!.copyWith(color: dark)),
              const Spacer(),
              Tag(count > 1 ? '$count comptes' : '$count compte', color: dark),
            ]),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: RollingAmount(fcfa(total),
                  style: tt(context).displayMedium!.copyWith(color: dark, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 2),
            Text('${fcfa(change, signed: true)} sur 30 jours',
                style: tt(context).labelMedium!.copyWith(color: const Color(0xB310140A))),
          ]),
        ]),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account, required this.balance});
  final Account account;
  final int balance;
  @override
  Widget build(BuildContext context) => Tilt3D(
        child: Panel(
          color: Tone.surfaceHigh,
          onTap: () => Navigator.of(context).push(DoorRoute(const AccountsScreen())),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconBubble(account.type.icon, color: account.color, size: 42),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(account.name, style: tt(context).titleMedium),
                  Text(account.type.label, style: tt(context).labelMedium),
                ]),
              ),
              if (account.protectedReserve) const Tag('Protégé', color: Tone.teal),
            ]),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(fcfa(balance), style: tt(context).displayMedium),
            ),
            Text(account.protectedReserve ? 'Exclu des sommes mobilisables' : 'Disponible',
                style: tt(context).labelMedium),
          ]),
        ),
      );
}

class _Quick extends StatelessWidget {
  const _Quick(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Column(children: [
        RoundButton(icon: icon, label: label, onTap: onTap, size: 64),
        const SizedBox(height: Space.sm),
        Text(label, style: tt(context).labelMedium),
      ]);
}

class _FlowTile extends StatelessWidget {
  const _FlowTile(this.label, this.amount, this.icon, this.color);
  final String label;
  final int amount;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBubble(icon, color: color, size: 36),
          const SizedBox(height: Space.md),
          Text(label, style: tt(context).labelMedium),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(fcfa(amount), style: tt(context).titleLarge),
          ),
        ]),
      );
}

class _SimulatorTeaser extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Panel(
        onTap: () => Navigator.of(context).push(DoorRoute(const SimulatorScreen())),
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.lg, Space.lg, Space.lg),
        child: Row(children: [
          const Coin3D(size: 56, rotY: -0.55, rotX: 0.2, layers: 10),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Puis-je me l\'offrir ?', style: tt(context).titleMedium),
              const SizedBox(height: 2),
              Text('Simulez un achat comptant ou à crédit avant de payer.', style: tt(context).bodyMedium),
            ]),
          ),
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(color: Tone.lime, shape: BoxShape.circle),
            child: const Icon(Icons.arrow_outward_rounded, color: Tone.onLime, size: 20),
          ),
        ]),
      );
}

class _BudgetPanel extends StatelessWidget {
  const _BudgetPanel({required this.spent, required this.budget, required this.byCat});
  final int spent;
  final Budget budget;
  final Map<String, int> byCat;
  @override
  Widget build(BuildContext context) {
    final left = budget.amount - spent;
    final p = pct(spent, budget.amount);
    final top = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(left >= 0 ? 'Il vous reste' : 'Dépassement', style: tt(context).labelMedium),
              Text(fcfa(left.abs()), style: tt(context).headlineMedium!.copyWith(color: left >= 0 ? Tone.text : Tone.danger)),
            ]),
          ),
          Text('$p % utilisé', style: tt(context).labelMedium!.copyWith(color: p >= budget.alertPct ? Tone.warn : Tone.muted)),
        ]),
        const SizedBox(height: Space.lg),
        // Segmented bar: one segment per category, proportional to spending.
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: Row(children: [
              for (final e in top.take(5))
                Expanded(
                  flex: (e.value * 1000 ~/ (budget.amount > spent ? budget.amount : spent)).clamp(1, 1000),
                  child: Container(color: categoryById(e.key).color, margin: const EdgeInsets.only(right: 2)),
                ),
              if (left > 0) Expanded(flex: (left * 1000 ~/ budget.amount).clamp(1, 1000), child: Container(color: Tone.line)),
            ]),
          ),
        ),
        const SizedBox(height: Space.lg),
        Wrap(spacing: Space.lg, runSpacing: Space.sm, children: [
          for (final e in top.take(4))
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: categoryById(e.key).color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text('${categoryById(e.key).name} ${fcfaCompact(e.value)}', style: tt(context).labelMedium),
            ]),
        ]),
      ]),
    );
  }
}

/// Envelope-style goal row, shared with the Goals tab.
class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal, this.onTap});
  final Goal goal;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final p = pct(goal.saved, goal.target);
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(Space.lg),
      child: Row(children: [
        IconBubble(goal.icon, color: goal.color, size: 56),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(goal.name, style: tt(context).titleMedium, overflow: TextOverflow.ellipsis)),
              Text(fcfa(goal.saved), style: tt(context).titleMedium),
            ]),
            const SizedBox(height: Space.sm),
            ProgressLine(value: goal.saved / goal.target, color: goal.color),
            const SizedBox(height: Space.sm),
            Text('$p % de ${fcfa(goal.target)}', style: tt(context).labelMedium),
          ]),
        ),
      ]),
    );
  }
}
