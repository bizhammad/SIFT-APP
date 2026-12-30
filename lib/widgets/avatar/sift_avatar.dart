import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../theme/sift_theme.dart';

/// A user's avatar, from bundled artwork or the API.
///
/// Resolution order:
///   1. `assets/avatars/<id>.json`  (Lottie)
///   2. `assets/avatars/<id>.png`   (static)
///   3. [imageUrl] from GET /me/avatars (cached)
///   4. a coloured circle with [initial]
///
/// [animate] plays the idle loop. Use it only for large, featured avatars
/// (Profile header, the selected tile in the picker); small avatars stay
/// on their first frame. Reduced motion always shows the static frame.
class SiftAvatar extends StatelessWidget {
  const SiftAvatar({
    super.key,
    required this.id,
    this.size = 40,
    this.animate = false,
    this.imageUrl,
    this.initial,
    this.greyscale = false,
  });

  final String id;
  final double size;
  final bool animate;
  final String? imageUrl;
  final String? initial;

  /// Locked avatars are shown in greyscale.
  final bool greyscale;

  static const _dir = 'assets/avatars';

  @override
  Widget build(BuildContext context) {
    final still = !animate || MediaQuery.disableAnimationsOf(context);
    // each layer falls back to the next when its file is missing
    Widget art = Lottie.asset(
      '$_dir/$id.json',
      animate: !still,
      repeat: true,
      frameRate: FrameRate.composition,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Image.asset(
        '$_dir/$id.png',
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _network(),
      ),
    );
    if (greyscale) {
      art = ColorFiltered(colorFilter: _greyscale, child: art);
    }
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: greyscale
              ? SiftColors.outlineVariant.withValues(alpha: 0.5)
              : SiftColors.goldHighlight.withValues(alpha: 0.75),
        ),
        child: ClipOval(
          child: Padding(padding: EdgeInsets.all(size * 0.06), child: art),
        ),
      ),
    );
  }

  Widget _network() {
    final url = imageUrl;
    if (url == null || url.isEmpty) return _initialCircle();
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 150),
      errorWidget: (_, _, _) => _initialCircle(),
      placeholder: (_, _) => _initialCircle(),
    );
  }

  Widget _initialCircle() => Center(
        child: Text(
          (initial == null || initial!.isEmpty) ? '?' : initial!,
          style: SiftText.headlineSm.copyWith(
            fontSize: size * 0.42,
            height: 1,
            color: SiftColors.goldDeep,
          ),
        ),
      );

  static const _greyscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 0.55, 0,
  ]);
}

/// Plays a short "pop" (0.9 → 1.05 → 1.0) and draws a gold ring around
/// [child] whenever [trigger] changes, e.g. after picking a new avatar.
class AvatarPop extends StatefulWidget {
  const AvatarPop({
    super.key,
    required this.trigger,
    required this.child,
    this.ringWidth = 3,
    this.showRing = true,
  });

  final Object trigger;
  final Widget child;
  final double ringWidth;

  /// Keep the ring after the animation (selected state).
  final bool showRing;

  @override
  State<AvatarPop> createState() => _AvatarPopState();
}

class _AvatarPopState extends State<AvatarPop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );

  static final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.05).chain(CurveTween(curve: Curves.easeOut)), weight: 45),
    TweenSequenceItem(tween: Tween(begin: 1.05, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 55),
  ]);

  @override
  void didUpdateWidget(AvatarPop old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => CustomPaint(
        foregroundPainter: widget.showRing
            ? _RingPainter(progress: Curves.easeOutCubic.transform(_c.value), width: widget.ringWidth)
            : null,
        child: Transform.scale(scale: _scale.transform(_c.value), child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.width});
  final double progress;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..shader = SiftGradients.gold.createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.width != width;
}
