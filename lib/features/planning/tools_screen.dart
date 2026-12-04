import 'package:flutter/material.dart';

import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/ui.dart';
import '../accounts/accounts_screen.dart';
import '../analytics/analytics_screen.dart';
import '../assistant/assistant_screen.dart';
import '../budgets/budgets_screen.dart';
import '../debts/debts_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../savings/savings_screen.dart';
import '../simulator/salary_simulator_screen.dart';
import '../simulator/simulator_screen.dart';
import 'planner_screen.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tools = <(IconData, String, String, Color, Widget)>[
      (Icons.calculate_outlined, 'Simulateur', 'Comptant ou crédit', Tone.lime, const SimulatorScreen()),
      (Icons.payments_outlined, 'Salaire 50/30/20', 'Simuler à partir du salaire', Tone.sky, const SalarySimulatorScreen()),
      (Icons.insights_rounded, 'Prévisions', '30 à 365 jours', Tone.sky, const AnalyticsScreen(forecast: true)),
      (Icons.donut_large_rounded, 'Budgets', 'Plafonds et alertes', Tone.amber, const BudgetsScreen()),
      (Icons.account_balance_wallet_outlined, 'Comptes', 'Espèces, Mobile Money, banque', Tone.teal, const AccountsScreen()),
      (Icons.savings_outlined, 'Épargne', 'Mettre de côté, retirer', Tone.lime, const SavingsScreen()),
      (Icons.call_split_rounded, 'Répartir', 'Planifier l\'épargne', Tone.indigo, const PlannerScreen()),
      (Icons.event_repeat_rounded, 'Dettes', 'Échéances', Tone.rose, const DebtsScreen()),
      (Icons.bar_chart_rounded, 'Statistiques', 'Rapports et exports', Tone.leaf, const AnalyticsScreen()),
      (Icons.auto_awesome_outlined, 'Assistant', 'Questions sur vos chiffres', Tone.lime, const AssistantScreen()),
      (Icons.notifications_none_rounded, 'Notifications', 'Rappels', Tone.amber, const NotificationsScreen()),
      (Icons.person_outline_rounded, 'Profil', 'Données et sécurité', Tone.muted, const ProfileScreen()),
    ];
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 130),
        children: [
          Text('Outils', style: tt(context).headlineMedium),
          const SizedBox(height: Space.xl),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: Space.md,
            crossAxisSpacing: Space.md,
            childAspectRatio: 1.05,
            children: [
              for (final (i, (icon, title, sub, color, page)) in tools.indexed)
                FlipIn(
                  index: i,
                  axis: Axis.vertical,
                  child: Tilt3D(
                    maxAngle: 0.2,
                    float: false,
                    light: false,
                    child: Panel(
                      onTap: () => Navigator.of(context).push(DoorRoute(page)),
                      padding: const EdgeInsets.all(Space.lg),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        IconBubble(icon, color: color, size: 46),
                        const Spacer(),
                        Text(title, style: tt(context).titleMedium),
                        Text(sub, style: tt(context).labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
