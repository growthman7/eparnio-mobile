import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../domain/simulator.dart';
import '../../shared/widgets/ui.dart';

/// "What if": a monthly salary split by 50/30/20 (or other %), and what the savings part builds over time.
class SalarySimulatorScreen extends ConsumerStatefulWidget {
  const SalarySimulatorScreen({super.key});
  @override
  ConsumerState<SalarySimulatorScreen> createState() => _SalarySimulatorScreenState();
}

class _SalarySimulatorScreenState extends ConsumerState<SalarySimulatorScreen> {
  late final AppState _s0 = ref.read(storeProvider);
  late final _salary = TextEditingController(text: _s0.monthFlows.income > 0 ? '${_s0.monthFlows.income}' : '');
  late final _pct = [
    for (final v in [_s0.split.needs, _s0.split.wants, _s0.split.savings]) TextEditingController(text: '$v')
  ];

  @override
  void dispose() {
    for (final c in [_salary, ..._pct]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(storeProvider);
    final p = [for (final c in _pct) int.tryParse(c.text.trim()) ?? 0];
    final pct = (needs: p[0], wants: p[1], savings: p[2]);
    final valid = p.every((v) => v >= 0) && p.reduce((a, b) => a + b) == 100;
    final salary = parseAmount(_salary.text) ?? 0;
    final a = splitAmount(salary, pct);
    // Emergency fund first, then by priority; the savings part pays them one after the other.
    final goals = s.goals.where((g) => !g.reached).toList()
      ..sort((x, y) => x.emergency != y.emergency ? (x.emergency ? -1 : 1) : x.priority.compareTo(y.priority));
    final months = goalMonths([for (final g in goals) g.missing], a.savings);
    final changed = valid && pct != s.split;

    Widget field(TextEditingController c, String label) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: label, suffixText: '%'),
          ),
        );

    return ScreenScaffold(
      title: 'Simulateur 50/30/20',
      children: [
        Text('Salaire mensuel net', style: tt(context).titleMedium),
        const SizedBox(height: Space.sm),
        TextField(
          controller: _salary,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          onChanged: (_) => setState(() {}),
          style: tt(context).displayMedium!.copyWith(color: Tone.lime),
          decoration: InputDecoration(
            hintText: 'Saisissez votre salaire',
            hintStyle: tt(context).titleLarge!.copyWith(color: Tone.faint),
            suffixText: 'FCFA',
            filled: true,
            fillColor: Tone.surfaceHigh,
            contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xl),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.field),
              borderSide: const BorderSide(color: Tone.line, width: 1.5),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.field),
              borderSide: const BorderSide(color: Tone.lime, width: 2),
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        Row(children: [
          field(_pct[0], 'Besoins'),
          const SizedBox(width: Space.sm),
          field(_pct[1], 'Envies'),
          const SizedBox(width: Space.sm),
          field(_pct[2], 'Épargne'),
        ]),
        if (!valid)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text('Le total doit faire 100 %.', style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
          )
        else if (changed)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                ref.read(storeProvider.notifier).setSplit(pct.needs, pct.wants, pct.savings);
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Répartition ${pct.needs}/${pct.wants}/${pct.savings} appliquée à vos budgets.')));
              },
              child: const Text('Appliquer ce découpage à mes budgets'),
            ),
          ),
        if (valid && salary > 0) ...[
          const SectionHeader('Chaque mois'),
          Panel(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 12,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (v, c) in [(pct.needs, Tone.sky), (pct.wants, Tone.amber), (pct.savings, Tone.lime)])
                      if (v > 0) Expanded(flex: v, child: ColoredBox(color: c)),
                  ]),
                ),
              ),
              const SizedBox(height: Space.md),
              _Row('Besoins · ${pct.needs} %', 'Logement, alimentation, transport, santé…', a.needs, Tone.sky),
              _Row('Envies · ${pct.wants} %', 'Loisirs, achats, abonnements…', a.wants, Tone.amber),
              _Row('Épargne · ${pct.savings} %', 'À mettre de côté dans Épargne', a.savings, Tone.lime),
            ]),
          ),
          const SectionHeader('Votre épargne dans le temps'),
          Panel(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(children: [
              for (final n in [3, 6, 12, 24])
                _Row('Dans $n mois', s.savingsBalance > 0 ? 'dont ${fcfa(s.savingsBalance)} déjà épargnés' : null,
                    s.savingsBalance + a.savings * n, Tone.text),
            ]),
          ),
          if (goals.isNotEmpty) ...[
            const SectionHeader('Vos objectifs'),
            Panel(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (months == null)
                  Text('Sans épargne mensuelle, vos objectifs ne progressent pas.', style: tt(context).bodyMedium)
                else
                  for (final (i, g) in goals.indexed)
                    _Row(g.name, 'il manque ${fcfa(g.missing)}',
                        null, g.color, trailing: months[i] <= 1 ? 'le mois prochain' : 'dans ${months[i]} mois'),
                const SizedBox(height: Space.sm),
                Text('En consacrant toute l\'épargne aux objectifs, l\'un après l\'autre (fonds d\'urgence d\'abord).',
                    style: tt(context).labelMedium),
              ]),
            ),
          ],
          const SizedBox(height: Space.md),
          Text('Simulation : rien n\'est enregistré tant que vous n\'appliquez pas le découpage.',
              style: tt(context).labelMedium!.copyWith(color: Tone.faint)),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.note, this.value, this.color, {this.trailing});
  final String label;
  final String? note, trailing;
  final int? value;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: tt(context).titleMedium),
              if (note != null) Text(note!, style: tt(context).labelMedium),
            ]),
          ),
          Text(trailing ?? fcfa(value!), style: tt(context).titleMedium),
        ]),
      );
}
