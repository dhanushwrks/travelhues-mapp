import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/hue/hue_kit.dart';

/// Shows [Splash] while [load] gets the app ready, then fades into it. The
/// phone's own start screen has the same red and the same mark in the same
/// place, so the two look like one.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.load});
  final Future<Widget> Function() load;

  /// Long enough to be read, also when the phone is quick.
  static const least = Duration(milliseconds: 1500);
  static const leastStill = Duration(milliseconds: 700);

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final _leaving = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  Widget? _app;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final still = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    final (app, _) = await (
      widget.load(),
      Future<void>.delayed(still ? SplashGate.leastStill : SplashGate.least),
    ).wait;
    if (!mounted) return;
    setState(() => _app = app);
    // Its first page is drawn before the splash lets go.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _leaving.forward();
    if (mounted) setState(() => _gone = true);
  }

  @override
  void dispose() {
    _leaving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (_app case final app?)
          KeyedSubtree(key: const ValueKey('app'), child: app),
        if (!_gone)
          IgnorePointer(
            key: const ValueKey('splash'),
            child: FadeTransition(
              opacity: ReverseAnimation(_leaving),
              child: const Splash(),
            ),
          ),
      ],
    ),
  );
}

/// The mark on red: its three dots hop one after the other, and the tagline
/// comes in under it.
class Splash extends StatefulWidget {
  const Splash({super.key});

  /// As wide as the mark on the phone's own start screen, see
  /// `res/drawable/splash_mark.xml` and `values-v31/styles.xml`.
  static const markSize = 132.0;
  static const tagline = 'Your complete travel partner';

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with TickerProviderStateMixin {
  late final _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final _words = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _dots.stop();
      _words.value = 1;
    } else if (!_dots.isAnimating) {
      _dots.repeat();
      _words.forward();
    }
  }

  @override
  void dispose() {
    _dots.dispose();
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = CurvedAnimation(
      parent: _words,
      curve: const Interval(0.25, 1, curve: Curves.easeOut),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Semantics(
        label: 'Travelhues. ${Splash.tagline}',
        excludeSemantics: true,
        // Nothing above it sets how words look.
        child: DefaultTextStyle(
          style: const TextStyle(),
          child: ColoredBox(
            color: Hue.brand,
            child: Stack(
              children: [
                Center(
                  child: CustomPaint(
                    size: const Size.square(Splash.markSize),
                    painter: _MarkPainter(_dots),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, 0.72),
                  child: FadeTransition(
                    opacity: words,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, 0.35),
                        end: Offset.zero,
                      ).animate(words),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Travelhues',
                              textAlign: TextAlign.center,
                              style: Hue.display(28, color: Colors.white),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              Splash.tagline,
                              textAlign: TextAlign.center,
                              style: Hue.body(15, color: Colors.white),
                            ),
                          ],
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
    );
  }
}

/// `assets/brand/travelhues-mark.png` without its red square, drawn so that
/// the dots can move. In the measures of that picture: 512 by 512.
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.time) : super(repaint: time);
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 512);
    final white = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromLTRBR(159, 85, 237, 352, const Radius.circular(39)),
      white,
    );
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        198,
        163,
        319,
        241,
        topRight: const Radius.circular(39),
        bottomRight: const Radius.circular(39),
      ),
      white,
    );
    // Where each dot rests, and how high it hops: the first has the letter
    // right above it.
    for (final (i, (x, high)) in const [
      (188.0, 12.0),
      (256.0, 26.0),
      (325.0, 36.0),
    ].indexed) {
      // Each dot starts a little after the one before it, then all rest.
      final at = ((time.value - i * 0.14) / 0.4).clamp(0.0, 1.0);
      final hop = math.sin(at * math.pi) * high;
      canvas.drawCircle(Offset(x, 398 - hop), 29, white);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}
