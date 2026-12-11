import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// Shared motion language: one set of curves and durations so the whole app
/// feels like it moves the same way.
class ThMotion {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 560);

  static const out = Curves.easeOutCubic;
  static const outExpo = Cubic(0.16, 1, 0.3, 1);
  static const spring = Cubic(0.34, 1.56, 0.64, 1);

  /// Stagger for list items: first eight rows cascade, the rest appear together.
  static Duration stagger(int index, {int stepMs = 55}) =>
      Duration(milliseconds: math.min(index, 8) * stepMs);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Fades and lifts its child into place once, optionally after a delay.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 520),
    this.offset = const Offset(0, 0.08),
    this.from = 0,
  });

  /// Convenience for list rows: `FadeSlideIn.index(i, child: …)`.
  FadeSlideIn.index(
    int index, {
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 520),
    this.offset = const Offset(0, 0.08),
    this.from = 0,
  }) : delay = ThMotion.stagger(index);

  final Widget child;
  final Duration delay;
  final Duration duration;
  final Offset offset;
  final double from;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  // The delay lives inside the animation (an Interval) rather than a timer, so
  // nothing is left pending if the widget is disposed mid-stagger.
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: widget.delay + widget.duration);
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      widget.delay.inMicroseconds / (widget.delay + widget.duration).inMicroseconds,
      1,
      curve: ThMotion.outExpo,
    ),
  );
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (ThMotion.reduced(context)) {
      _controller.value = 1;
      return;
    }
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value;
        return Opacity(
          opacity: (widget.from + (1 - widget.from) * t).clamp(0.0, 1.0),
          child: FractionalTranslation(
            translation: Offset.lerp(widget.offset, Offset.zero, t)!,
            child: child,
          ),
        );
      },
    );
  }
}

/// Scales down slightly while pressed and gives a tiny haptic tick on tap.
/// Use around cards and tiles instead of a bare `InkWell`.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = 0.97,
    this.haptic = true,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;
  final BorderRadius? borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  var _down = false;

  void _set(bool value) {
    if (_down == value || widget.onTap == null) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? const Duration(milliseconds: 90) : ThMotion.medium,
        curve: _down ? Curves.easeOut : ThMotion.spring,
        child: AnimatedOpacity(
          opacity: _down ? 0.92 : 1,
          duration: ThMotion.fast,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Sweeps a soft highlight across its (grey) children.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(-1.6 + 3.2 * t, -0.3),
            end: Alignment(-0.6 + 3.2 * t, 0.3),
            colors: [
              ThColors.border,
              Colors.white.withValues(alpha: 0.85),
              ThColors.border,
            ],
            stops: const [0.25, 0.5, 0.75],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}

/// Plain rounded block, meant to live inside a [Shimmer].
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.radius = 10,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ThColors.border,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Default loading state: shimmering rows that hint at the content to come.
class ThLoading extends StatelessWidget {
  const ThLoading({super.key, this.rows = 4});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          children: [
            const SkeletonBox(width: 160, height: 26, radius: 13),
            const SizedBox(height: 10),
            const SkeletonBox(width: 240, height: 14),
            const SizedBox(height: 24),
            for (var i = 0; i < rows; i++) ...[
              FadeSlideIn.index(
                i,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ThColors.card.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    children: [
                      SkeletonBox(width: 72, height: 72, radius: 16),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(height: 16),
                            SizedBox(height: 10),
                            SkeletonBox(width: 120, height: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

/// Friendly empty / error state with a gentle entrance.
class ThEmptyState extends StatelessWidget {
  const ThEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message = '',
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: FadeSlideIn(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: ThColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: ThColors.primary),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: ThColors.muted, height: 1.45),
                ),
              ],
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Wiggles sideways whenever [trigger] changes to a non-empty value.
class ShakeOnError extends StatefulWidget {
  const ShakeOnError({super.key, required this.trigger, required this.child});

  final String trigger;
  final Widget child;

  @override
  State<ShakeOnError> createState() => _ShakeOnErrorState();
}

class _ShakeOnErrorState extends State<ShakeOnError>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(covariant ShakeOnError oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger.isNotEmpty && widget.trigger != oldWidget.trigger) {
      HapticFeedback.mediumImpact();
      if (!ThMotion.reduced(context)) _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final dx = math.sin(t * math.pi * 5) * (1 - t) * 9;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Inline message that slides open instead of popping in.
class AnimatedMessage extends StatelessWidget {
  const AnimatedMessage({super.key, required this.message, this.isError = true});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? ThColors.primary : ThColors.muted;
    return AnimatedSize(
      duration: ThMotion.medium,
      curve: ThMotion.outExpo,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: ThMotion.medium,
        child: message.isEmpty
            ? const SizedBox(width: double.infinity, key: ValueKey('none'))
            : ShakeOnError(
                key: ValueKey(message),
                trigger: isError ? message : '',
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        isError
                            ? Icons.error_outline_rounded
                            : Icons.info_outline_rounded,
                        size: 18,
                        color: color,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          message,
                          style: TextStyle(color: color, height: 1.35),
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

/// Primary button that morphs into a spinner while [pending].
class PendingButton extends StatelessWidget {
  const PendingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.pending = false,
    this.pendingLabel,
    this.outlined = false,
    this.icon,
  });

  final String label;
  final String? pendingLabel;
  final VoidCallback? onPressed;
  final bool pending;
  final bool outlined;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final foreground = outlined ? ThColors.foreground : Colors.white;
    final content = AnimatedSwitcher(
      duration: ThMotion.fast,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: pending
          ? Row(
              key: const ValueKey('pending'),
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: foreground,
                  ),
                ),
                if (pendingLabel != null) ...[
                  const SizedBox(width: 10),
                  Text(pendingLabel!),
                ],
              ],
            )
          : Row(
              key: const ValueKey('idle'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                Text(label),
              ],
            ),
    );
    final handler = pending || onPressed == null
        ? null
        : () {
            HapticFeedback.lightImpact();
            onPressed!();
          };
    final button = outlined
        ? OutlinedButton(onPressed: handler, child: content)
        : FilledButton(onPressed: handler, child: content);
    return SizedBox(width: double.infinity, child: button);
  }
}

/// Check mark that draws itself inside a pulsing circle.
class SuccessBadge extends StatefulWidget {
  const SuccessBadge({super.key, this.size = 104, this.icon});

  final double size;

  /// Replaces the drawn check with an icon (e.g. a paper plane).
  final IconData? icon;

  @override
  State<SuccessBadge> createState() => _SuccessBadgeState();
}

class _SuccessBadgeState extends State<SuccessBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _haptic = Timer(const Duration(milliseconds: 380), HapticFeedback.mediumImpact);
  }

  Timer? _haptic;

  @override
  void dispose() {
    _haptic?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size * 1.9,
      height: widget.size * 1.9,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final pop = Curves.elasticOut.transform((t / 0.55).clamp(0.0, 1.0));
          final ring = Curves.easeOutCubic.transform(((t - 0.15) / 0.7).clamp(0.0, 1.0));
          final tick = Curves.easeOutCubic.transform(((t - 0.35) / 0.35).clamp(0.0, 1.0));
          return Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: (1 - ring) * 0.5,
                child: Container(
                  width: widget.size * (1 + ring * 0.8),
                  height: widget.size * (1 + ring * 0.8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: ThColors.primary, width: 2),
                  ),
                ),
              ),
              Transform.scale(
                scale: pop,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: ThColors.primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: ThColors.primary.withValues(alpha: 0.35),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: widget.icon != null
                      ? Opacity(
                          opacity: tick,
                          child: Icon(widget.icon, color: Colors.white, size: widget.size * 0.46),
                        )
                      : CustomPaint(painter: _CheckPainter(tick)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.29, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.67)
      ..lineTo(size.width * 0.72, size.height * 0.37);
    final metric = path.computeMetrics().first;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
  }

  @override
  bool shouldRepaint(covariant _CheckPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// One-shot celebratory burst of confetti. Purely decorative.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, this.height = 260});

  final double height;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..forward();

  static final _pieces = _buildPieces();

  static List<_Piece> _buildPieces() {
    final random = math.Random(7);
    const palette = [
      ThColors.primary,
      Color(0xFFF2B134),
      Color(0xFF2A9D8F),
      Color(0xFF4C6EF5),
      ThColors.foreground,
    ];
    return List.generate(
      34,
      (i) => _Piece(
        angle: -math.pi / 2 + (random.nextDouble() - 0.5) * math.pi * 1.5,
        speed: 90 + random.nextDouble() * 170,
        size: 5 + random.nextDouble() * 6,
        spin: (random.nextDouble() - 0.5) * 14,
        color: palette[i % palette.length],
        round: i % 3 == 0,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ThMotion.reduced(context)) return SizedBox(height: widget.height);
    return IgnorePointer(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _ConfettiPainter(_controller.value),
          ),
        ),
      ),
    );
  }
}

class _Piece {
  const _Piece({
    required this.angle,
    required this.speed,
    required this.size,
    required this.spin,
    required this.color,
    required this.round,
  });

  final double angle;
  final double speed;
  final double size;
  final double spin;
  final Color color;
  final bool round;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.55);
    final eased = Curves.easeOutCubic.transform(t);
    for (final piece in _ConfettiBurstState._pieces) {
      final dx = math.cos(piece.angle) * piece.speed * eased;
      final dy = math.sin(piece.angle) * piece.speed * eased + 260 * t * t;
      final fade = (1 - ((t - 0.55) / 0.45)).clamp(0.0, 1.0);
      final paint = Paint()..color = piece.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(origin.dx + dx, origin.dy + dy);
      canvas.rotate(piece.spin * t);
      if (piece.round) {
        canvas.drawCircle(Offset.zero, piece.size / 2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: piece.size, height: piece.size * 0.5),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => oldDelegate.t != t;
}

/// Slowly drifting colour blobs behind hero surfaces.
class AmbientBackdrop extends StatefulWidget {
  const AmbientBackdrop({super.key, required this.child});

  final Widget child;

  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ThMotion.reduced(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = Curves.easeInOut.transform(_controller.value);
                return Stack(
                  children: [
                    _blob(
                      alignment: Alignment(-1.1 + t * 0.5, -0.95 + t * 0.2),
                      color: ThColors.primary.withValues(alpha: 0.16),
                      size: 280,
                    ),
                    _blob(
                      alignment: Alignment(1.2 - t * 0.5, 0.2 - t * 0.3),
                      color: const Color(0xFF7FB7C4).withValues(alpha: 0.35),
                      size: 320,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        widget.child,
      ],
    );
  }

  Widget _blob({
    required Alignment alignment,
    required Color color,
    required double size,
  }) {
    return Align(
      alignment: alignment,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

/// App logo from the bundled brand assets.
class ThLogo extends StatelessWidget {
  const ThLogo({super.key, this.height = 40});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/travelhues-logo-transparent.png',
      height: height,
      fit: BoxFit.contain,
      semanticLabel: 'Travelhues',
    );
  }
}
