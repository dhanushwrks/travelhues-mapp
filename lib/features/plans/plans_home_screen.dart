import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import '../studio/studio_providers.dart';
import '../../shared/hue/hue_kit.dart' show Hue;

final myPlansProvider = myStoriesProvider;

class PlansHomeScreen extends ConsumerWidget {
  const PlansHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    if (session == null) {
      return Scaffold(body: _GuestGate(onLogin: () => context.push('/login')));
    }

    final async = ref.watch(myPlansProvider);

    return Scaffold(
      floatingActionButton: async.maybeWhen(
        data: (plans) => plans.isEmpty
            ? null
            : FloatingActionButton.extended(
                onPressed: () => context.push('/plans/new'),
                backgroundColor: ThColors.primary,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New trip'),
              ),
        orElse: () => null,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: Hue.dark
                  ? [Hue.ground, Hue.ground]
                  : [const Color(0xFFE8F2F4), ThColors.background, const Color(0xFFCFE0E4)],
          ),
        ),
        child: SafeArea(
          child: async.when(
            loading: () => const ThLoading(),
            error: (e, _) => Center(child: Text(apiErrorMessage(e))),
            data: (plans) {
              return CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'My plans',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.5,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Shape trips day by day — stops, notes, and bookings in one flow.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: ThColors.muted, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (plans.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyPlans(),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                      sliver: SliverList.separated(
                        itemCount: plans.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final plan = plans[index];
                          return TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: Duration(milliseconds: 320 + index * 40),
                            curve: Curves.easeOutCubic,
                            builder: (context, t, child) => Opacity(
                              opacity: t,
                              child: Transform.translate(
                                offset: Offset(0, 16 * (1 - t)),
                                child: child,
                              ),
                            ),
                            child: _PlanCard(
                              plan: plan,
                              onTap: () => context.push(
                                plan.collab?.setupOpen == true
                                    ? '/plans/new?resume=${plan.slug}'
                                    : '/plans/${plan.slug}',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.onTap});

  final Story plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final itineraries = plan.itineraries.length;
    final spots = plan.spots.length;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Ink(
          height: 168,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF12232A).withValues(alpha: 0.08),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: mediaUrl(plan.coverUrl),
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) =>
                      Container(color: const Color(0xFF9BB5BB)),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x3312232A), Color(0xEE12232A)],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Spacer(),
                      Text(
                        plan.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (plan.collab?.setupOpen == true) 'Finish setup',
                          if (plan.collab != null && plan.collab!.startDate.isNotEmpty)
                            plan.collab!.startDate,
                          if (plan.destination.name.isNotEmpty)
                            plan.destination.name,
                          if (itineraries > 0) '$itineraries itineraries',
                          if (spots > 0) '$spots finds',
                        ].join(' · '),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.82),
                          fontSize: 13,
                        ),
                      ),
                    ],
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

class _EmptyPlans extends StatelessWidget {
  const _EmptyPlans();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  ThColors.primary.withValues(alpha: 0.9),
                  const Color(0xFFF07171),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: ThColors.primary.withValues(alpha: 0.35),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: const Icon(
              Icons.luggage_rounded,
              color: Colors.white,
              size: 40,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Your next trip starts here',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Create a place, drop finds, then weave them into a day-by-day itinerary.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ThColors.muted, height: 1.45),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => context.push('/plans/new'),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New trip'),
          ),
          TextButton(
            onPressed: () => context.push('/intro'),
            child: const Text('See how trips work'),
          ),
        ],
      ),
    );
  }
}

class _GuestGate extends StatelessWidget {
  const _GuestGate({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: Hue.dark ? [Hue.white, Hue.white] : [const Color(0xFFE8F2F4), ThColors.background],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.luggage_outlined,
                size: 48,
                color: ThColors.accent,
              ),
              const SizedBox(height: 16),
              Text(
                'Plan trips your way',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Sign in to build itineraries with finds, day notes, and bookings.',
                textAlign: TextAlign.center,
                style: TextStyle(color: ThColors.muted, height: 1.45),
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: onLogin, child: const Text('Sign in')),
            ],
          ),
        ),
      ),
    );
  }
}
