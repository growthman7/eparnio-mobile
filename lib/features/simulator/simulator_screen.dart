import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../domain/simulator.dart';
import '../../shared/widgets/ui.dart';

class SimulatorScreen extends ConsumerStatefulWidget {
  const SimulatorScreen({super.key});
  @override
  ConsumerState<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends ConsumerState<SimulatorScreen> {
  bool _credit = false;
  final _price = TextEditingController(text: '350 000');
  final _down = TextEditingController(text: '50 000');
  final _rate = TextEditingController(text: '12');
  final _months = TextEditingController(text: '12');
  int _run = 0;
  PurchaseResult? _result;
  CreditPlan? _plan;
  String? _error;

  @override
  void dispose() {
    for (final c in [_price, _down, _rate, _months]) {
      c.dispose();
    }
    super.dispose();
  }

  void _simulate() {
    final s = ref.read(storeProvider);
    final price = parseAmount(_price.text);
    setState(() {
      _error = null;
      _plan = null;
      if (price == null || price == 0) {
        _error = 'Indiquez le prix de l\'achat.';
        _result = null;
        return;
      }
      if (_credit) {
        // Rate typed as "12" or "12,5" → basis points without floats.
        final parts = _rate.text.trim().replaceAll('.', ',').split(',');
        final whole = int.tryParse(parts[0]) ?? 0;
        final frac = parts.length > 1 ? int.tryParse(('${parts[1]} 00').substring(0, 2)) ?? 0 : 0;
        try {
          _plan = simulateCredit(
            price: price,
            downPayment: parseAmount(_down.text) ?? 0,
            rateBps: whole * 100 + frac,
            months: int.tryParse(_months.text) ?? 0,
            start: s.today,
          );
          _result = simulatePurchase(_plan!.installment, s.situation, s.today);
        } on ArgumentError catch (e) {
          _error = e.message.toString();
          _result = null;
        }
      } else {
        _result = simulatePurchase(price, s.situation, s.today);
      }
      _run++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sit = ref.watch(storeProvider).situation;
    return ScreenScaffold(
      title: 'Simulateur d\'achat',
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Comptant')),
            ButtonSegment(value: true, label: Text('À crédit')),
          ],
          selected: {_credit},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() {
            _credit = v.first;
            _result = null;
            _plan = null;
          }),
          style: SegmentedButton.styleFrom(
            backgroundColor: Tone.surfaceHigh,
            selectedBackgroundColor: Tone.lime,
            selectedForegroundColor: Tone.onLime,
            foregroundColor: Tone.text,
            side: BorderSide.none,
            textStyle: const TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: Space.xl),
        TextField(
          controller: _price,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Prix de l\'achat', suffixText: 'FCFA'),
        ),
        if (_credit) ...[
          const SizedBox(height: Space.md),
          TextField(
              controller: _down,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Apport', suffixText: 'FCFA')),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: TextField(
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Taux annuel', suffixText: '%')),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: TextField(
                  controller: _months,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Durée', suffixText: 'mois')),
            ),
          ]),
        ],
        const SizedBox(height: Space.xl),
        FilledButton(onPressed: _simulate, child: const Text('Simuler')),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Text(_error!, style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
          ),
        if (_result != null) ...[
          const SizedBox(height: Space.xxl),
          _VerdictCard(key: ValueKey(_run), result: _result!, credit: _plan),
          if (_plan != null) ...[
            const SectionHeader('Coût du crédit'),
            _CreditSummary(plan: _plan!),
          ],
          const SectionHeader('Hypothèses'),
          Panel(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(children: [
              _Line('Liquidités mobilisables', sit.liquidity, note: 'réserves protégées exclues'),
              _Line('Dépenses essentielles (30 j)', -sit.upcomingEssentials),
              _Line('Échéances de dettes (30 j)', -sit.debtDue),
              _Line('Marge de sécurité', -sit.safetyMargin, note: '7 jours de dépenses'),
              const Divider(height: Space.xl),
              _Line('Mobilisable', sit.mobilisable, bold: true),
              _Line('Contributions prévues aux objectifs', -sit.goalCommitments),
              _Line('Capacité d\'épargne mensuelle', sit.monthlyCapacity, note: 'moyenne 90 jours'),
            ]),
          ),
          const SizedBox(height: Space.md),
          Text(
            'Limite : estimation fondée sur vos données. Un solde supérieur au prix ne suffit pas à rendre un achat raisonnable.',
            style: tt(context).labelMedium!.copyWith(color: Tone.faint),
          ),
        ],
      ],
    );
  }
}

class _VerdictCard extends StatefulWidget {
  const _VerdictCard({super.key, required this.result, this.credit});
  final PurchaseResult result;
  final CreditPlan? credit;
  @override
  State<_VerdictCard> createState() => _VerdictCardState();
}

class _VerdictCardState extends State<_VerdictCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final perMonth = widget.credit != null;
    final (color, title, body) = switch (r.verdict) {
      Verdict.affordableNow => (
          Tone.lime,
          perMonth ? 'Mensualité supportable' : 'Achat envisageable maintenant',
          'Après l\'achat, il vous resterait ${fcfa(r.afterPurchase)} mobilisables, objectifs préservés.'
        ),
      Verdict.withGoalImpact => (
          Tone.warn,
          'Possible, mais vos objectifs ralentissent',
          'L\'achat prendrait ${fcfa(r.goalImpact)} prévus pour vos objectifs ce mois-ci.'
        ),
      Verdict.wait => (
          Tone.sky,
          'Mieux vaut attendre',
          'À votre rythme d\'épargne, vous pourriez payer sans risque vers le ${longFmt.format(r.waitUntil!)}.'
        ),
      Verdict.notAffordable => (
          Tone.danger,
          'Pas raisonnablement abordable',
          'Le montant dépasse ce que vos revenus permettent de dégager dans un délai raisonnable.'
        ),
    };
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Motion.outExpo.transform(_c.value);
        // The coin is tossed: spins on X, lands face up.
        final spin = (1 - t) * math.pi * 5;
        final hop = math.sin(t * math.pi) * -40;
        return Panel(
          color: color.withValues(alpha: 0.10),
          child: Column(children: [
            Transform.translate(
              offset: Offset(0, hop * (1 - t)),
              child: Coin3D(size: 110, rotX: spin + 0.25, rotY: -0.2, cut: const Color(0xFF14160F), layers: 14),
            ),
            const SizedBox(height: Space.lg),
            Opacity(
              opacity: Curves.easeOut.transform(((_c.value - 0.35) / 0.4).clamp(0, 1)),
              child: Column(children: [
                Text(title, textAlign: TextAlign.center, style: tt(context).titleLarge!.copyWith(color: color)),
                const SizedBox(height: Space.sm),
                Text(body, textAlign: TextAlign.center, style: tt(context).bodyLarge),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

class _CreditSummary extends StatelessWidget {
  const _CreditSummary({required this.plan});
  final CreditPlan plan;
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(children: [
          _Line('Montant financé', plan.financed),
          _Line('Mensualité', plan.installment, bold: true),
          _Line('Intérêts totaux', plan.totalInterest),
          _Line('Coût total du crédit', plan.totalCost),
          const Divider(height: Space.xl),
          for (final r in plan.rows.take(3))
            _Line('Échéance ${r.n} · ${dayFmt.format(r.date)}', r.installment, note: 'dont ${fcfa(r.interest)} d\'intérêts'),
          if (plan.rows.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text('… ${plan.rows.length - 3} autres échéances', style: tt(context).labelMedium),
            ),
        ]),
      );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.note, this.bold = false});
  final String label;
  final int value;
  final String? note;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: bold ? tt(context).titleMedium : tt(context).bodyLarge),
              if (note != null) Text(note!, style: tt(context).labelMedium),
            ]),
          ),
          Text(fcfa(value), style: tt(context).titleMedium!.copyWith(color: bold ? Tone.lime : Tone.text)),
        ]),
      );
}
