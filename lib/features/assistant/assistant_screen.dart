import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart';
import '../../data/store.dart';
import '../../domain/simulator.dart';
import '../../shared/widgets/ui.dart';

/// Financial assistant (spec §6.12). Every figure comes from the deterministic engine;
/// a language model may later rephrase answers but never invents amounts or edits data.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});
  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _msgs = <(bool, String)>[
    (false, 'Bonjour ! Posez-moi une question sur vos comptes, vos dépenses, vos budgets ou un achat.'),
  ];
  final _ctrl = TextEditingController();

  static const _suggestions = [
    'Combien ai-je dépensé ce mois ?',
    'Où part mon argent ?',
    'Puis-je acheter un téléphone à 180 000 ?',
    'Quand aurai-je ma moto ?',
  ];

  String _answer(String q, AppState s) {
    final l = q.toLowerCase();
    final f = s.monthFlows;
    final amount = parseAmount(q);
    if ((l.contains('acheter') || l.contains('achat') || l.contains('offrir')) && amount != null && amount > 0) {
      final r = simulatePurchase(amount, s.situation, s.today);
      final message = switch (r.verdict) {
        Verdict.affordableNow =>
          'Oui : après cet achat de ${fcfa(amount)}, il vous resterait ${fcfa(r.afterPurchase)} mobilisables, sans toucher à vos objectifs.',
        Verdict.withGoalImpact =>
          "C'est possible, mais cela prendrait ${fcfa(r.goalImpact)} prévus pour vos objectifs ce mois-ci.",
        Verdict.wait => r.waitUntil != null
            ? 'Je vous conseille d\'attendre : à votre rythme, vous pourriez le payer sereinement vers le ${longFmt.format(r.waitUntil!)}.'
            : 'Je vous conseille d\'attendre de renforcer votre épargne avant cet achat.',
        Verdict.notAffordable =>
          'Cet achat dépasse ce que vos revenus permettent de dégager dans un délai raisonnable.',
      };

      return '$message\n\nHypothèses : réserves protégées exclues, dépenses essentielles et échéances des 30 prochains jours déduites une seule fois.';

    }
    if (l.contains('dépens') || l.contains('depens')) {
      if (l.contains('où') || l.contains('part') || l.contains('catégor')) {
        final by = s.monthByCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        final top = by.take(3).map((e) => '${categoryById(e.key).name} (${fcfa(e.value)})').join(', ');
        return 'Ce mois, vos trois premiers postes sont : $top.';
      }
      return 'Vous avez dépensé ${fcfa(f.expense)} ce mois-ci, pour ${fcfa(f.income)} de revenus confirmés. Les transferts entre vos comptes ne sont pas comptés.';
    }
    if (l.contains('où part') || l.contains('argent')) {
      return _answer('où part ma dépense', s);
    }
    if (l.contains('moto') || l.contains('objectif') || l.contains('quand')) {
      final g = s.goals.firstWhere((g) => l.contains(g.name.toLowerCase().split(' ').first), orElse: () => s.goals[1]);
      final recent = g.contributions.where((c) => c.date.isAfter(s.today.subtract(const Duration(days: 90)))).fold(0, (a, c) => a + c.amount);
      if (recent == 0) return '« ${g.name} » : ${fcfa(g.saved)} sur ${fcfa(g.target)}. Sans contribution récente, je ne peux pas estimer de date.';
      final days = (g.missing * 90 + recent - 1) ~/ recent;
      return '« ${g.name} » : ${fcfa(g.saved)} sur ${fcfa(g.target)}. À votre rythme des 90 derniers jours (${fcfa(recent)}), vous l\'atteindriez vers le ${longFmt.format(s.today.add(Duration(days: days)))}. C\'est une estimation.';
    }
    if (l.contains('solde') || l.contains('combien')) {
      return 'Votre solde réel est de ${fcfa(s.realTotal)} sur ${s.accounts.length} comptes, dont ${fcfa(s.accounts.where((a) => a.protectedReserve).fold(0, (a, x) => a + s.balanceOf(x)))} en réserve protégée.';
    }
    if (l.contains('budget')) {
      final left = s.budget.amount - f.expense;
      return left >= 0
          ? 'Il vous reste ${fcfa(left)} sur votre budget de ${fcfa(s.budget.amount)} ce mois.'
          : 'Vous dépassez votre budget de ${fcfa(-left)}.';
    }
    return 'Je peux répondre sur votre solde, vos dépenses, votre budget, vos objectifs ou un achat (indiquez le montant).';
  }

  void _ask(String q) {
    if (q.trim().isEmpty) return;
    final s = ref.read(storeProvider);
    setState(() {
      _msgs.add((true, q.trim()));
      _msgs.add((false, _answer(q, s)));
    });
    _ctrl.clear();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 0),
            child: Row(children: [
              RoundButton(icon: Icons.arrow_back_rounded, label: 'Retour', onTap: () => Navigator.pop(context)),
              const SizedBox(width: Space.lg),
              const Coin3D(size: 40, rotY: 0.4, layers: 8),
              const SizedBox(width: Space.sm),
              Expanded(child: Text('Assistant', style: tt(context).headlineMedium)),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(Space.xl),
              children: [
                for (final (i, (mine, text)) in _msgs.indexed)
                  FlipIn(
                    key: ValueKey(i),
                    axis: Axis.vertical,
                    child: Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: Space.md),
                        constraints: const BoxConstraints(maxWidth: 320),
                        padding: const EdgeInsets.all(Space.lg),
                        decoration: BoxDecoration(
                          color: mine ? Tone.lime : Tone.surface,
                          borderRadius: BorderRadius.circular(22).copyWith(
                            bottomRight: mine ? const Radius.circular(6) : null,
                            bottomLeft: mine ? null : const Radius.circular(6),
                          ),
                        ),
                        child: Text(text, style: tt(context).bodyLarge!.copyWith(color: mine ? Tone.onLime : Tone.text)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.xl),
              children: [
                for (final q in _suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.sm),
                    child: ActionChip(
                      label: Text(q),
                      onPressed: () => _ask(q),
                      backgroundColor: Tone.surfaceHigh,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      labelStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600, color: Tone.text),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.lg),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  onSubmitted: _ask,
                  textInputAction: TextInputAction.send,
                  decoration: const InputDecoration(hintText: 'Votre question'),
                ),
              ),
              const SizedBox(width: Space.sm),
              RoundButton(icon: Icons.arrow_upward_rounded, label: 'Envoyer', filled: true, onTap: () => _ask(_ctrl.text)),
            ]),
          ),
        ]),
      ),
    );
  }
}
