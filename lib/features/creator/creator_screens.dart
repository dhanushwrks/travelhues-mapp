import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../account/account_screen.dart';
import '../creators/creator_profile_screen.dart';
import '../studio/studio_providers.dart';

/// The signed-in creator's own stories.
final myStudioStoriesProvider = myStoriesProvider;

// ─────────────────────────────── Home ───────────────────────────────────────

class StorefrontHomeScreen extends ConsumerWidget {
  const StorefrontHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final stories = ref.watch(myStudioStoriesProvider);
    final me = ref.watch(meProvider).value;
    final first = session?.firstName ?? 'there';

    Future<void> refresh() async {
      ref.invalidate(myStudioStoriesProvider);
      ref.invalidate(meProvider);
    }

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
            children: [
              FadeSlideIn(
                child: Row(
                  children: [
                    const ThLogo(height: 34),
                    const Spacer(),
                    Pressable(
                      onTap: () => context.go('/creator-account'),
                      child: CircleAvatar(
                        radius: 20,
                        backgroundColor: ThColors.card,
                        backgroundImage: (me?.avatarUrl.isNotEmpty ?? false)
                            ? CachedNetworkImageProvider(
                                mediaUrl(me!.avatarUrl),
                              )
                            : null,
                        child: (me?.avatarUrl.isNotEmpty ?? false)
                            ? null
                            : Text(
                                first.isEmpty ? '?' : first[0].toUpperCase(),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FadeSlideIn.index(
                1,
                child: Text(
                  'Hi, $first',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FadeSlideIn.index(
                2,
                child: const Text(
                  'Your desk for stories, finds and plans.',
                  style: TextStyle(color: ThColors.muted),
                ),
              ),
              const SizedBox(height: 22),
              stories.when(
                loading: () =>
                    const SizedBox(height: 260, child: ThLoading(rows: 2)),
                error: (e, _) => ThEmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load your desk',
                  message: apiErrorMessage(e),
                  action: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(140, 48),
                    ),
                    onPressed: () => ref.invalidate(myStudioStoriesProvider),
                    child: const Text('Try again'),
                  ),
                ),
                data: (list) {
                  final finds = list.fold<int>(0, (n, s) => n + s.spots.length);
                  final plans = list.fold<int>(
                    0,
                    (n, s) => n + s.itineraries.length,
                  );
                  final steps = <_Step>[
                    _Step(
                      'Add a profile photo',
                      me?.avatarUrl.isNotEmpty ?? false,
                      '/account/edit',
                    ),
                    _Step(
                      'Write your first story',
                      list.isNotEmpty,
                      '/studio/new',
                    ),
                    _Step(
                      'Pin a find to a story',
                      finds > 0,
                      list.isEmpty ? '/studio/new' : '/studio',
                    ),
                    _Step(
                      'Build a day-by-day plan',
                      plans > 0,
                      list.isEmpty ? '/studio/new' : '/studio',
                    ),
                  ];
                  final done = steps.where((s) => s.done).length;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FadeSlideIn.index(
                        3,
                        child: Row(
                          children: [
                            _StatCard(
                              value: list.length,
                              label: 'Stories',
                              icon: Icons.menu_book_rounded,
                            ),
                            const SizedBox(width: 10),
                            _StatCard(
                              value: finds,
                              label: 'Finds',
                              icon: Icons.place_rounded,
                            ),
                            const SizedBox(width: 10),
                            _StatCard(
                              value: plans,
                              label: 'Plans',
                              icon: Icons.route_rounded,
                            ),
                          ],
                        ),
                      ),
                      if (done < steps.length) ...[
                        const SizedBox(height: 20),
                        FadeSlideIn.index(
                          4,
                          child: _Checklist(steps: steps, done: done),
                        ),
                      ],
                      const SizedBox(height: 28),
                      FadeSlideIn.index(
                        5,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Your stories',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.go('/studio'),
                              child: const Text('See all'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (list.isEmpty)
                        FadeSlideIn.index(
                          6,
                          child: _EmptyDesk(
                            onStart: () => context.push('/studio/new'),
                          ),
                        )
                      else
                        for (var i = 0; i < list.take(3).length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: FadeSlideIn.index(
                              6 + i,
                              child: StoryTile(
                                story: list[i],
                                onTap: () =>
                                    context.push('/studio/${list[i].slug}'),
                              ),
                            ),
                          ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Step {
  const _Step(this.label, this.done, this.route);

  final String label;
  final bool done;
  final String route;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.value,
    required this.label,
    required this.icon,
  });

  final int value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(22),
          boxShadow: ThShadows.soft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: ThColors.primary),
            const SizedBox(height: 10),
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: value),
              duration: ThMotion.slow,
              curve: ThMotion.outExpo,
              builder: (_, v, _) => Text(
                '$v',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: ThColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _Checklist extends StatelessWidget {
  const _Checklist({required this.steps, required this.done});

  final List<_Step> steps;
  final int done;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFE12E2F), Color(0xFFB81F3A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: ThColors.primary.withValues(alpha: 0.3),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Get your page ready',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
              ),
              Text(
                '$done of ${steps.length}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: done / steps.length),
              duration: ThMotion.slow,
              curve: ThMotion.outExpo,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.25),
                valueColor: const AlwaysStoppedAnimation(Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final step in steps)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: step.done ? null : () => context.push(step.route),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: ThMotion.medium,
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: step.done ? Colors.white : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.6),
                      ),
                      child: step.done
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: ThColors.primary,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        step.label,
                        style: TextStyle(
                          color: Colors.white.withValues(
                            alpha: step.done ? 0.7 : 1,
                          ),
                          decoration: step.done
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (!step.done)
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyDesk extends StatelessWidget {
  const _EmptyDesk({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: ThColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.edit_note_rounded,
            size: 40,
            color: ThColors.primary,
          ),
          const SizedBox(height: 12),
          const Text(
            'Your first story starts here',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pick a destination, pin the places you loved, then lay out the days.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ThColors.muted, height: 1.5),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: onStart, child: const Text('Write a story')),
        ],
      ),
    );
  }
}

// ─────────────────────────────── Studio ─────────────────────────────────────

class StudioScreen extends ConsumerWidget {
  const StudioScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stories = ref.watch(myStudioStoriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stories'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton.filled(
              tooltip: 'New story',
              style: IconButton.styleFrom(
                backgroundColor: ThColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => context.push('/studio/new'),
              icon: const Icon(Icons.add_rounded),
            ),
          ),
        ],
      ),
      body: stories.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your stories',
          message: apiErrorMessage(e),
          action: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
            onPressed: () => ref.invalidate(myStudioStoriesProvider),
            child: const Text('Try again'),
          ),
        ),
        data: (list) {
          if (list.isEmpty) {
            return ThEmptyState(
              icon: Icons.menu_book_outlined,
              title: 'No stories yet',
              message: 'Stories hold your finds and day-by-day plans. Start with one destination.',
              action: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(200, 52)),
                onPressed: () => context.push('/studio/new'),
                child: const Text('Write a story'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(myStudioStoriesProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, index) => FadeSlideIn.index(
                index,
                child: StoryTile(
                  story: list[index],
                  onTap: () => context.push('/studio/${list[index].slug}'),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ──────────────────────────── Create hub ────────────────────────────────────

class CreateHubScreen extends StatelessWidget {
  const CreateHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 120),
          children: [
            FadeSlideIn(
              child: Text(
                'Create',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 4),
            FadeSlideIn.index(
              1,
              child: const Text(
                'What are you making today?',
                style: TextStyle(color: ThColors.muted),
              ),
            ),
            const SizedBox(height: 24),
            FadeSlideIn.index(
              2,
              child: _CreateCard(
                icon: Icons.menu_book_rounded,
                title: 'Story',
                body: 'A destination with your finds, reads and day-by-day plans.',
                accent: true,
                onTap: () => context.push('/studio/new'),
              ),
            ),
            const SizedBox(height: 14),
            FadeSlideIn.index(
              3,
              child: _CreateCard(
                icon: Icons.play_circle_fill_rounded,
                title: 'Short',
                body: 'A vertical clip for Hues, linked to a story, plan or find.',
                onTap: () => context.push('/studio/short'),
              ),
            ),
            const SizedBox(height: 14),
            FadeSlideIn.index(
              4,
              child: _CreateCard(
                icon: Icons.dashboard_customize_rounded,
                title: 'Finds, plans & reads',
                body:
                    'Open a story desk to add finds, day-by-day plans, and long reads.',
                onTap: () => context.go('/studio'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateCard extends StatelessWidget {
  const _CreateCard({
    required this.icon,
    required this.title,
    required this.body,
    this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final fg = accent ? Colors.white : ThColors.foreground;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: accent ? ThColors.primary : ThColors.card,
          borderRadius: BorderRadius.circular(28),
          border: accent ? null : Border.all(color: ThColors.border),
          boxShadow: accent
              ? [
                  BoxShadow(
                    color: ThColors.primary.withValues(alpha: 0.3),
                    blurRadius: 28,
                    offset: const Offset(0, 14),
                  ),
                ]
              : const [],
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: accent
                    ? Colors.white.withValues(alpha: 0.2)
                    : ThColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                icon,
                color: accent ? Colors.white : ThColors.primary,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: TextStyle(
                      color: accent
                          ? Colors.white.withValues(alpha: 0.88)
                          : ThColors.muted,
                      height: 1.4,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_rounded, color: fg),
          ],
        ),
      ),
    );
  }
}
