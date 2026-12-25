import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'intro_content.dart';
import 'intro_mocks.dart' show demoWidth;
import 'intro_store.dart';

/// The first-run tour: what Travelhues does, one idea per slide. A picture of
/// a place fills the top, with a small working piece of the app over it.
///
/// Opened again from inside the app, finishing goes back to where the person
/// was.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key, this.next});

  /// Where to continue once the tour is done (set right after sign-in).
  final String? next;

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  final _pages = PageController();
  final _slides = introSlides;

  double get _at => _pages.hasClients && _pages.position.haveDimensions
      ? _pages.page ?? 0
      : 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) => HueMotion.still(context)
      ? _pages.jumpToPage(index)
      : _pages.animateToPage(
          index,
          duration: const Duration(milliseconds: 420),
          curve: HueMotion.curve,
        );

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
    final count = _slides.length;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Hue.bars,
      child: Scaffold(
        backgroundColor: Hue.ground,
        body: ListenableBuilder(
          listenable: _pages,
          builder: (context, _) {
            final at = _at;
            final index = at.round().clamp(0, count - 1);
            final last = index == count - 1;
            return PopScope(
              canPop: index == 0,
              onPopInvokedWithResult: (left, _) {
                if (!left) _go(index - 1);
              },
              child: LayoutBuilder(
                builder: (context, box) {
                  // The rest is for the words and the buttons.
                  final art = (box.maxHeight - (signedIn ? 262 : 310)).clamp(
                    200.0,
                    640.0,
                  );
                  return Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: art,
                        child: _Scenes(slides: _slides, at: at),
                      ),
                      Column(
                        children: [
                          Expanded(
                            child: PageView.builder(
                              controller: _pages,
                              itemCount: count,
                              onPageChanged: (_) =>
                                  HapticFeedback.selectionClick(),
                              itemBuilder: (_, i) => _SlidePage(
                                slide: _slides[i],
                                step: 'Step ${i + 1} of $count',
                                active: i == index,
                                // -1 (left) to 1 (right) of the middle.
                                away: (i - at).clamp(-1.0, 1.0),
                                art: art,
                              ),
                            ),
                          ),
                          _Actions(
                            last: last,
                            signedIn: signedIn,
                            onNext: () => _go(index + 1),
                            onCreate: () => _finish(then: '/signup'),
                            // Asks whether they travel or create.
                            onSignIn: _finish,
                            onDone: _finish,
                          ),
                        ],
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _TopBar(
                          count: count,
                          at: at,
                          signedIn: signedIn,
                          shown: !last,
                          onTap: _finish,
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The places behind the slides. They fade into each other and drift a little
/// slower than the page.
class _Scenes extends StatelessWidget {
  const _Scenes({required this.slides, required this.at});
  final List<IntroSlide> slides;
  final double at;

  @override
  Widget build(BuildContext context) {
    final still = HueMotion.still(context);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final (i, s) in slides.indexed)
              if ((i - at).abs() < 1)
                Opacity(
                  // The one below stays whole, so nothing shows through.
                  opacity: i <= at ? 1 : (1 - (i - at)).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(still ? 0 : (i - at) * 60, 0),
                    child: Transform.scale(scale: 1.16, child: StockArt(s.art)),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// How far along, the logo and the way out, over the picture.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.count,
    required this.at,
    required this.signedIn,
    required this.shown,
    required this.onTap,
  });
  final int count;
  final double at;
  final bool signedIn;
  final bool shown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (at - i + 1).clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: const Color(0x8CFFFFFF),
                        color: Hue.ink,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Hue.white,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const HueWordmark(height: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: AnimatedOpacity(
                      opacity: shown ? 1 : 0,
                      duration: HueMotion.of(context),
                      child: IgnorePointer(
                        ignoring: !shown,
                        // Large text on a small phone: smaller, not cut off.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: HueChip(
                            signedIn ? 'Close' : 'Sign in',
                            selected: false,
                            onTap: onTap,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _SlidePage extends StatelessWidget {
  const _SlidePage({
    required this.slide,
    required this.step,
    required this.active,
    required this.away,
    required this.art,
  });
  final IntroSlide slide;
  final String step;
  final bool active;
  final double away;
  final double art;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 82;
    return Semantics(
      container: true,
      label: step,
      child: Opacity(
        opacity: (1 - away.abs() * 1.4).clamp(0.0, 1.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: art + 18,
              width: double.infinity,
              child: ExcludeSemantics(
                child: Padding(
                  // Its foot rests over the edge of the picture.
                  padding: EdgeInsets.fromLTRB(24, top, 24, 0),
                  child: FittedBox(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      width: demoWidth,
                      child: slide.demo(active),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        slide.title,
                        style: Hue.display(30, height: 1.15),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      slide.body,
                      style: Hue.body(16, color: Hue.ink2, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.last,
    required this.signedIn,
    required this.onNext,
    required this.onCreate,
    required this.onSignIn,
    required this.onDone,
  });

  final bool last;
  final bool signedIn;
  final VoidCallback onNext;
  final VoidCallback onCreate;
  final VoidCallback onSignIn;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final (label, onPressed) = !last
        ? ('Next', onNext)
        : signedIn
        ? ("Let's go", onDone)
        : ('Create account', onCreate);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        6,
        24,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HueButton(label, onPressed: onPressed),
          // The link has its room on every slide, so the button stays put.
          if (signedIn)
            const SizedBox(height: 8)
          else
            HueSwap(
              id: last,
              child: last
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(
                        heightFactor: 1,
                        child: TextButton(
                          onPressed: onSignIn,
                          child: Text(
                            'I have an account',
                            style: Hue.body(
                              14,
                              weight: FontWeight.w600,
                              color: Hue.link,
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox(height: 48, width: double.infinity),
            ),
        ],
      ),
    );
  }
}
