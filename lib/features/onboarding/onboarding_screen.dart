import 'package:flutter/material.dart';

import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/ui.dart';
import '../shell/home_shell.dart';

/// Progressive financial setup (spec §6.2). Every step can be skipped; nothing blocks access.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pc = PageController();
  int _page = 0;
  String _freq = 'Mensuel';
  final _fixed = <String>{'Logement', 'Transport'};
  String _goal = 'Fonds d\'urgence';

  void _finish() => Navigator.of(context).pushAndRemoveUntil(DoorRoute(const HomeShell()), (_) => false);

  void _next() {
    if (_page == 2) return _finish();
    _pc.nextPage(duration: Motion.slow, curve: Motion.outExpo);
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Widget _chips(List<String> options, bool Function(String) selected, void Function(String) toggle) => Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          for (final o in options)
            FilterChip(
              label: Text(o),
              selected: selected(o),
              onSelected: (_) => setState(() => toggle(o)),
              showCheckmark: false,
              backgroundColor: Tone.surfaceHigh,
              selectedColor: Tone.lime,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              labelStyle: TextStyle(
                  fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: selected(o) ? Tone.onLime : Tone.text),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final steps = [
      _Step(
        title: 'Vos revenus',
        body: 'Votre revenu principal et sa fréquence. Une estimation suffit.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const TextField(
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Montant', suffixText: 'FCFA', hintText: '450 000'),
          ),
          const SizedBox(height: Space.lg),
          _chips(['Quotidien', 'Hebdomadaire', 'Mensuel', 'Variable'], (o) => o == _freq, (o) => _freq = o),
        ]),
      ),
      _Step(
        title: 'Vos dépenses fixes',
        body: 'Ce qui revient chaque mois. Vous pourrez préciser les montants plus tard.',
        child: _chips(
          ['Logement', 'Alimentation', 'Transport', 'Communication', 'Factures', 'Famille', 'Éducation', 'Abonnements', 'Dette'],
          _fixed.contains,
          (o) => _fixed.contains(o) ? _fixed.remove(o) : _fixed.add(o),
        ),
      ),
      _Step(
        title: 'Un premier objectif',
        body: 'Pour quoi épargnez-vous ? On estimera la date à laquelle vous y arriverez.',
        child: _chips(['Fonds d\'urgence', 'Moto', 'Terrain', 'Études', 'Voyage', 'Mariage'], (o) => o == _goal, (o) => _goal = o),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: Motion.base,
                    margin: const EdgeInsets.only(right: 6),
                    height: 4,
                    decoration: BoxDecoration(
                        color: i <= _page ? Tone.lime : Tone.line, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
              TextButton(onPressed: _finish, child: const Text('Plus tard')),
            ]),
            Expanded(
              child: AnimatedBuilder(
                animation: _pc,
                builder: (context, _) => PageView.builder(
                  controller: _pc,
                  itemCount: steps.length,
                  onPageChanged: (p) => setState(() => _page = p),
                  itemBuilder: (context, i) {
                    final page = _pc.hasClients && _pc.position.haveDimensions ? _pc.page! : 0.0;
                    final d = (i - page).clamp(-1.0, 1.0);
                    // Cube rotation between steps.
                    return Transform(
                      alignment: d > 0 ? Alignment.centerLeft : Alignment.centerRight,
                      transform: perspective(0.0012)..rotateY(-d * 1.2),
                      child: steps[i],
                    );
                  },
                ),
              ),
            ),
            FilledButton(onPressed: _next, child: Text(_page == 2 ? 'Accéder à mon tableau de bord' : 'Continuer')),
          ]),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.body, required this.child});
  final String title, body;
  final Widget child;
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.only(top: Space.huge),
        children: [
          Text(title, style: tt(context).displayMedium),
          const SizedBox(height: Space.sm),
          Text(body, style: tt(context).bodyLarge!.copyWith(color: Tone.muted)),
          const SizedBox(height: Space.xxl),
          child,
        ],
      );
}
