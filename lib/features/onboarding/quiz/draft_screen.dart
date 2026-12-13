import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/env.dart';
import '../../../core/session_controller.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/motion.dart';
import '../../../shared/widgets/route_map.dart';
import '../../auth/auth_repository.dart';
import 'draft_loader.dart';
import 'draft_plan.dart';
import 'onboarding_models.dart';
import 'onboarding_store.dart';
import 'trip_creator.dart';

/// The value moment: a day-by-day draft, then an account only if they save it.
class DraftPlanScreen extends ConsumerStatefulWidget {
  const DraftPlanScreen({super.key});

  @override
  ConsumerState<DraftPlanScreen> createState() => _DraftPlanScreenState();
}

class _DraftPlanScreenState extends ConsumerState<DraftPlanScreen> {
  var _pending = false;
  var _error = '';
  var _reported = false;
  var _resumeStarted = false;

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(draftPlanProvider);
    final session = ref.watch(sessionProvider).value;
    final record = ref.watch(onboardingControllerProvider).asData?.value;
    if (session != null &&
        (record?.awaitingSave ?? false) &&
        !_resumeStarted &&
        !_pending &&
        (plan.hasValue || plan.hasError)) {
      _resumeStarted = true;
      Future.microtask(() => _save(signedInBefore: false));
    }

    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: plan.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => ThEmptyState(
              icon: Icons.map_outlined,
              title: 'Could not build a plan',
              message: '$error',
              action: FilledButton(
                onPressed: () => ref.invalidate(draftPlanProvider),
                child: const Text('Try again'),
              ),
            ),
            data: (draft) {
              _reportView(draft);
              return _DraftBody(
                draft: draft,
                error: _error,
                pending: _pending,
                onSave: () => _onSave(session != null),
                onTweak: () => context.go('/onboarding?tweak=1'),
                onScratch: () async {
                  await ref.read(onboardingControllerProvider.notifier).resetAnswers();
                  if (context.mounted) context.go('/onboarding?tweak=1');
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _reportView(DraftPlan draft) {
    if (_reported) return;
    _reported = true;
    Future.microtask(() {
      ref.read(onboardingTrackerProvider).track(
        OnboardingEvents.draftViewed,
        step: 'aha',
        props: {
          'source': draft.source,
          'place_count': draft.placeCount,
          'placeholder': draft.placeholder,
        },
      );
    });
  }

  Future<void> _onSave(bool signedIn) async {
    if (signedIn) {
      await _save(signedInBefore: true);
      return;
    }
    final method = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => const _SaveSheet(),
    );
    if (!mounted || method == null || method == 'later') return;
    await ref.read(onboardingControllerProvider.notifier).setPurpose(AuthPurpose.saveTrip);
    await ref.read(onboardingControllerProvider.notifier).setAwaitingSave(true);
    if (!mounted) return;
    if (method == 'email') {
      context.push('/signup?next=${Uri.encodeComponent('/onboarding/plan')}');
      return;
    }
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Google sign-in is not available right now');
      }
    }
  }

  Future<void> _save({required bool signedInBefore}) async {
    final draft = ref.read(draftPlanProvider).asData?.value;
    final answers = ref.read(onboardingControllerProvider).asData?.value.answers;
    if (answers == null) return;
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      final slug = await ref.read(onboardingTripCreatorProvider).create(
            answers: answers,
            plan: draft,
          );
      await ref.read(onboardingControllerProvider.notifier).markCompleted();
      await ref.read(onboardingTrackerProvider).track(
        OnboardingEvents.saved,
        step: 'signup',
        props: {'signed_in_before': signedInBefore},
      );
      if (!mounted) return;
      context.go('/plans/$slug');
    } catch (error) {
      if (mounted) {
        setState(() {
          _pending = false;
          _resumeStarted = false;
          _error = 'Could not save the trip. You can try again.';
        });
      }
    }
  }
}

class _DraftBody extends StatelessWidget {
  const _DraftBody({
    required this.draft,
    required this.error,
    required this.pending,
    required this.onSave,
    required this.onTweak,
    required this.onScratch,
  });

  final DraftPlan draft;
  final String error;
  final bool pending;
  final VoidCallback onSave;
  final VoidCallback onTweak;
  final VoidCallback onScratch;

  @override
  Widget build(BuildContext context) {
    final points = [
      for (final day in draft.dayPlans)
        for (final stop in day.stops)
          if (stop.hasCoords)
            RouteMapPoint(
              id: '${day.number}-${stop.title}',
              lat: stop.lat,
              lng: stop.lng,
              label: stop.title,
            ),
    ];
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            children: [
              if (draft.placeholder)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6C3BC),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'Placeholder draft',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              Text(
                draft.headline,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
              ),
              if (draft.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(draft.note, style: const TextStyle(color: ThColors.muted, height: 1.4)),
              ],
              if (points.isNotEmpty) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 200,
                    child: RouteMap(points: points, onSelect: (_) {}, connected: points.length > 1),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              for (final day in draft.dayPlans) ...[
                Text(day.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
                if (day.stops.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 14),
                    child: Text('A free day', style: TextStyle(color: ThColors.muted)),
                  )
                else
                  for (final stop in day.stops)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Icon(Icons.place_outlined, size: 18, color: ThColors.primary),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stop.sample ? '${stop.title} (sample)' : stop.title,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                                Text(stop.why, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Column(
            children: [
              AnimatedMessage(message: error),
              const SizedBox(height: 8),
              PendingButton(
                label: 'Save my trip',
                pendingLabel: 'Saving',
                pending: pending,
                onPressed: onSave,
              ),
              TextButton(onPressed: pending ? null : onTweak, child: const Text('Tweak answers')),
              TextButton(onPressed: pending ? null : onScratch, child: const Text('Start from scratch')),
            ],
          ),
        ),
      ],
    );
  }
}

class _SaveSheet extends StatelessWidget {
  const _SaveSheet();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Save this plan and keep adding to it.',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Create an account and this draft becomes your trip.',
            style: TextStyle(color: ThColors.muted, height: 1.4),
          ),
          const SizedBox(height: 18),
          if (AppEnv.supabaseReady) ...[
            FilledButton(
              onPressed: () => Navigator.pop(context, 'google'),
              child: const Text('Continue with Google'),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton(
            onPressed: () => Navigator.pop(context, 'email'),
            child: const Text('Continue with email'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'later'),
            child: const Text('Not now, keep planning on this phone'),
          ),
        ],
      ),
    );
  }
}
