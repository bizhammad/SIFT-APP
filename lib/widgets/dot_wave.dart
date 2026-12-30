import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/splash_dots.dart';
import '../theme/sift_theme.dart';

/// Paints the SIFT gold dot wave.
/// - [intro] 0→1: dots grow in row by row, bottom first
/// - [loop] 0→1 repeating: a soft shimmer ripples out from the bottom center
/// - [shimmer] 0→1: strength of that ripple (lets it fade in, never "pop")
class DotWavePainter extends CustomPainter {
  DotWavePainter({
    required this.intro,
    required this.loop,
    required this.shimmer,
  }) : super(repaint: Listenable.merge([intro, loop, shimmer]));

  final Animation<double> intro;
  final Animation<double> loop;
  final Animation<double> shimmer;

  static final int _count = kSplashDots.length ~/ 3;
  static final List<double> _delay = List.generate(_count, (i) {
    final y = kSplashDots[i * 3 + 1];
    final x = kSplashDots[i * 3];
    // bottom rows first, slight left-to-right drift
    return 0.45 * (1 - y / kDotCanvasH) + 0.08 * (x / kDotCanvasW);
  });
  static final List<double> _dist = List.generate(_count, (i) {
    final dx = kSplashDots[i * 3] - kDotCanvasW / 2;
    final dy = kSplashDots[i * 3 + 1] - kDotCanvasH;
    return math.sqrt(dx * dx + dy * dy) / kDotCanvasH;
  });

  final Paint _paint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    // "cover" the area, anchored to the bottom center
    final scale = math.max(size.width / kDotCanvasW, size.height / kDotCanvasH);
    final dx = (size.width - kDotCanvasW * scale) / 2;
    final dy = size.height - kDotCanvasH * scale;

    final it = intro.value;
    final lt = loop.value;
    final amp = shimmer.value;

    for (var i = 0; i < _count; i++) {
      final p = ((it - _delay[i]) / 0.4).clamp(0.0, 1.0);
      if (p == 0) continue;

      var r = kSplashDots[i * 3 + 2] * Curves.easeOutCubic.transform(p);
      var color = SiftColors.goldMid.withValues(alpha: p * 0.85);

      if (amp > 0) {
        final s = math.sin(2 * math.pi * (_dist[i] * 1.6 - lt));
        r *= 1 + 0.12 * s * amp;
        final glow = math.pow(math.max(0.0, s), 4).toDouble() * 0.5 * amp;
        color = Color.lerp(color, SiftColors.goldDeep, glow)!;
      }

      _paint.color = color;
      canvas.drawCircle(
        Offset(
          dx + kSplashDots[i * 3] * scale,
          dy + kSplashDots[i * 3 + 1] * scale,
        ),
        math.max(r, 0) * scale,
        _paint,
      );
    }
  }

  @override
  bool shouldRepaint(DotWavePainter old) => false; // driven by repaint
}

/// Fully-formed dot wave with a slow, endless shimmer. Used behind the
/// welcome screen so it feels continuous with the splash.
class AmbientDotWave extends StatefulWidget {
  const AmbientDotWave({super.key});

  @override
  State<AmbientDotWave> createState() => _AmbientDotWaveState();
}

class _AmbientDotWaveState extends State<AmbientDotWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: DotWavePainter(
          intro: kAlwaysCompleteAnimation,
          loop: _loop,
          shimmer: const AlwaysStoppedAnimation(0.7),
        ),
      ),
    );
  }
}
