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
  const HueArrive({
    super.key,
    required this.arriving,
    required this.child,
    this.order = 0,
  });

  /// Its place on the page: with a page that opens, each part settles a
  /// moment after the one above it.
  final int order;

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

  /// The page opening around it, when it was there from the start.
  CurvedAnimation? _opening;

  static Widget _inner(Widget w) => w is KeyedSubtree ? w.child : w;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mounting) {
      final opening = ModalRoute.of(context)?.animation;
      if (widget.arriving().play) {
        _play();
      } else if (opening != null &&
          opening.status == AnimationStatus.forward &&
          widget.order < 7 &&
          !HueMotion.still(context)) {
        _opening = CurvedAnimation(
          parent: opening,
          curve: Interval(0.05 * widget.order, 1, curve: HueMotion.curve),
          // Leaving, the page goes as one.
          reverseCurve: const Threshold(0),
        );
      }
    }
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
    _opening?.dispose();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  double get _rise => 10.0 + 6 * widget.order;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: AnimatedBuilder(
      animation: Listenable.merge([_curve, _opening]),
      builder: (_, child) => Transform.translate(
        offset: Offset(
          0,
          8 * (1 - _curve.value) + _rise * (1 - (_opening?.value ?? 1)),
        ),
        child: child,
      ),
      child: widget.child,
    ),
  );
}

/// Where the widget of [context] is on screen.
Rect? rectOf(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
}

/// A page that grows out of the card it was opened from, and shrinks back into
/// it. Without [from] it fades.
class HueGrowRoute<T> extends PageRouteBuilder<T> {
  HueGrowRoute({required WidgetBuilder builder, this.from})
    : super(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, _, _) => builder(context),
      );
  final Rect? from;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final fade = FadeTransition(
      opacity: animation.drive(CurveTween(curve: const Interval(0, 0.35))),
      child: child,
    );
    final from = this.from;
    if (from == null || HueMotion.still(context)) return fade;
    return ClipPath(
      clipper: _GrowClipper(
        from,
        animation.drive(CurveTween(curve: Curves.easeInOutCubic)),
      ),
      child: fade,
    );
  }
}

class _GrowClipper extends CustomClipper<Path> {
  _GrowClipper(this.from, this.at) : super(reclip: at);
  final Rect from;
  final Animation<double> at;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.lerp(from, Offset.zero & size, at.value)!,
        Radius.circular(22 * (1 - at.value)),
      ),
    );

  @override
  bool shouldReclip(_GrowClipper old) => old.from != from || old.at != at;
}

/// A cover picture that moves a little slower than the page it is on.
class HueDrift extends StatelessWidget {
  const HueDrift({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final page = Scrollable.maybeOf(context);
    if (page == null || HueMotion.still(context)) return child;
    return ClipRect(
      child: Flow(delegate: _DriftDelegate(page, context), children: [child]),
    );
  }
}

class _DriftDelegate extends FlowDelegate {
  _DriftDelegate(this.page, this.context) : super(repaint: page.position);
  final ScrollableState page;
  final BuildContext context;

  static const _more = 0.12;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tight(constraints.biggest);

  @override
  void paintChildren(FlowPaintingContext context) {
    final around = page.context.findRenderObject();
    final box = this.context.findRenderObject();
    var part = 0.5;
    if (around is RenderBox && box is RenderBox && box.attached) {
      final middle = box.localToGlobal(
        box.size.center(Offset.zero),
        ancestor: around,
      );
      part = (middle.dy / around.size.height).clamp(0.0, 1.0);
    }
    final size = context.size;
    // As far as the larger picture reaches past its frame, up to down.
    context.paintChild(
      0,
      transform: Matrix4.translationValues(
        -size.width * _more / 2,
        -size.height * _more * part,
        0,
      )..scaleByDouble(1 + _more, 1 + _more, 1, 1),
    );
  }

  @override
  bool shouldRepaint(_DriftDelegate old) =>
      old.page != page || old.context != context;
}

/// Pops softly when [value] changes, such as a number on a button.
class HuePop extends StatelessWidget {
  const HuePop({super.key, required this.value, required this.child});
  final Object value;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: HueMotion.of(context, HueMotion.soft),
    switchInCurve: Curves.easeOutBack,
    reverseDuration: Duration.zero,
    transitionBuilder: (child, animation) => ScaleTransition(
      scale: animation.drive(Tween(begin: 0.6, end: 1)),
      child: child,
    ),
    child: KeyedSubtree(key: ValueKey(value), child: child),
  );
}
