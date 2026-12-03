import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';

/// Opening sequence: the coin spins in from depth, lands, the sprout grows out of it,
/// then the wordmark letters swing up on their baseline.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  bool _left = false;

  @override
  void initState() {
    super.initState();
    if (Uri.base.queryParameters.containsKey('t')) return; // frozen frame for design review
    _c.forward().whenComplete(_finish);
  }

  void _finish() {
    if (_left || !mounted) return;
    _left = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b, [Curve curve = Curves.linear]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final size = MediaQuery.sizeOf(context);
    final coin = math.min(size.width * 0.5, 220.0);
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: Semantics(
          label: 'EPARNIO. Touchez pour continuer.',
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final frozen = double.tryParse(Uri.base.queryParameters['t'] ?? '');
              final t = frozen ?? (still ? 3200.0 : _c.value * 3600); // ms
              final arrive = _seg(t, 0, 1500, Motion.outExpo);
              final grow = _seg(t, 1150, 2100);
              final lift = _seg(t, 1900, 2600, Motion.outExpo);
              final word = _seg(t, 2050, 2900);
              final tag = _seg(t, 2600, 3200, Curves.easeOut);
              final exit = _seg(t, 3250, 3600, Curves.easeIn);
              // Spin: 3 full turns decelerating, plus a settling wobble on X.
              final rotY = (1 - arrive) * math.pi * 6;
              final wobble = math.sin(arrive * math.pi * 3) * (1 - arrive) * 0.6 + (1 - lift) * 0.18 - 0.05;
              final depth = (1 - arrive) * 1600;
              final y = -lift * (coin * 0.42);
              final shadowScale = 0.55 + arrive * 0.45 - lift * 0.25;
              return Opacity(
                opacity: 1 - exit,
                child: Transform.scale(
                  scale: 1 + exit * 0.08,
                  child: SizedBox.expand(child: Stack(alignment: Alignment.center, children: [
                    // Lime glow on the floor under the coin.
                    Positioned.fill(
                      child: CustomPaint(painter: _GlowPainter(intensity: arrive * (1 - exit), lift: lift)),
                    ),
                    // Contact shadow.
                    Transform.translate(
                      offset: Offset(0, coin * 0.62),
                      child: Opacity(
                        opacity: arrive * 0.9 * (1 - lift),
                        child: Container(
                          width: coin * shadowScale,
                          height: coin * 0.09,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(coin),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.9), blurRadius: 24, spreadRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, y),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: perspective()..translateByDouble(0.0, 0.0, depth, 1.0),
                        child: Coin3D(size: coin, rotY: rotY, rotX: wobble, growth: grow),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, coin * 0.5),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        _Wordmark(progress: word, size: math.min(size.width * 0.13, 56)),
                        const SizedBox(height: 14),
                        Opacity(
                          opacity: tag,
                          child: ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(sigmaX: (1 - tag) * 6, sigmaY: (1 - tag) * 6),
                            child: Text(
                              'Maîtrisez votre argent.\nConstruisez votre avenir.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Tone.muted),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ])),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.progress, required this.size});
  final double progress, size;
  @override
  Widget build(BuildContext context) {
    const word = 'eparnio';
    final style = TextStyle(
        fontFamily: 'Manrope', fontSize: size, fontWeight: FontWeight.w800, color: Tone.text, letterSpacing: -size * 0.04);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < word.length; i++)
          Builder(builder: (context) {
            final p = Motion.spring.transform(((progress * 1.7) - i * 0.1).clamp(0.0, 1.0));
            return Opacity(
              opacity: p.clamp(0, 1),
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: perspective(0.003)..rotateX((1 - p) * -math.pi / 2),
                child: Text(word[i], style: i == 0 ? style.copyWith(color: Tone.lime) : style),
              ),
            );
          }),
      ],
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.intensity, required this.lift});
  final double intensity, lift;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + 40 - lift * 60);
    canvas.drawCircle(
      c,
      size.shortestSide * 0.7,
      Paint()
        ..shader = RadialGradient(colors: [
          Tone.lime.withValues(alpha: 0.16 * intensity),
          Tone.lime.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: c, radius: size.shortestSide * 0.7)),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter o) => o.intensity != intensity || o.lift != lift;
}
