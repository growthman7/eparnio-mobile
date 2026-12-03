/// Money is always an `int` in the currency's minor unit. XOF has no minor unit.
/// Never use double for amounts (spec §7).
library;

const _nbsp = '\u202F';

String groupDigits(int value) {
  final s = value.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(_nbsp);
    b.write(s[i]);
  }
  return b.toString();
}

/// 1250000 -> "1 250 000 FCFA". [signed] adds "+" for positive values.
String fcfa(int value, {bool signed = false, bool unit = true}) {
  final sign = value < 0 ? '−' : (signed && value > 0 ? '+' : '');
  return '$sign${groupDigits(value)}${unit ? ' FCFA' : ''}';
}

/// Compact form for charts and tight spaces: 1,2 M / 350 k.
String fcfaCompact(int value) {
  final v = value.abs();
  final sign = value < 0 ? '−' : '';
  if (v >= 1000000) {
    final tenths = (v * 10 ~/ 1000000);
    final s = tenths % 10 == 0 ? '${tenths ~/ 10}' : '${tenths ~/ 10},${tenths % 10}';
    return '$sign$s M';
  }
  if (v >= 1000) return '$sign${v ~/ 1000} k';
  return '$sign$v';
}

/// Parses user input ("150 000", "150000") into an int, or null.
int? parseAmount(String input) {
  final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty || digits.length > 15) return null;
  return int.parse(digits);
}

/// Integer percentage, floor, clamped 0..999.
int pct(int part, int whole) => whole <= 0 ? 0 : (part * 100 ~/ whole).clamp(0, 999);
