import 'dart:math' as math;
import 'dart:ui';

/// WCAG 2.x contrast ratio. 1 means the colours match, 21 is black on white.
double contrastRatio(Color foreground, Color background) {
  final a = _luminance(foreground);
  final b = _luminance(background);
  final hi = math.max(a, b);
  final lo = math.min(a, b);
  return (hi + 0.05) / (lo + 0.05);
}

double _luminance(Color color) {
  final r = _linear(_byte(color.r) / 255);
  final g = _linear(_byte(color.g) / 255);
  final b = _linear(_byte(color.b) / 255);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// Flutter 3.27+ stores channels in 0–1. Older values were 0–255.
int _byte(double channel) => (channel <= 1 ? channel * 255 : channel).round();

double _linear(double channel) {
  if (channel <= 0.04045) return channel / 12.92;
  return math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}
