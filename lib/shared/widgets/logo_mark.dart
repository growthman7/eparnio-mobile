import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';

/// The EPARNIO "Pièce-Pousse" mark, drawn from the 256-unit master SVG.
/// [growth] animates the sprout from a seed (0) to full leaves (1).
class LogoPainter extends CustomPainter {
  LogoPainter({this.coin = Tone.lime, this.cut = Tone.bg, this.growth = 1, this.mirror = false, this.sheen = 0});
  final Color coin, cut;
  final double growth;
  final bool mirror;
  final double sheen; // -1..1 position of the specular band

  static Path sprout() => Path()
    ..moveTo(118, 196)
    ..lineTo(118, 140)
    ..cubicTo(82, 140, 66, 112, 66, 80)
    ..cubicTo(102, 80, 126, 100, 130, 132)
    ..cubicTo(134, 92, 162, 68, 202, 68)
    ..cubicTo(202, 112, 178, 140, 138, 140)
    ..lineTo(138, 196)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 256;
    canvas.save();
    if (mirror) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.scale(s);
    const c = Offset(128, 128);
    canvas.drawCircle(c, 104, Paint()..color = coin);
    if (sheen != 0) {
      final x = 128 + sheen * 160;
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: 104)));
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 256, 256),
        Paint()
          ..shader = LinearGradient(
            colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.35), Colors.white.withValues(alpha: 0)],
            stops: const [0.35, 0.5, 0.65],
            transform: _Slide(x / 256 - 0.5),
          ).createShader(const Rect.fromLTWH(0, 0, 256, 256)),
      );
      canvas.restore();
    }
    if (growth > 0) {
      final g = growth.clamp(0.0, 1.0);
      // Stem rises first, leaves unfold from the node at (128,136).
      final stemT = Curves.easeOut.transform((g / 0.45).clamp(0, 1));
      final leafT = Curves.easeOutBack.transform(((g - 0.3) / 0.7).clamp(0, 1));
      final paint = Paint()..color = cut;
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, 196 - 60 * stemT, 256, 196));
      canvas.drawRect(const Rect.fromLTRB(118, 130, 138, 196), paint);
      canvas.restore();
      if (leafT > 0) {
        canvas.save();
        canvas.translate(128, 138 - 0 * (1 - stemT));
        canvas.scale(leafT);
        canvas.rotate((1 - leafT) * -0.4);
        canvas.translate(-128, -138);
        canvas.drawPath(sprout(), paint);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoPainter o) =>
      o.growth != growth || o.coin != coin || o.cut != cut || o.sheen != sheen || o.mirror != mirror;
}

class _Slide extends GradientTransform {
  const _Slide(this.dx);
  final double dx;
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * dx, 0, 0)..rotateZ(math.pi / 9);
}

/// Flat mark for headers and small sizes.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32, this.coin = Tone.lime, this.cut = Tone.bg});
  final double size;
  final Color coin, cut;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'EPARNIO',
        child: CustomPaint(size: Size.square(size), painter: LogoPainter(coin: coin, cut: cut)),
      );
}
