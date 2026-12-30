import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/sift_theme.dart';

/// Brand wordmark. [glow] adds the soft amber aura behind the star.
class SiftWordmark extends StatelessWidget {
  const SiftWordmark({super.key, this.height = 36, this.glow = true});

  static const asset = 'assets/brand/sift_wordmark.svg';
  static const flatAsset = 'assets/brand/sift_wordmark_flat.svg';

  /// Both files are cropped to viewBox "0 -268 540 276".
  static const aspect = 540 / 276;

  final double height;
  final bool glow;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        glow ? asset : flatAsset,
        height: height,
        width: height * aspect,
        semanticsLabel: 'SIFT',
      );
}

/// The brand's 4-point sparkle, filled with the radial gold trio.
class SparkleMark extends StatelessWidget {
  const SparkleMark({super.key, this.size = 24, this.color});

  final double size;

  /// Solid fill instead of the gold gradient.
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _SparklePainter(color),
      );
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color);
  final Color? color;

  /// Same curve as the star in the wordmark (control points at 0.24 r).
  static Path pathFor(Rect r) {
    final c = r.center;
    final h = r.width / 2;
    const k = 0.24;
    return Path()
      ..moveTo(c.dx, c.dy - h)
      ..quadraticBezierTo(c.dx + k * h, c.dy - k * h, c.dx + h, c.dy)
      ..quadraticBezierTo(c.dx + k * h, c.dy + k * h, c.dx, c.dy + h)
      ..quadraticBezierTo(c.dx - k * h, c.dy + k * h, c.dx - h, c.dy)
      ..quadraticBezierTo(c.dx - k * h, c.dy - k * h, c.dx, c.dy - h)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()..isAntiAlias = true;
    if (color != null) {
      paint.color = color!;
    } else {
      paint.shader = SiftGradients.goldRadial.createShader(rect);
    }
    canvas.drawPath(pathFor(rect), paint);
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color;
}

/// Soft amber light blobs drifting slowly behind content.
class AmbientGlow extends StatefulWidget {
  const AmbientGlow({super.key, this.intensity = 1});

  /// Multiplies the blob opacity (1 = the spec's 15%).
  final double intensity;

  @override
  State<AmbientGlow> createState() => _AmbientGlowState();
}

class _AmbientGlowState extends State<AmbientGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _GlowPainter(_drift, widget.intensity),
            size: Size.infinite,
          ),
        ),
      );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.t, this.intensity) : super(repaint: t);
  final Animation<double> t;
  final double intensity;

  // (x, y, radius) as fractions of width, plus a phase offset
  static const _blobs = [
    (0.15, 0.06, 0.75, 0.0, SiftColors.goldMid),
    (0.95, 0.22, 0.6, 0.33, SiftColors.glowAmber),
    (0.45, 0.62, 0.7, 0.66, SiftColors.goldMid),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final a = t.value * 2 * math.pi;
    for (final (x, y, r, phase, color) in _blobs) {
      final p = a + phase * 2 * math.pi;
      final center = Offset(
        size.width * (x + 0.06 * math.sin(p)),
        size.height * y + size.width * 0.05 * math.cos(p * 0.8),
      );
      final radius = size.width * r;
      final alpha = 0.15 * intensity;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.45),
            color.withValues(alpha: 0),
          ], stops: const [0, 0.45, 1])
              .createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.intensity != intensity;
}

/// Cream canvas with the ambient glow behind [child].
class SiftBackdrop extends StatelessWidget {
  const SiftBackdrop({super.key, required this.child, this.glow = 1});

  final Widget child;
  final double glow;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: SiftColors.canvas,
        child: Stack(
          fit: StackFit.expand,
          children: [AmbientGlow(intensity: glow), child],
        ),
      );
}

/// Frosted glass panel: 50% white, 20px blur, 60% white hairline,
/// warm ambient shadow.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = const BorderRadius.all(Radius.circular(SiftRadii.card)),
    this.fill = SiftColors.glassFill,
    this.blur = 10,
    this.shadow = SiftShadows.glass,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius radius;
  final Color fill;

  /// Flutter sigma; 10 ≈ CSS blur(20px).
  final double blur;
  final List<BoxShadow> shadow;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: shadow),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: radius,
              border: Border.all(color: SiftColors.glassStroke),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Shrinks its child to 98% while pressed.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: widget.enabled ? (_) => _set(true) : null,
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? 0.98 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// Signature radiant CTA: 135° gold gradient pill, espresso label.
/// Reserved for core execution steps and high-value conversions.
class RadiantButton extends StatelessWidget {
  const RadiantButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.height = 52,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return PressScale(
      enabled: enabled,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          gradient: enabled ? SiftGradients.gold : SiftGradients.solid(const Color(0x1F221A13)),
          shadows: enabled
              ? const [
                  BoxShadow(
                    color: Color(0x40F0AE4C),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: SiftColors.text,
            shadowColor: Colors.transparent,
            minimumSize: Size.fromHeight(height),
            textStyle: SiftText.titleSm.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

enum SiftStatus { success, pending, error }

/// Pill badge with a 6px status dot.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, required this.label});

  final SiftStatus status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (color, bgAlpha) = switch (status) {
      SiftStatus.success => (SiftColors.success, 0.12),
      SiftStatus.pending => (SiftColors.pending, 0.14),
      SiftStatus.error => (SiftColors.error, 0.12),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: color.withValues(alpha: bgAlpha),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: SiftText.labelMd.copyWith(color: color)),
        ],
      ),
    );
  }
}

class SiftNavItem {
  const SiftNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge,
  });
  final IconData icon;
  final IconData activeIcon;
  final String label;

  /// Live unread count shown as a badge (0 hides it).
  final ValueListenable<int>? badge;
}

/// Floating frosted pill nav with a large raised center action.
///
/// [items] are the side tabs, split evenly left/right of the center button.
/// Indexes count the center as its own tab: with four items the order is
/// item0, item1, center, item2, item3.
class SiftBottomNav extends StatelessWidget {
  const SiftBottomNav({
    super.key,
    required this.items,
    required this.index,
    required this.onSelect,
    this.centerLabel = 'Quick save',
    this.centerIcon,
    this.onCenterTap,
  });

  final List<SiftNavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final String centerLabel;

  /// Optional custom center icon (defaults to a gold [SparkleMark]).
  final IconData? centerIcon;

  /// When provided, tapping the center button triggers this action instead of
  /// switching to a middle tab, and [items] map directly to indices `0..n-1`.
  final VoidCallback? onCenterTap;

  static const barHeight = 68.0;
  static const centerSize = 62.0;

  /// How far the center button rises above the bar.
  static const lift = 18.0;

  @override
  Widget build(BuildContext context) {
    final mid = items.length ~/ 2;
    final hasCenterTab = onCenterTap == null;
    Widget slot(int itemIndex) {
      final tab = !hasCenterTab || itemIndex < mid ? itemIndex : itemIndex + 1;
      return Expanded(
        child: _NavSlot(
          item: items[itemIndex],
          active: index == tab,
          onTap: () => onSelect(tab),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: barHeight + lift,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: barHeight,
                child: GlassPanel(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  radius: const BorderRadius.all(Radius.circular(SiftRadii.pill)),
                  shadow: SiftShadows.floating,
                  fill: const Color(0xCCFFFFFF),
                  child: Row(
                    children: [
                      for (var i = 0; i < mid; i++) slot(i),
                      const SizedBox(width: centerSize + 10),
                      for (var i = mid; i < items.length; i++) slot(i),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                child: _CenterAction(
                  label: centerLabel,
                  icon: centerIcon,
                  active: hasCenterTab && index == mid,
                  onTap: onCenterTap ?? () => onSelect(mid),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({required this.item, required this.active, required this.onTap});
  final SiftNavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? SiftColors.text : SiftColors.textSecondary;
    final icon = Icon(
      active ? item.activeIcon : item.icon,
      size: 23,
      color: color,
    );
    return Semantics(
      key: ValueKey('nav-${item.label}'),
      button: true,
      selected: active,
      label: item.label,
      child: InkResponse(
        onTap: onTap,
        radius: 30,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Generous box + outer Positioned badge so "9+" never clips the bell icon
              SizedBox(
                width: 44,
                height: 28,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    icon,
                    if (item.badge != null)
                      Positioned(
                        right: 0,
                        top: -2,
                        child: ValueListenableBuilder<int>(
                          valueListenable: item.badge!,
                          builder: (context, n, _) => n == 0
                              ? const SizedBox.shrink()
                              : Container(
                                  constraints: const BoxConstraints(minWidth: 18),
                                  height: 17,
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  alignment: Alignment.center,
                                  decoration: const ShapeDecoration(
                                    shape: StadiumBorder(
                                      side: BorderSide(color: Colors.white, width: 1.5),
                                    ),
                                    color: SiftColors.goldDeep,
                                  ),
                                  child: Text(
                                    n > 9 ? '9+' : '$n',
                                    style: SiftText.labelSm.copyWith(
                                      fontSize: 9.5,
                                      height: 1,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SiftText.labelSm.copyWith(
                  fontSize: 10.5,
                  height: 1.15,
                  letterSpacing: 0.1,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? SiftColors.text : SiftColors.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: active ? 12 : 0,
                height: 2.5,
                decoration: BoxDecoration(
                  gradient: SiftGradients.gold,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Big espresso circle raised above the bar for the primary action.
class _CenterAction extends StatelessWidget {
  const _CenterAction({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    const size = SiftBottomNav.centerSize;
    return Semantics(
      key: const ValueKey('nav-center-action'),
      button: true,
      selected: active,
      label: label,
      child: Tooltip(
        message: label,
        child: PressScale(
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: size,
              height: size,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: active ? SiftGradients.gold : null,
                color: active ? null : SiftColors.canvas,
                boxShadow: [
                  BoxShadow(
                    color: SiftColors.glowAmber.withValues(alpha: active ? 0.55 : 0.35),
                    blurRadius: 22,
                    offset: const Offset(0, 6),
                  ),
                  const BoxShadow(
                    color: Color(0x33221A13),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Container(
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: Alignment(-0.3, -0.4),
                    radius: 1.0,
                    colors: [Color(0xFF3A2E24), SiftColors.text],
                  ),
                ),
                child: icon == null
                    ? const SparkleMark(size: 28)
                    : ShaderMask(
                        shaderCallback: (bounds) => SiftGradients.gold.createShader(bounds),
                        child: Icon(icon, size: 28, color: Colors.white),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
