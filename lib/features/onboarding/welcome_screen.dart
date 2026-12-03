import 'package:flutter/material.dart';

import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/logo_mark.dart';
import '../../shared/widgets/ui.dart';
import 'auth_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: Space.lg),
            const Row(children: [
              LogoMark(size: 30),
              SizedBox(width: 10),
              Text('eparnio', style: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -0.6)),
            ]),
            Expanded(child: Center(child: _CardStack(width: w - Space.xl * 2))),
            FlipIn(
              index: 1,
              child: Text('Maîtrisez votre argent.', style: tt(context).displayMedium!.copyWith(fontSize: 31)),
            ),
            FlipIn(
              index: 2,
              child: Text('Construisez votre avenir.', style: tt(context).displayMedium!.copyWith(color: Tone.lime, fontSize: 31)),
            ),
            const SizedBox(height: Space.md),
            FlipIn(
              index: 3,
              child: Text(
                'Suivez vos comptes Mobile Money, banque et espèces, et sachez avant d\'acheter si c\'est raisonnable.',
                style: tt(context).bodyLarge!.copyWith(color: Tone.muted),
              ),
            ),
            const SizedBox(height: Space.xxl),
            FilledButton(
              onPressed: () => Navigator.of(context).push(DoorRoute(const AuthScreen(signUp: true))),
              child: const Text('Créer mon compte'),
            ),
            const SizedBox(height: Space.sm),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(DoorRoute(const AuthScreen(signUp: false))),
                child: const Text('J\'ai déjà un compte'),
              ),
            ),
            const SizedBox(height: Space.md),
          ]),
        ),
      ),
    );
  }
}

/// Three cards fanned in depth; the front one tilts with the finger.
class _CardStack extends StatelessWidget {
  const _CardStack({required this.width});
  final double width;
  @override
  Widget build(BuildContext context) {
    final cw = width.clamp(0, 360).toDouble();
    final ch = cw * 0.6;
    // Cards behind peek out above the front one, slightly smaller, like a wallet stack.
    Widget back(double dy, double scale, Color c) => Transform.translate(
          offset: Offset(0, dy),
          child: Transform.scale(
            scale: scale,
            child: Container(
              width: cw,
              height: ch,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(Radii.card),
                boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 30, offset: Offset(0, 16))],
              ),
            ),
          ),
        );
    return SizedBox(
      height: ch + 80,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        back(-44, 0.84, Tone.surfaceHigh),
        back(-22, 0.92, Tone.line),
        Tilt3D(
          maxAngle: 0.22,
          child: Transform(
            alignment: Alignment.center,
            transform: perspective()..rotateX(0.18),
            child: Container(
              width: cw,
              height: ch,
              padding: const EdgeInsets.all(Space.xl),
              decoration: BoxDecoration(
                color: Tone.lime,
                borderRadius: BorderRadius.circular(Radii.card),
                boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 34, offset: Offset(0, 22))],
              ),
              child: Stack(children: [
                Positioned(
                  right: -cw * 0.18,
                  top: -ch * 0.35,
                  child: Container(
                    width: cw * 0.62,
                    height: cw * 0.62,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x14000000)),
                  ),
                ),
                const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    LogoMark(size: 26, coin: Tone.onLime, cut: Tone.lime),
                    SizedBox(width: 8),
                    Text('Solde réel', style: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, fontSize: 16, color: Tone.onLime)),
                  ]),
                  Spacer(),
                  Text('Objectif moto · 49 %',
                      style: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xAA10140A))),
                  SizedBox(height: 4),
                  Text('1 147 500 FCFA',
                      style: TextStyle(
                          fontFamily: 'Manrope', fontWeight: FontWeight.w800, fontSize: 30, letterSpacing: -1, color: Tone.onLime)),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
