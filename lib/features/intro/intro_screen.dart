import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/quiz/onboarding_store.dart';
import 'intro_store.dart';

/// One welcome screen. The old five-slide tour is retired: the first task
/// is planning a trip, not reading a product tour.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key, this.next});

  /// Where a signed-in person was heading before the welcome interrupted them.
  final String? next;

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  var _reported = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (_reported) return;
      _reported = true;
      ref.read(onboardingTrackerProvider).track(OnboardingEvents.started, step: 'welcome');
    });
  }

  Future<void> _plan() async {
    await ref.read(introSeenProvider.notifier).markSeen();
    if (!mounted) return;
    context.go('/onboarding');
  }

  Future<void> _browse() async {
    await ref.read(introSeenProvider.notifier).markSeen();
    if (!mounted) return;
    final next = widget.next;
    final router = GoRouter.of(context);
    if (next != null && !next.startsWith('/onboarding')) {
      router.go(next);
    } else if (router.canPop()) {
      router.pop();
    } else {
      router.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const ThLogo(height: 28),
                          const SizedBox(height: 72),
                          Text(
                            'Turn the trips you save into a plan.',
                            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.4,
                                  height: 1.15,
                                ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Answer a few quick questions, or share a reel to start.',
                            style: TextStyle(color: ThColors.muted, fontSize: 16, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                    child: Column(
                      children: [
                        FilledButton(
                          onPressed: _plan,
                          child: const Text('Plan my next trip'),
                        ),
                        TextButton(
                          onPressed: _browse,
                          child: const Text('Browse first'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
