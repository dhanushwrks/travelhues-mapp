import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/content_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import 'creator_card.dart';
import 'plan_extras.dart';
import 'found_bookings.dart';
import 'planner_models.dart';
import 'refer_sheet.dart';
import 'planner_repository.dart';
import 'share_trip_sheet.dart';

/// Creators for Home and Help.
final homeCreatorsProvider = FutureProvider.autoDispose<List<CreatorListItem>>((
  ref,
) async {
  final page = await ref
      .watch(contentRepositoryProvider)
      .loadCreators(limit: 8);
  return page.items;
});

/// False for a moment while someone signs out.
bool _signedIn(WidgetRef ref) => ref.watch(sessionProvider).value != null;

void openTemplate(BuildContext context, TripCard trip) =>
    context.push('/t/${trip.id}');

/// Visa and entry for a destination, from the API's entry rules.
Future<void> showVisaSheet(BuildContext context, String destination) =>
    showEntrySheet(context, destination);

// ───────────────────────────── Trips ─────────────────────────────

class TripsTabScreen extends ConsumerWidget {
  const TripsTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(myPlansProvider);
    return HuePage(
      title: 'Your trips',
      sub: 'Every plan, booking and ticket in one place',
      onRefresh: () async {
        ref.invalidate(myPlansProvider);
        ref.invalidate(foundInboxProvider);
      },
      actions: [
        TextButton.icon(
          onPressed: () => showJoinTrip(context),
          icon: Icon(Icons.group_add_outlined, size: 20, color: Hue.link),
          label: Text(
            'Join with a code',
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
          ),
        ),
      ],
      children: [
        if (FoundBookingsCard.shows(ref))
          const FoundBookingsCard(key: ValueKey('found')),
        plans.when(
          loading: () => const HueLoading(height: 220),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(myPlansProvider),
          ),
          data: (list) => list.isEmpty
              ? const HueEmpty(
                  title: 'No trips yet',
                  sub: 'Plan one in a minute, or join a trip someone shared with you.',
                  art: 'krabi',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final p in list.where((p) => !p.isPast())) ...[
                      _TripRow(plan: p),
                      const SizedBox(height: 14),
                    ],
                    if (list.any((p) => p.isPast())) ...[
                      if (!list.first.isPast()) const SizedBox(height: 10),
                      Text('PAST TRIPS', style: Hue.label()),
                      const SizedBox(height: 10),
                    ],
                    for (final p in list.where((p) => p.isPast())) ...[
                      _TripRow(plan: p),
                      const SizedBox(height: 14),
                    ],
                  ],
                ),
        ),
        // In the list, not pinned: the bar's raised button sits right below.
        HueButton(
          'Plan a new trip',
          icon: Icons.add_rounded,
          onPressed: () => context.push('/trips/new'),
        ),
        TextButton.icon(
          onPressed: () => context.push('/trips/new?past=1'),
          style: TextButton.styleFrom(
            foregroundColor: Hue.link,
            minimumSize: const Size(44, 44),
          ),
          icon: const Icon(Icons.history_rounded, size: 18),
          label: Text(
            'Add a past trip',
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
          ),
        ),
        // What a creator makes there is public, so it is only on their own side.
        if (!(ref.watch(sessionProvider).value?.isCreator ?? false)) TextButton(
          onPressed: () => context.push('/plans'),
          child: Text(
            'Older trip notebooks',
            style: Hue.body(13, weight: FontWeight.w700, color: Hue.ink2),
          ),
        ),
      ],
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.plan});
  final PlanSummary plan;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(12),
    onTap: () => context.push('/trips/plan/${plan.id}'),
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(width: 84, height: 96, child: StockArt(plan.cover)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: HueBadge(
                        plan.countdown,
                        bg: plan.isCurrent() ? Hue.mint : Hue.hair,
                        fg: Hue.green,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (plan.share.shared)
                    HueAvatars(people: plan.share.faces, size: 28),
                ],
              ),
              const SizedBox(height: 6),
              Text(plan.title, style: Hue.body(15, weight: FontWeight.w700)),
              Text(plan.dateRange, style: Hue.body(12, color: Hue.muted)),
              if (!plan.isOver()) ...[
                const SizedBox(height: 8),
                HueProgress(plan.bookings.pct / 100),
                const SizedBox(height: 4),
                Text(plan.bookings.text, style: Hue.body(11, color: Hue.muted)),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────────── Help ─────────────────────────────

class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key, this.tab = 'Niya'});

  /// Niya, Creator or Community.
  final String tab;

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  late String tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final plans = _signedIn(ref)
        ? (ref.watch(myPlansProvider).asData?.value ?? const <PlanSummary>[])
        : const <PlanSummary>[];
    final creators = ref.watch(homeCreatorsProvider);
    final trips = plans
        .where((p) => p.share.role != 'viewer' && !p.isPast())
        .toList();
    void ask(String question) => trips.isEmpty
        ? context.push('/trips/new')
        : context.push(
            '/trips/plan/${trips.first.id}?ask=${Uri.encodeQueryComponent(question)}',
          );
    return HuePage(
      back: true,
      title: 'Help',
      sub: 'Quick answers, or ask a creator who has been there',
      tab: tab,
      children: [
        HueSegment(
          options: const ['Niya', 'Creator', 'Community'],
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        if (tab == 'Niya') ...[
          HueCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  trips.isEmpty
                      ? 'Niya works on your trip'
                      : 'Ask about ${trips.first.title}',
                  style: Hue.display(20),
                ),
                const SizedBox(height: 4),
                Text(
                  trips.isEmpty
                      ? 'Niya is our AI trip assistant. Plan a trip first, then ask or say what to change.'
                      : 'Niya, our AI trip assistant, knows your days and what is still open. It can also change the plan, and you approve every change.',
                  style: Hue.body(13, color: Hue.muted, height: 1.4),
                ),
                const SizedBox(height: 14),
                HueButton(
                  trips.isEmpty ? 'Plan a trip' : 'Ask Niya',
                  icon: trips.isEmpty ? null : Icons.auto_awesome_rounded,
                  onPressed: () => ask(''),
                ),
              ],
            ),
          ),
          if (trips.isNotEmpty)
            HueChipWrap(
              options: const [
                'What is still to book?',
                'Do I need a visa?',
                'What should I pack?',
                'How much cash do I need?',
              ],
              isSelected: (_) => false,
              onTap: ask,
            ),
          if (trips.length > 1) ...[
            Text('ANOTHER TRIP', style: Hue.label()),
            HueChipWrap(
              options: [for (final t in trips.skip(1).take(5)) t.title],
              isSelected: (_) => false,
              onTap: (title) => context.push(
                '/trips/plan/${trips.skip(1).firstWhere((t) => t.title == title).id}?ask=',
              ),
            ),
          ],
        ],
        if (tab == 'Creator')
          creators.when(
            loading: () => const HueLoading(),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(homeCreatorsProvider),
            ),
            data: (list) => Column(
              children: [
                HueCard(
                  color: Hue.mint,
                  child: Text(
                    'Book a call, send a priority DM, or ask for a custom plan on a creator\'s page.',
                    style: Hue.body(13, color: Hue.green),
                  ),
                ),
                const SizedBox(height: 12),
                for (final c in list) ...[
                  CreatorCard(
                    width: null,
                    creator: c,
                    onTap: () => context.push('/u/${c.username}'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_signedIn(ref)) const ReferCard(),
              ],
            ),
          ),
        if (tab == 'Community')
          HueCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Community questions open soon',
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Travellers will ask and answer here. Until then, creators answer on their pages.',
                  style: Hue.body(13, color: Hue.muted),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
