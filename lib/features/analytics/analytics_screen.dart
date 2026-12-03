import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart';
import '../../data/store.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';

/// Statistics (spec §6.13) or forecasts (spec §6.11) depending on [forecast].
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key, this.forecast = false});
  final bool forecast;
  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  int _h = 90;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(storeProvider);
    return widget.forecast ? _forecast(s) : _stats(s);
  }

  Widget _forecast(AppState s) {
    final f = Ledger.flows(s.txs, s.today.subtract(const Duration(days: 90)), s.today.add(const Duration(days: 1)));
    final inPerDay = f.income ~/ 90, outPerDay = f.expense ~/ 90;
    int project(int days, int pin, int pout) {
      final end = s.today.add(Duration(days: days));
      var pIn = 0, pOut = 0;
      for (final t in s.txs.where((t) => !t.isConfirmed && t.date.isAfter(s.today) && !t.date.isAfter(end))) {
        if (t.kind == TxKind.income) pIn += t.amount;
        if (t.kind == TxKind.expense) pOut += t.amount;
      }
      return s.realTotal + (inPerDay * days + pIn) * pin ~/ 100 - (outPerDay * days + pOut) * pout ~/ 100;
    }

    final scen = [('Prudent', 90, 110, Tone.warn), ('Normal', 100, 100, Tone.lime), ('Optimiste', 105, 95, Tone.sky)];
    return ScreenScaffold(
      title: 'Prévisions',
      children: [
        Text('Solde réel aujourd\'hui', style: tt(context).labelMedium),
        Text(fcfa(s.realTotal), style: tt(context).displayMedium),
        const SizedBox(height: Space.lg),
        Wrap(spacing: Space.sm, children: [
          for (final h in [30, 90, 180, 365])
            ChoiceChip(
              label: Text('$h j'),
              selected: _h == h,
              onSelected: (_) => setState(() => _h = h),
              showCheckmark: false,
              backgroundColor: Tone.surface,
              selectedColor: Tone.lime,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              labelStyle: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: _h == h ? Tone.onLime : Tone.text),
            ),
        ]),
        const SizedBox(height: Space.xl),
        _Bars3D(values: [for (final sc in scen) project(_h, sc.$2, sc.$3)], colors: [for (final sc in scen) sc.$4], labels: [for (final sc in scen) sc.$1], key: ValueKey(_h)),
        const SizedBox(height: Space.xl),
        Panel(
          color: Tone.surfaceHigh,
          padding: const EdgeInsets.all(Space.lg),
          child: Text(
            'Estimations, pas des soldes réels. Calcul : moyenne de vos revenus et dépenses confirmés sur 90 jours, '
            'plus les opérations prévues. Prudent : revenus −10 %, dépenses +10 %.',
            style: tt(context).bodyMedium,
          ),
        ),
      ],
    );
  }

  Widget _stats(AppState s) {
    final by = s.monthByCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = by.fold(0, (a, e) => a + e.value);
    return ScreenScaffold(
      title: 'Statistiques',
      action: RoundButton(
        icon: Icons.ios_share_rounded,
        label: 'Exporter',
        onTap: () => ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Export PDF / CSV / XLSX : disponible avec l\'API.'))),
      ),
      children: [
        Text('Dépenses du mois', style: tt(context).labelMedium),
        Text(fcfa(total), style: tt(context).displayMedium),
        const SizedBox(height: Space.xl),
        _Bars3D(
          values: [for (final e in by.take(5)) e.value],
          colors: [for (final e in by.take(5)) categoryById(e.key).color],
          labels: [for (final e in by.take(5)) categoryById(e.key).name],
        ),
        const SectionHeader('Par catégorie'),
        for (final e in by)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Row(children: [
              IconBubble(categoryById(e.key).icon, color: categoryById(e.key).color, size: 40),
              const SizedBox(width: Space.md),
              Expanded(child: Text(categoryById(e.key).name, style: tt(context).titleMedium)),
              Text('${pct(e.value, total)} %', style: tt(context).labelMedium),
              const SizedBox(width: Space.md),
              Text(fcfa(e.value), style: tt(context).titleMedium),
            ]),
          ),
      ],
    );
  }
}

/// Isometric 3D bar chart: each bar is a prism with lit top and shaded side, rising on entry.
class _Bars3D extends StatelessWidget {
  const _Bars3D({super.key, required this.values, required this.colors, required this.labels});
  final List<int> values;
  final List<Color> colors;
  final List<String> labels;
  @override
  Widget build(BuildContext context) {
    final maxV = values.fold(1, (a, b) => b.abs() > a ? b.abs() : a);
    return SizedBox(
      height: 250,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1000),
        curve: Motion.outExpo,
        builder: (context, t, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(fcfaCompact(values[i]), style: tt(context).labelMedium!.copyWith(color: Tone.text)),
                const SizedBox(height: 8),
                CustomPaint(
                  size: Size(44, 170 * t * values[i].abs() / maxV + 14),
                  painter: _PrismPainter(colors[i]),
                ),
                const SizedBox(height: 8),
                Text(labels[i], style: tt(context).labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _PrismPainter extends CustomPainter {
  _PrismPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    const depth = 12.0;
    final w = size.width - depth, h = size.height;
    final front = Rect.fromLTWH(0, depth, w, h - depth);
    canvas.drawRect(front, Paint()..color = color.withValues(alpha: 0.85));
    final side = Path()
      ..moveTo(w, depth)
      ..lineTo(w + depth, 0)
      ..lineTo(w + depth, h - depth)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(side, Paint()..color = Color.lerp(color, Colors.black, 0.45)!);
    final top = Path()
      ..moveTo(0, depth)
      ..lineTo(depth, 0)
      ..lineTo(w + depth, 0)
      ..lineTo(w, depth)
      ..close();
    canvas.drawPath(top, Paint()..color = Color.lerp(color, Colors.white, 0.35)!);
  }

  @override
  bool shouldRepaint(_PrismPainter o) => o.color != color;
}
