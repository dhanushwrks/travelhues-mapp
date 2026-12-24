import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

/// How things move: short, soft and never in the way. Everything stands still
/// when the phone asks for less motion.
abstract final class HueMotion {
  static const quick = Duration(milliseconds: 180);
  static const soft = Duration(milliseconds: 260);
  static const curve = Curves.easeOutCubic;

  /// For a thumb that slides: a touch too far, then back into its place.
  static const spring = Cubic(0.34, 1.18, 0.64, 1);
  static const springy = Duration(milliseconds: 340);

  static bool still(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or none when the phone asks for less motion.
  static Duration of(BuildContext context, [Duration duration = quick]) =>
      still(context) ? Duration.zero : duration;
}

/// Android pages fade in with a small step from the side. iPhone keeps its own
/// slide, which people drag back with a finger.
class SoftPageTransitionsBuilder extends PageTransitionsBuilder {
  const SoftPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final still = HueMotion.still(context);
    return FadeTransition(
      opacity: animation.drive(
        CurveTween(curve: const Interval(0, 0.7, curve: Curves.easeOut)),
      ),
      child: SlideTransition(
        position: animation.drive(
          Tween(
            begin: still ? Offset.zero : const Offset(0.05, 0),
            end: Offset.zero,
          ).chain(CurveTween(curve: HueMotion.curve)),
        ),
        child: child,
      ),
    );
  }
}

/// Fades the new [child] in when [id] changes. The old one leaves at once, so
/// nothing is on screen twice and the size never waits.
class HueSwap extends StatelessWidget {
  const HueSwap({
    super.key,
    required this.id,
    required this.child,
    this.duration = HueMotion.soft,
  });
  final Object id;
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: HueMotion.of(context, duration),
    switchInCurve: Curves.easeOut,
    layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
    child: KeyedSubtree(key: ValueKey(id), child: child),
  );
}

/// Shrinks a little while a finger is on it.
class HuePress extends StatefulWidget {
  const HuePress({super.key, required this.builder, this.scale = 0.98});

  /// Call `press` with whether it is held, such as from an ink highlight.
  final Widget Function(BuildContext context, ValueChanged<bool> press) builder;
  final double scale;

  /// For buttons that do not tell when they are held.
  static Widget around({
    required Widget child,
    bool enabled = true,
    double scale = 0.98,
  }) => HuePress(
    scale: scale,
    builder: (_, press) {
      Offset? from;
      return Listener(
        onPointerDown: enabled
            ? (e) {
                from = e.position;
                press(true);
              }
            : null,
        // A finger that moves away is scrolling.
        onPointerMove: (e) {
          if (from == null || (e.position - from!).distance > kTouchSlop) {
            press(false);
          }
        },
        onPointerUp: (_) => press(false),
        onPointerCancel: (_) => press(false),
        child: child,
      );
    },
  );

  @override
  State<HuePress> createState() => _HuePressState();
}

class _HuePressState extends State<HuePress> {
  bool _held = false;

  void _press(bool held) {
    if (mounted && held != _held) setState(() => _held = held);
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _held && !HueMotion.still(context) ? widget.scale : 1,
    duration: _held ? const Duration(milliseconds: 90) : HueMotion.quick,
    curve: Curves.easeOut,
    child: widget.builder(context, _press),
  );
}

/// The round tick of a list: the mark grows softly into its place.
class HueTick extends StatelessWidget {
  const HueTick({
    super.key,
    required this.done,
    required this.color,
    required this.offColor,
    this.size = 24,
    this.off = Icons.circle_outlined,
  });
  final bool done;
  final Color color;
  final Color offColor;
  final double size;
  final IconData off;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: HueMotion.of(context),
    switchInCurve: HueMotion.curve,
    switchOutCurve: Curves.easeIn,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: animation.drive(Tween(begin: 0.7, end: 1)),
        child: child,
      ),
    ),
    child: Icon(
      done ? Icons.check_circle_rounded : off,
      key: ValueKey(done),
      size: size,
      color: done ? color : offColor,
    ),
  );
}

/// One part of a page. It fades in when [arriving] says it is new on a page
/// that is already open, and is simply there otherwise, so scrolling back to it
/// never plays anything.
class HueArrive extends StatefulWidget {
  const HueArrive({super.key, required this.arriving, required this.child});

  /// Whether a part that is new in this frame should fade in; `always` also
  /// plays it for a part of the same kind.
  final ({bool play, bool always}) Function() arriving;
  final Widget child;

  @override
  State<HueArrive> createState() => _HueArriveState();
}

class _HueArriveState extends State<HueArrive>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: HueMotion.soft,
    value: 1,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: HueMotion.curve,
  );
  bool _mounting = true;

  static Widget _inner(Widget w) => w is KeyedSubtree ? w.child : w;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mounting && widget.arriving().play) _play();
    _mounting = false;
  }

  @override
  void didUpdateWidget(HueArrive old) {
    super.didUpdateWidget(old);
    final now = widget.arriving();
    final same = Widget.canUpdate(_inner(old.child), _inner(widget.child));
    if (now.play && (now.always || !same)) _play();
  }

  void _play() {
    if (!HueMotion.still(context)) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: AnimatedBuilder(
      animation: _curve,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, 8 * (1 - _curve.value)),
        child: child,
      ),
      child: widget.child,
    ),
  );
}
