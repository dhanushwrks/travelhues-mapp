import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import 'intro_content.dart';
import 'intro_store.dart';
import 'route_thread.dart';

/// The first-run tour: what Travelhues does, one idea per slide.
///
/// Also opened again from Profile and My plans, where finishing simply goes
/// back to where the person was.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key, this.next});

  /// Where to continue once the tour is done (set right after sign-in).
  final String? next;

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  final _controller = PageController();
  final _slides = introSlides;
  static const _threadHeight = 56.0;

  double get _position {
    if (!_controller.hasClients || !_controller.position.haveDimensions) {
      return 0;
    }
    return _controller.page ?? 0;
  }

  int get _count => _slides.length;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _blend(Color Function(IntroSlide) pick, double pos) {
    final i = pos.floor().clamp(0, _count - 1);
    final next = math.min(i + 1, _count - 1);
    return Color.lerp(
      pick(_slides[i]),
      pick(_slides[next]),
      (pos - i).clamp(0.0, 1.0),
    )!;
  }

  void _go(int index) {
    final reduced = ThMotion.reduced(context);
    if (reduced) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: ThMotion.slow,
        curve: ThMotion.outExpo,
      );
    }
  }

  /// Skip on a first run (signed out, nothing to return to) goes on to
  /// sign-in, the same as finishing the tour.
  Future<void> _skip({required bool signedIn}) {
    final firstRun = !signedIn && widget.next == null && !GoRouter.of(context).canPop();
    return _finish(then: firstRun ? '/login/user' : null);
  }

  Future<void> _finish({String? then}) async {
    final router = GoRouter.of(context);
    final canPop = router.canPop();
    final next = widget.next;
    await ref.read(introSeenProvider.notifier).markSeen();
    if (!mounted) return;
    if (next != null) {
      router.go(next);
    } else if (canPop) {
      router.pop();
    } else {
      router.go('/');
    }
    if (then != null) router.push(then);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(sessionProvider).value != null;

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final pos = _position;
        final index = pos.round().clamp(0, _count - 1);
        final last = index == _count - 1;
        final tint = _blend((s) => s.tint, pos);
        final accent = _blend((s) => s.accent, pos);

        return PopScope(
          canPop: index == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _go(index - 1);
          },
          child: Scaffold(
            body: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    tint,
                    Color.lerp(tint, ThColors.background, 0.7)!,
                    ThColors.background,
                  ],
                  stops: const [0, 0.45, 1],
                ),
              ),
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      children: [
                        _TopBar(showSkip: !last, onSkip: () => _skip(signedIn: signedIn)),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, box) {
                              // The text block needs about 235px; the art gets the rest.
                              final visualHeight = (box.maxHeight - 235).clamp(
                                230.0,
                                460.0,
                              );
                              return Stack(
                                children: [
                                  PageView.builder(
                                    controller: _controller,
                                    itemCount: _count,
                                    onPageChanged: (_) =>
                                        HapticFeedback.selectionClick(),
                                    itemBuilder: (context, i) => _SlidePage(
                                      slide: _slides[i],
                                      index: i,
                                      count: _count,
                                      position: pos,
                                      active: i == index,
                                      visualHeight:
                                          visualHeight - _threadHeight,
                                      threadHeight: _threadHeight,
                                    ),
                                  ),
                                  Positioned(
                                    top: visualHeight - _threadHeight,
                                    left: 0,
                                    right: 0,
                                    child: IgnorePointer(
                                      child: ExcludeSemantics(
                                        child: RouteThread(
                                          position: pos,
                                          count: _count,
                                          accent: accent,
                                          height: _threadHeight,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        _Actions(
                          last: last,
                          signedIn: signedIn,
                          onNext: () => _go(index + 1),
                          onStart: () => _finish(then: '/login/user'),
                          onCreator: () => _finish(then: '/login/tcc'),
                          onGuest: () => _finish(),
                          onDone: () => _finish(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.showSkip, required this.onSkip});

  final bool showSkip;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
        child: Row(
          children: [
            const ThLogo(height: 26),
            const Spacer(),
            AnimatedOpacity(
              opacity: showSkip ? 1 : 0,
              duration: ThMotion.medium,
              child: IgnorePointer(
                ignoring: !showSkip,
                child: TextButton(
                  onPressed: onSkip,
                  child: const Text(
                    'Skip',
                    style: TextStyle(color: ThColors.muted),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlidePage extends StatelessWidget {
  const _SlidePage({
    required this.slide,
    required this.index,
    required this.count,
    required this.position,
    required this.active,
    required this.visualHeight,
    required this.threadHeight,
  });

  final IntroSlide slide;
  final int index;
  final int count;
  final double position;
  final bool active;
  final double visualHeight;
  final double threadHeight;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // Distance from the centre, -1 (left) .. 1 (right).
    final o = (index - position).clamp(-1.0, 1.0);
    final fade = (1 - o.abs() * 1.6).clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      label: 'Step ${index + 1} of $count',
      child: Column(
        children: [
          SizedBox(
            height: visualHeight,
            width: double.infinity,
            child: Opacity(
              opacity: fade,
              // Counter-shift so the art drifts slower than the page.
              child: Transform.translate(
                offset: Offset(-o * width * 0.35, 0),
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: slide.mock(active, slide.accent),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: threadHeight),
          Expanded(
            child: Opacity(
              opacity: fade,
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(28, 14, 28, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedSize(
                        duration: ThMotion.medium,
                        alignment: Alignment.topLeft,
                        child: slide.badge == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _Badge(
                                  label: slide.badge!,
                                  color: slide.accent,
                                ),
                              ),
                      ),
                      Semantics(
                        header: true,
                        child: Text(
                          slide.title,
                          style: textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                            height: 1.12,
                            fontSize: 28,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        slide.body,
                        style: const TextStyle(
                          color: ThColors.muted,
                          fontSize: 15.5,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 13, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.last,
    required this.signedIn,
    required this.onNext,
    required this.onStart,
    required this.onCreator,
    required this.onGuest,
    required this.onDone,
  });

  final bool last;
  final bool signedIn;
  final VoidCallback onNext;

  /// Signed out: on to the traveler sign-in page.
  final VoidCallback onStart;
  final VoidCallback onCreator;
  final VoidCallback onGuest;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final String label;
    final VoidCallback onPressed;
    if (!last) {
      label = 'Next';
      onPressed = onNext;
    } else if (signedIn) {
      label = 'Done';
      onPressed = onDone;
    } else {
      label = 'Get started';
      onPressed = onStart;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            onPressed: onPressed,
            child: AnimatedSwitcher(
              duration: ThMotion.fast,
              child: Text(label, key: ValueKey(label)),
            ),
          ),
          // Reserve a row's height on every slide so the button does not jump,
          // and let it grow when large text wraps the two links.
          AnimatedSwitcher(
            duration: ThMotion.medium,
            child: last && !signedIn
                ? ConstrainedBox(
                    key: const ValueKey('links'),
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton(
                          onPressed: onCreator,
                          child: const Text("I'm a creator"),
                        ),
                        TextButton(
                          onPressed: onGuest,
                          child: const Text('Browse as guest'),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(
                    key: ValueKey('space'),
                    height: 48,
                    width: double.infinity,
                  ),
          ),
        ],
      ),
    );
  }
}
