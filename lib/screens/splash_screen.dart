import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/sift_theme.dart';

/// Must match `flutter_native_splash.color` in pubspec.yaml so the OS launch
/// screen hands over to this one without a color jump.
const splashBackground = SiftColors.canvas;

const _glow = SiftColors.glowAmber;
const _highlight = SiftColors.goldHighlight;
const _logoAsset = 'assets/brand/sift_wordmark_flat.svg';

// The wordmark is cropped to viewBox "0 -268 540 276".
const _logoAspect = 540 / 276;

/// The wordmark's star on its own, in the same viewBox, so a blurred copy
/// lines up exactly with the star in the logo.
const _starSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -268 540 276">'
    '<path fill="#ffffff" d="M238.95,-246.52 Q247.91,-218.14 276.29,-209.18 '
    'Q247.91,-200.22 238.95,-171.85 Q229.99,-200.22 201.61,-209.18 '
    'Q229.99,-218.14 238.95,-246.52Z"/></svg>';

/// SIFT splash
///
///   0      – 900ms   intro: halo fades in, logo fades + settles in
///   ~550ms –         loop: star glow breathes, halo breathes,
///                    one light sweep across the logo per cycle
///   ≥2400ms          leave as soon as [resolveNext] is done
///   +1000ms          next screen revealed by a gold ^ wipe from the bottom
///
/// With "reduce motion" on, the final frame is shown (glow steady, no sweep)
/// and the next screen cross-fades in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.resolveNext,
    required this.fallback,
  });

  /// Startup work (restore session, prefs) that decides where to go next.
  /// Runs in parallel with the intro; the splash waits for it.
  final Future<Widget> Function() resolveNext;

  /// Screen to show if [resolveNext] throws, so the user is never stuck here.
  final Widget Function() fallback;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const _minDisplay = Duration(milliseconds: 2400);
  static const _loopStart = 0.6; // fraction of intro when the loop kicks in

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  late final Animation<double> _haloIn = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
  );
  late final Animation<double> _logoIn = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.15, 1.0, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _logoScale =
      Tween(begin: 0.92, end: 1.0).animate(_logoIn);

  late final Future<Widget> _next = _resolveNext();
  bool _started = false;
  bool _leaving = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    // Start startup work right away so it overlaps the animation.
    _next.ignore();
    _intro.addListener(_maybeStartLoop);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Decode the logo before it fades in so it never pops in late.
    const loader = SvgAssetLoader(_logoAsset);
    svg.cache
        .putIfAbsent(loader.cacheKey(null), () => loader.loadBytes(null))
        .ignore();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _run();
  }

  Future<Widget> _resolveNext() async {
    try {
      return await widget.resolveNext();
    } catch (e, s) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: e,
        stack: s,
        library: 'sift splash',
        context: ErrorDescription('while resolving the screen after splash'),
      ));
      return widget.fallback();
    }
  }

  void _maybeStartLoop() {
    if (_intro.value >= _loopStart && !_loop.isAnimating) {
      _intro.removeListener(_maybeStartLoop);
      _loop.repeat();
    }
  }

  Future<void> _run() async {
    if (_reduceMotion) {
      _intro.removeListener(_maybeStartLoop);
      _intro.value = 1;
      // peak of the breathing cycle: glow fully on, sweep off-logo
      _loop.value = 0.5;
      await Future.wait<void>([
        Future<void>.delayed(const Duration(milliseconds: 900)),
        _next,
      ]);
    } else {
      await Future.wait<void>([
        Future<void>.delayed(_minDisplay),
        _next,
        _intro.forward().orCancel.catchError((_) {}),
      ]);
    }
    if (!mounted || _leaving) return;
    _leaving = true;
    final next = await _next;
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      _reduceMotion
          ? PageRouteBuilder<void>(
              transitionDuration: const Duration(milliseconds: 300),
              pageBuilder: (_, _, _) => next,
              transitionsBuilder: (_, a, _, child) =>
                  FadeTransition(opacity: a, child: child),
            )
          : ChevronRevealRoute<void>(page: next),
    );
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // About half the shorter side, capped, so the mark reads as branding
    // rather than filling the screen on phones, tablets and landscape alike.
    final logoW = math.min(size.shortestSide * 0.52, 260.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: splashBackground,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: splashBackground,
        body: Semantics(
          label: 'SIFT',
          image: true,
          child: Center(
            child: SizedBox(
              width: logoW,
              child: AspectRatio(
                aspectRatio: _logoAspect,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // soft glow behind the whole logo
                    Positioned(
                      left: -logoW * 0.55,
                      right: -logoW * 0.55,
                      top: -logoW * 0.45,
                      bottom: -logoW * 0.45,
                      child: FadeTransition(
                        opacity: _haloIn,
                        child: _Halo(loop: _loop),
                      ),
                    ),
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: FadeTransition(
                          opacity: _logoIn,
                          child: ScaleTransition(
                            scale: _logoScale,
                            child: _AnimatedLogo(
                              loop: _loop,
                              width: logoW,
                              sweep: !_reduceMotion,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Breathing value for a loop position: 0 at t = 0, 1 at t = 0.5.
/// Starts at the dim point so the glow eases in instead of jumping.
double _breath(double t) => 0.5 - 0.5 * math.cos(t * 2 * math.pi);

/// Warm oval halo behind the logo.
class _Halo extends StatelessWidget {
  const _Halo({required this.loop});
  final Animation<double> loop;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, _) {
          final b = _breath(loop.value);
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.5,
                colors: [
                  _glow.withValues(alpha: 0.18 + 0.10 * b),
                  _glow.withValues(alpha: 0.06 + 0.04 * b),
                  _glow.withValues(alpha: 0),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Logo with a star-shaped glow behind the star and one light sweep
/// across the logo per loop.
class _AnimatedLogo extends StatelessWidget {
  const _AnimatedLogo({
    required this.loop,
    required this.width,
    required this.sweep,
  });

  final Animation<double> loop;
  final double width;
  final bool sweep;

  @override
  Widget build(BuildContext context) {
    // Built once; only opacity, blur and the shader change per frame.
    const logo = SvgPicture(SvgAssetLoader(_logoAsset), fit: BoxFit.contain);
    final outerStar = SvgPicture.string(
      _starSvg,
      fit: BoxFit.contain,
      colorFilter: const ColorFilter.mode(_glow, BlendMode.srcIn),
    );
    final innerStar = SvgPicture.string(
      _starSvg,
      fit: BoxFit.contain,
      colorFilter: const ColorFilter.mode(_highlight, BlendMode.srcIn),
    );

    return AnimatedBuilder(
      animation: loop,
      child: logo,
      builder: (context, logo) {
        final t = loop.value;
        final b = _breath(t);

        // sweep crosses during the first 55% of each cycle, then rests
        final s = Curves.easeInOutSine.transform((t / 0.55).clamp(0.0, 1.0));
        final slide = lerpDouble(-1.2, 1.2, s)!;

        Widget glow(Widget star, double sigma, double opacity) =>
            Positioned.fill(
              child: Opacity(
                opacity: opacity,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: sigma,
                    sigmaY: sigma,
                    tileMode: TileMode.decal,
                  ),
                  child: star,
                ),
              ),
            );

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // wide amber bloom + tight bright core, both star-shaped
            glow(outerStar, width * (0.030 + 0.012 * b), 0.45 + 0.55 * b),
            glow(innerStar, width * 0.010, 0.25 + 0.6 * b),
            Positioned.fill(
              child: sweep
                  ? ShaderMask(
                      blendMode: BlendMode.srcATop,
                      shaderCallback: (bounds) => LinearGradient(
                        begin: const Alignment(-1, -0.4),
                        end: const Alignment(1, 0.4),
                        colors: [
                          SiftColors.goldMid.withValues(alpha: 0),
                          SiftColors.goldMid.withValues(alpha: 0.9),
                          SiftColors.goldMid.withValues(alpha: 0),
                        ],
                        stops: const [0.38, 0.5, 0.62],
                        transform: _SlideGradient(slide),
                      ).createShader(bounds),
                      child: logo,
                    )
                  : logo!,
            ),
          ],
        );
      },
    );
  }
}

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.percent);
  final double percent;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * percent, 0, 0);
}

/// Route that reveals the new page behind a gold ^ shaped band
/// rising from the bottom of the screen.
class ChevronRevealRoute<T> extends PageRouteBuilder<T> {
  ChevronRevealRoute({
    required Widget page,
    Gradient gradient = SiftGradients.gold,
  })
      : super(
          transitionDuration: const Duration(milliseconds: 1000),
          reverseTransitionDuration: const Duration(milliseconds: 300),
          pageBuilder: (_, _, _) => page,
          transitionsBuilder: (context, animation, _, child) {
            return LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final h = c.maxHeight;
                final depth = w * 0.35; // how pointy the ^ is
                final band = h * 0.30; // thickness of the gold band

                return AnimatedBuilder(
                  animation: animation,
                  child: child,
                  builder: (context, child) {
                    final v = animation.value;
                    if (v >= 1) return child!;
                    final t = Curves.easeInOutCubic.transform(v);
                    // peak travels from below the screen to above it,
                    // so the page is fully revealed at t = 1
                    final front = lerpDouble(h, -(depth + band), t)!;

                    return Stack(
                      children: [
                        ClipPath(
                          clipper: _BelowChevron(front + band, depth),
                          child: child,
                        ),
                        IgnorePointer(
                          child: CustomPaint(
                            size: Size(w, h),
                            painter: _ChevronBand(front, depth, band, gradient),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
}

/// Region below a ^ shaped edge whose peak is at y = [peakY].
class _BelowChevron extends CustomClipper<Path> {
  _BelowChevron(this.peakY, this.depth);
  final double peakY;
  final double depth;

  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, peakY + depth)
    ..lineTo(s.width / 2, peakY)
    ..lineTo(s.width, peakY + depth)
    ..lineTo(s.width, s.height + depth)
    ..lineTo(0, s.height + depth)
    ..close();

  @override
  bool shouldReclip(_BelowChevron old) =>
      old.peakY != peakY || old.depth != depth;
}

class _ChevronBand extends CustomPainter {
  _ChevronBand(this.front, this.depth, this.band, this.gradient);
  final double front;
  final double depth;
  final double band;
  final Gradient gradient;

  @override
  void paint(Canvas canvas, Size s) {
    final cx = s.width / 2;
    final path = Path()
      ..moveTo(0, front + depth)
      ..lineTo(cx, front)
      ..lineTo(s.width, front + depth)
      ..lineTo(s.width, front + depth + band)
      ..lineTo(cx, front + band)
      ..lineTo(0, front + depth + band)
      ..close();
    canvas.drawPath(
      path,
      Paint()..shader = gradient.createShader(path.getBounds()),
    );
  }

  @override
  bool shouldRepaint(_ChevronBand old) =>
      old.front != front ||
      old.depth != depth ||
      old.band != band ||
      old.gradient != gradient;
}
