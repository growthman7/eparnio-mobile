import 'package:flutter/material.dart';

/// EPARNIO palette: near-black with a green undertone, graphite surfaces, one lime accent.
abstract final class Tone {
  static const bg = Color(0xFF0A0B08);
  static const surface = Color(0xFF15170F);
  static const surfaceHigh = Color(0xFF1E2117);
  static const line = Color(0xFF2A2E22);
  static const lime = Color(0xFFC6F432);
  static const limeDeep = Color(0xFF9BC21C);
  static const onLime = Color(0xFF10140A);
  static const text = Color(0xFFF2F5EA);
  static const muted = Color(0xFF9DA38F);
  static const faint = Color(0xFF6B705F);
  static const danger = Color(0xFFFF6B5A);
  static const warn = Color(0xFFF5A524);

  // Category hues, used only as small accents (icon bubbles, progress fills).
  static const indigo = Color(0xFF7472F7);
  static const leaf = Color(0xFF6FD35A);
  static const amber = Color(0xFFF59E2E);
  static const sky = Color(0xFF4F9BF7);
  static const rose = Color(0xFFF06AA4);
  static const teal = Color(0xFF36C9B4);
}

abstract final class Space {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 20.0, xxl = 28.0, huge = 40.0;
}

abstract final class Radii {
  static const card = 28.0, tile = 22.0, chip = 999.0, field = 18.0;
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 180);
  static const base = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 620);
  static const outExpo = Cubic(0.16, 1, 0.3, 1);
  static const spring = Cubic(0.34, 1.36, 0.64, 1);
}
