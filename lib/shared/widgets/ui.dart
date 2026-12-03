import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/money/money.dart';
import '../../core/theme/tokens.dart';
import '../../data/seed.dart';
import '../../domain/models.dart';

final dayFmt = DateFormat('d MMM', 'fr_FR');
final longFmt = DateFormat('d MMMM y', 'fr_FR');

TextTheme tt(BuildContext c) => Theme.of(c).textTheme;

/// Graphite panel. Depth comes from a soft offset shadow, not borders.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(Space.xl), this.color, this.onTap, this.radius = Radii.card});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 10), blurRadius: 24)],
      ),
      child: Material(
        color: color ?? Tone.surface,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.color = Tone.lime, this.size = 48});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
        child: Icon(icon, color: color, size: size * 0.46),
      );
}

/// Round graphite button like the reference (search, bell, +).
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.onTap, required this.label, this.badge = false, this.size = 48, this.filled = false});
  final IconData icon;
  final VoidCallback onTap;
  final String label;
  final bool badge, filled;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Material(
          color: filled ? Tone.lime : Tone.surfaceHigh,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox.square(
              dimension: size,
              child: Stack(alignment: Alignment.center, children: [
                Icon(icon, color: filled ? Tone.onLime : Tone.text, size: size * 0.44),
                if (badge)
                  Positioned(
                    top: size * 0.24,
                    right: size * 0.26,
                    child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Tone.lime, shape: BoxShape.circle)),
                  ),
              ]),
            ),
          ),
        ),
      );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Space.xxl, bottom: Space.md),
        child: Row(children: [
          Expanded(child: Text(title, style: tt(context).titleLarge)),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// Thin progress track with a rounded fill (reference envelopes).
class ProgressLine extends StatelessWidget {
  const ProgressLine({super.key, required this.value, this.color = Tone.lime, this.height = 6});
  final double value;
  final Color color;
  final double height;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: Motion.slow,
        curve: Motion.outExpo,
        builder: (context, v, _) => Container(
          height: height,
          decoration: BoxDecoration(color: Tone.line, borderRadius: BorderRadius.circular(height)),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: v,
            child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height))),
          ),
        ),
      );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = Tone.lime});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: tt(context).labelSmall!.copyWith(color: color)),
      );
}

/// One operation row. Planned items are labelled; transfers are neutral (neither income nor expense).
class TxTile extends StatelessWidget {
  const TxTile(this.tx, {super.key, this.accountName, this.onTap});
  final Tx tx;
  final String? accountName;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final cat = tx.kind == TxKind.transfer ? null : categoryById(tx.categoryId);
    final icon = tx.kind == TxKind.transfer ? Icons.swap_horiz_rounded : (tx.debtId != null ? Icons.event_repeat_rounded : cat!.icon);
    final color = tx.kind == TxKind.transfer ? Tone.muted : (cat?.color ?? Tone.muted);
    final sign = switch (tx.kind) { TxKind.income => tx.amount, TxKind.expense => -tx.amount, TxKind.transfer => 0 };
    final amountText = tx.kind == TxKind.transfer ? fcfa(tx.amount) : fcfa(sign, signed: true);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          IconBubble(icon, color: color, size: 44),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tx.label.isEmpty ? (cat?.name ?? 'Transfert') : tx.label,
                  style: tt(context).titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(
                [dayFmt.format(tx.date), if (accountName != null) accountName!, if (tx.kind == TxKind.transfer) 'Transfert interne'].join(' · '),
                style: tt(context).labelMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ]),
          ),
          const SizedBox(width: Space.sm),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(amountText,
                style: tt(context).titleMedium!.copyWith(
                    color: tx.kind == TxKind.income ? Tone.lime : (tx.isConfirmed ? Tone.text : Tone.muted))),
            if (!tx.isConfirmed) ...[const SizedBox(height: 4), const Tag('Prévu', color: Tone.warn)],
            if (tx.sync == SyncState.pending) ...[const SizedBox(height: 4), const Tag('À synchroniser', color: Tone.sky)],
          ]),
        ]),
      ),
    );
  }
}

/// Smooth trend line with a fading lime fill (reference "Total Saved").
class TrendLine extends StatelessWidget {
  const TrendLine(this.values, {super.key, this.height = 64, this.color = Tone.lime});
  final List<int> values;
  final double height;
  final Color color;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1100),
        curve: Motion.outExpo,
        builder: (context, t, _) => CustomPaint(size: Size.fromHeight(height), painter: _TrendPainter(values, t, color)),
      );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.v, this.t, this.color);
  final List<int> v;
  final double t;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final lo = v.reduce((a, b) => a < b ? a : b), hi = v.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo) == 0 ? 1 : hi - lo;
    Offset p(int i) => Offset(size.width * i / (v.length - 1), size.height * (1 - (v[i] - lo) / span) * 0.86 + 4);
    final path = Path()..moveTo(p(0).dx, p(0).dy);
    for (var i = 1; i < v.length; i++) {
      final a = p(i - 1), b = p(i);
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0),
          ]).createShader(Offset.zero & size));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrendPainter o) => o.t != t || o.v != v;
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 48});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: Tone.lime, shape: BoxShape.circle),
        child: Text(name.isEmpty ? '·' : name.characters.first.toUpperCase(),
            style: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w800, fontSize: size * 0.42, color: Tone.onLime)),
      );
}

/// Standard top bar for pushed screens.
class ScreenScaffold extends StatelessWidget {
  const ScreenScaffold({super.key, required this.title, required this.children, this.action, this.bottom});
  final String title;
  final List<Widget> children;
  final Widget? action, bottom;
  @override
  Widget build(BuildContext context) => Scaffold(
        bottomNavigationBar: bottom,
        body: SafeArea(
          bottom: bottom == null,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, 120),
            children: [
              Row(children: [
                if (Navigator.canPop(context))
                  RoundButton(icon: Icons.arrow_back_rounded, label: 'Retour', onTap: () => Navigator.pop(context)),
                if (Navigator.canPop(context)) const SizedBox(width: Space.lg),
                Expanded(child: Text(title, style: tt(context).headlineMedium)),
                if (action != null) action!,
              ]),
              const SizedBox(height: Space.lg),
              ...children,
            ],
          ),
        ),
      );
}
