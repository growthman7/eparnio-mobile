import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/widgets/logo_mark.dart';
import '../theme/tokens.dart';

/// Shared 3D helpers. Flutter's Transform applies full 4x4 matrices; a perspective
/// entry turns them into real depth.
Matrix4 perspective([double depth = 0.0012]) => Matrix4.identity()..setEntry(3, 2, depth);

bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// A coin with real thickness: N stacked discs, painted far-to-near depending on which face is visible.
/// The rim alternates two tones, like the reeding on a real coin.
class Coin3D extends StatelessWidget {
  const Coin3D({
    super.key,
    required this.size,
    this.rotY = 0,
    this.rotX = 0,
    this.growth = 1,
    this.thickness,
    this.cut = Tone.bg,
    this.layers = 16,
  });
  final double size, rotY, rotX, growth;
  final double? thickness;
  final Color cut;
  final int layers;

  @override
  Widget build(BuildContext context) {
    final t = thickness ?? size * 0.11;
    final frontVisible = math.cos(rotY) * math.cos(rotX) >= 0;
    final sheen = math.sin(rotY + rotX) * 0.9;
    final children = <Widget>[];
    for (var i = 0; i < layers; i++) {
      // i = 0 is the back face (z = -t/2, away from the viewer), i = layers-1 is the front face (z = +t/2).
      final z = -t / 2 + t * i / (layers - 1);
      Widget face;
      if (i == layers - 1) {
        face = CustomPaint(painter: LogoPainter(coin: Tone.lime, cut: cut, growth: growth, sheen: sheen));
      } else if (i == 0) {
        face = CustomPaint(painter: LogoPainter(coin: Tone.limeDeep, cut: cut, growth: growth, mirror: true));
      } else {
        // The mark's coin is 208/256 of its box; rim discs match it exactly.
        face = FractionallySizedBox(
          widthFactor: 208 / 256,
          heightFactor: 208 / 256,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (i % 2 == 0) ? const Color(0xFF7E9E14) : const Color(0xFF65800E),
            ),
          ),
        );
      }
      children.add(Transform(
        alignment: Alignment.center,
        transform: perspective()
          ..rotateX(rotX)
          ..rotateY(rotY)
          ..translateByDouble(0.0, 0.0, z, 1.0),
        child: SizedBox.square(dimension: size, child: face),
      ));
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(alignment: Alignment.center, children: frontVisible ? children : children.reversed.toList()),
    );
  }
}

/// Tilts its child toward the pointer/finger with a moving light, and floats gently when idle.
class Tilt3D extends StatefulWidget {
  const Tilt3D({super.key, required this.child, this.maxAngle = 0.16, this.float = true, this.light = true, this.radius = Radii.card});
  final Widget child;
  final double maxAngle, radius;
  final bool float, light;
  @override
  State<Tilt3D> createState() => _Tilt3DState();
}

class _Tilt3DState extends State<Tilt3D> with TickerProviderStateMixin {
  late final _idle = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  late final _release = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  Offset _target = Offset.zero, _from = Offset.zero;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _release.addListener(() => setState(() {}));
  }

  void _track(Offset local, Size size) {
    setState(() {
      _active = true;
      _target = Offset((local.dx / size.width - 0.5) * 2, (local.dy / size.height - 0.5) * 2);
    });
  }

  void _end() {
    _from = _target;
    _active = false;
    _release.forward(from: 0);
  }

  @override
  void dispose() {
    _idle.dispose();
    _release.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight.isFinite ? c.maxHeight : 200);
      return MouseRegion(
        onHover: (e) => _track(e.localPosition, size),
        onExit: (_) => _end(),
        child: GestureDetector(
          onPanDown: (d) => _track(d.localPosition, size),
          onPanUpdate: (d) => _track(d.localPosition, size),
          onPanEnd: (_) => _end(),
          onPanCancel: _end,
          child: AnimatedBuilder(
            animation: _idle,
            builder: (context, child) {
              var p = _active ? _target : Offset.lerp(_from, Offset.zero, Motion.spring.transform(_release.value))!;
              if (!_active && widget.float && !still) {
                final a = _idle.value * 2 * math.pi;
                p += Offset(math.sin(a) * 0.18, math.cos(a) * 0.12);
              }
              if (still) p = Offset.zero;
              return Transform(
                alignment: Alignment.center,
                transform: perspective()
                  ..rotateX(-p.dy * widget.maxAngle)
                  ..rotateY(p.dx * widget.maxAngle),
                child: !widget.light ? child : Stack(children: [
                  child!,
                  // Specular light following the tilt.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(widget.radius),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(p.dx, p.dy),
                              radius: 1.1,
                              colors: [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              );
            },
            child: widget.child,
          ),
        ),
      );
    });
  }
}

/// Entrance where content swings up from a tilted plane (rotateX), staggered by [index].
class FlipIn extends StatefulWidget {
  const FlipIn({super.key, required this.child, this.index = 0, this.axis = Axis.horizontal});
  final Widget child;
  final int index;
  final Axis axis;
  @override
  State<FlipIn> createState() => _FlipInState();
}

class _FlipInState extends State<FlipIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 45 * widget.index.clamp(0, 12)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Motion.outExpo.transform(_c.value);
        final m = perspective(0.002);
        if (widget.axis == Axis.horizontal) {
          m.rotateX((1 - t) * 1.1);
        } else {
          m.rotateY((1 - t) * -0.9);
        }
        return Opacity(
          opacity: Curves.easeOut.transform((_c.value * 2).clamp(0, 1)),
          child: Transform(
            alignment: widget.axis == Axis.horizontal ? Alignment.topCenter : Alignment.centerLeft,
            transform: m..translateByDouble(0.0, (1 - t) * 24, 0.0, 1.0),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Page transition: the new page swings in like a door on a vertical hinge while the old one recedes.
class DoorRoute<T> extends PageRouteBuilder<T> {
  DoorRoute(Widget page)
      : super(
          transitionDuration: const Duration(milliseconds: 620),
          reverseTransitionDuration: const Duration(milliseconds: 420),
          pageBuilder: (_, __, ___) => page,
          transitionsBuilder: (context, anim, secondary, child) {
            if (reduceMotion(context)) return FadeTransition(opacity: anim, child: child);
            return AnimatedBuilder(
              animation: Listenable.merge([anim, secondary]),
              builder: (context, child) {
                final t = Motion.outExpo.transform(anim.value);
                final s = Curves.easeOut.transform(secondary.value);
                final m = perspective(0.0015)
                  ..translateByDouble(0.0, 0.0, s * 120, 1.0)
                  ..rotateY((1 - t) * -0.55 + s * 0.12);
                return Opacity(
                  opacity: anim.value.clamp(0, 1),
                  child: Transform(alignment: Alignment.centerRight, transform: m, child: child),
                );
              },
              child: child,
            );
          },
        );
}

/// Carousel where off-centre pages rotate away in depth (cover-flow).
class Carousel3D extends StatefulWidget {
  const Carousel3D({super.key, required this.items, this.height = 210, this.onPage});
  final List<Widget> items;
  final double height;
  final ValueChanged<int>? onPage;
  @override
  State<Carousel3D> createState() => _Carousel3DState();
}

class _Carousel3DState extends State<Carousel3D> {
  final _pc = PageController(viewportFraction: 0.86);

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: PageView.builder(
        controller: _pc,
        itemCount: widget.items.length,
        onPageChanged: widget.onPage,
        itemBuilder: (context, i) => AnimatedBuilder(
          animation: _pc,
          builder: (context, child) {
            final page = _pc.hasClients && _pc.position.haveDimensions ? _pc.page! : 0.0;
            final d = (i - page).clamp(-1.5, 1.5);
            return Transform(
              alignment: d > 0 ? Alignment.centerLeft : Alignment.centerRight,
              transform: perspective(0.0016)
                ..translateByDouble(0.0, 0.0, d.abs() * 90, 1.0)
                ..rotateY(-d * 0.7),
              child: Opacity(opacity: (1 - d.abs() * 0.45).clamp(0, 1), child: child),
            );
          },
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: widget.items[i]),
        ),
      ),
    );
  }
}

/// Number that rolls each digit on a 3D drum when the value changes.
class RollingAmount extends StatelessWidget {
  const RollingAmount(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(text),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Motion.outExpo,
      builder: (context, t, _) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          for (var i = 0; i < text.length; i++)
            Builder(builder: (context) {
              final local = ((t * 1.6) - i * 0.05).clamp(0.0, 1.0);
              return Transform(
                alignment: Alignment.center,
                transform: perspective(0.004)..rotateX((1 - local) * math.pi / 2),
                child: Opacity(opacity: local, child: Text(text[i], style: style)),
              );
            }),
        ],
      ),
    );
  }
}
