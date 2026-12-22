import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import '../account/account_screen.dart';
import '../explore/explore_screen.dart';
import 'onboarding_kit.dart';

/// First-run flow for a new traveler: interests, passport (visa rules depend
/// on it), then a home airport so flight deals start from their city. Every
/// step can be skipped; the passport then defaults to Indian.
class TravelerWelcomeScreen extends ConsumerStatefulWidget {
  const TravelerWelcomeScreen({super.key});

  @override
  ConsumerState<TravelerWelcomeScreen> createState() => _TravelerWelcomeScreenState();
}

class _TravelerWelcomeScreenState extends ConsumerState<TravelerWelcomeScreen> {
  var _step = 0;
  var _pending = false;
  var _done = false;
  var _error = '';
  var _hobbies = <String>[];
  var _airport = '';
  var _passport = 'IN';

  static const _passports = [
    ('IN', 'India'),
    ('AE', 'United Arab Emirates'),
    ('GB', 'United Kingdom'),
    ('US', 'United States'),
    ('SG', 'Singapore'),
    ('AU', 'Australia'),
    ('CA', 'Canada'),
  ];

  void _back() {
    if (_step == 0) {
      context.go('/');
      return;
    }
    setState(() {
      _step -= 1;
      _error = '';
    });
  }

  Future<void> _next() async {
    if (_step < 2) {
      setState(() => _step += 1);
      return;
    }
    await _finish();
  }

  Future<void> _finish() async {
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await ref.read(peopleRepositoryProvider).updateMe({
        if (_hobbies.isNotEmpty) 'hobbies': _hobbies,
        if (_airport.isNotEmpty) 'homeAirport': _airport,
        'country': _passport,
      });
      ref.invalidate(meProvider);
      ref.invalidate(exploreProvider);
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save that'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const _TravelerReady();

    final screens = <({String title, String lead, Widget body})>[
      (
        title: 'What do you go for?',
        lead: 'Pick a few and we will lean the stories and creators your way.',
        body: HobbyChips(value: _hobbies, onChanged: (v) => setState(() => _hobbies = v)),
      ),
      (
        title: 'Which passport do you travel on?',
        lead: 'Visa rules depend on it. We start with Thailand: we will show exactly what you need and by when.',
        body: Column(
          children: [
            for (var i = 0; i < _passports.length; i++)
              FadeSlideIn.index(
                i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _AirportTile(
                    code: _passports[i].$1,
                    city: _passports[i].$2,
                    selected: _passport == _passports[i].$1,
                    onTap: () => setState(() => _passport = _passports[i].$1),
                  ),
                ),
              ),
          ],
        ),
      ),
      (
        title: 'Where do you fly from?',
        lead: 'Flight deals will start from your city, priced in rupees.',
        body: Column(
          children: [
            for (var i = 0; i < homeAirports.length; i++)
              FadeSlideIn.index(
                i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _AirportTile(
                    code: homeAirports[i].$1,
                    city: homeAirports[i].$2,
                    selected: _airport == homeAirports[i].$1,
                    onTap: () => setState(() {
                      _airport = _airport == homeAirports[i].$1 ? '' : homeAirports[i].$1;
                    }),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
    final screen = screens[_step];

    return OnboardingFrame(
      step: _step,
      total: screens.length,
      title: screen.title,
      lead: screen.lead,
      onBack: _back,
      onContinue: _next,
      continueLabel: _step == screens.length - 1 ? 'Finish' : 'Continue',
      pendingLabel: 'Saving',
      onSkip: _step == screens.length - 1 ? _finish : () => setState(() => _step += 1),
      pending: _pending,
      error: _error,
      child: screen.body,
    );
  }
}

class _AirportTile extends StatelessWidget {
  const _AirportTile({
    required this.code,
    required this.city,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final String city;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      haptic: false,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: ThMotion.medium,
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: selected ? ThColors.primary.withValues(alpha: 0.08) : ThColors.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? ThColors.primary : ThColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: ThMotion.medium,
              width: 52,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? ThColors.primary : ThColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                code,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: selected ? Colors.white : ThColors.foreground,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(city, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            AnimatedScale(
              scale: selected ? 1 : 0,
              duration: ThMotion.medium,
              curve: ThMotion.spring,
              child: const Icon(Icons.check_circle_rounded, color: ThColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _TravelerReady extends ConsumerWidget {
  const _TravelerReady();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = ref.watch(sessionProvider).value?.firstName ?? 'there';
    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: Stack(
            children: [
              const Align(alignment: Alignment.topCenter, child: ConfettiBurst(height: 320)),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                    child: Column(
                      children: [
                        const Spacer(flex: 2),
                        const SuccessBadge(),
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 500),
                          child: Text(
                            "You're all set, $first",
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const FadeSlideIn(
                          delay: Duration(milliseconds: 650),
                          child: Text(
                            'Plan a trip in five questions, keep every booking in one place, and see exactly what you need before you fly.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: ThColors.muted, height: 1.55),
                          ),
                        ),
                        const Spacer(flex: 3),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 800),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FilledButton(
                                onPressed: () => context.go('/trips/new?to=Thailand'),
                                child: const Text('Plan a Thailand trip'),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: () => context.go('/'),
                                child: const Text('Look around first'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
