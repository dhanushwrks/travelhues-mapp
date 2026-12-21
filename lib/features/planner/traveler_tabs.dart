import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/content_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';

final _creatorsProvider = FutureProvider.autoDispose<List<CreatorListItem>>((
  ref,
) async {
  final page = await ref
      .watch(contentRepositoryProvider)
      .loadCreators(limit: 8);
  return page.items;
});

/// Plans need a signed-in traveler; guests see the sign-in prompt instead.
bool _signedIn(WidgetRef ref) => ref.watch(sessionProvider).value != null;

void openTemplate(BuildContext context, TripCard trip) =>
    context.push('/t/${trip.id}');

// ───────────────────────────── Home ─────────────────────────────

class PlannerHomeScreen extends ConsumerWidget {
  const PlannerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final signedIn = session != null;
    final plans = signedIn
        ? ref.watch(myPlansProvider)
        : const AsyncData(<PlanSummary>[]);
    final creatorTrips = ref.watch(
      catalogProvider((country: '', source: 'Creators', mood: '', q: '')),
    );
    final curated = ref.watch(
      catalogProvider((country: '', source: 'TravelHues', mood: '', q: '')),
    );
    final creators = ref.watch(_creatorsProvider);
    final first = (session?.displayName ?? '').split(' ').first;

    Future<void> refresh() async {
      ref.invalidate(myPlansProvider);
      ref.invalidate(catalogProvider);
      ref.invalidate(_creatorsProvider);
    }

    final next = plans.asData?.value.where((p) => p.daysToGo >= 0).firstOrNull;

    return HuePage(
      title: first.isEmpty ? 'Where to next?' : 'Hi $first',
      sub: next == null ? 'Plan it, book it, keep it in one place' : null,
      onRefresh: refresh,
      actions: [
        HueRoundButton(
          icon: Icons.search_rounded,
          label: 'Search trips',
          onTap: () => context.go('/discover'),
        ),
        const SizedBox(width: 8),
        HueRoundButton(
          icon: Icons.person_outline_rounded,
          label: 'Me',
          onTap: () => context.go('/me'),
        ),
      ],
      children: [
        if (next != null)
          _NextTripHero(plan: next)
        else
          _PlanPrompt(signedIn: signedIn),
        _QuickActions(next: next),
        HueSectionHeader(
          'Trips by creators',
          action: 'See all',
          onAction: () => context.go('/discover?source=Creators'),
        ),
        _rail(context, creatorTrips, ref),
        HueSectionHeader(
          'Curated by TravelHues',
          action: 'See all',
          onAction: () => context.go('/discover?source=TravelHues'),
        ),
        _rail(context, curated, ref),
        const HueSectionHeader('Deals from partners', note: 'Sample offers'),
        HueRail(
          height: 150,
          children: [
            for (final d in sampleDeals)
              DealCard(
                kind: d.kind,
                title: d.title,
                sub: d.sub,
                bg: d.bg,
                ink: d.ink,
                label: d.label,
                onTap: () => next != null
                    ? context.push('/trips/plan/${next.id}')
                    : context.push('/trips/new'),
              ),
          ],
        ),
        HueSectionHeader(
          'Creators to follow',
          action: 'See all',
          onAction: () => context.push('/creators'),
        ),
        creators.when(
          loading: () => const HueLoading(height: 120),
          error: (_, _) => const SizedBox.shrink(),
          data: (list) => list.isEmpty
              ? Text(
                  'Creators show up here once they publish.',
                  style: Hue.body(13, color: Hue.muted),
                )
              : HueRail(
                  height: 132,
                  children: [
                    for (var i = 0; i < list.length; i++)
                      SizedBox(
                        width: 108,
                        child: HueCard(
                          padding: const EdgeInsets.all(12),
                          onTap: () => context.push('/u/${list[i].username}'),
                          child: Column(
                            children: [
                              HueAvatar(
                                name: list[i].displayName,
                                image: list[i].avatarUrl.isEmpty
                                    ? 'p${i % 3 + 1}'
                                    : list[i].avatarUrl,
                                size: 52,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                list[i].displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Hue.body(13, weight: FontWeight.w700),
                              ),
                              Text(
                                '${list[i].stories} ${list[i].stories == 1 ? 'story' : 'stories'}',
                                style: Hue.body(11, color: Hue.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _rail(
    BuildContext context,
    AsyncValue<List<TripCard>> trips,
    WidgetRef ref,
  ) => trips.when(
    loading: () => const HueLoading(height: 220),
    error: (e, _) =>
        HueError(error: e, onRetry: () => ref.invalidate(catalogProvider)),
    data: (list) => list.isEmpty
        ? Text('Nothing here yet.', style: Hue.body(13, color: Hue.muted))
        : HueRail(
            children: [
              for (final t in list.take(8))
                TripRailCard(trip: t, onTap: () => openTemplate(context, t)),
            ],
          ),
  );
}

class _NextTripHero extends StatelessWidget {
  const _NextTripHero({required this.plan});
  final PlanSummary plan;

  @override
  Widget build(BuildContext context) {
    final b = plan.bookings;
    return HueCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push('/trips/plan/${plan.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 180,
            child: Stack(
              fit: StackFit.expand,
              children: [
                StockArt(plan.cover),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xB3191613)],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: HueBadge('Your next trip · ${plan.countdown}'),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.title,
                        style: Hue.display(24, color: Colors.white),
                      ),
                      Text(
                        '${plan.dateRange} · ${plan.travellers} ${plan.travellers == 1 ? 'traveller' : 'travellers'}',
                        style: Hue.body(13, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        b.total == 0
                            ? 'Nothing to book yet'
                            : '${b.done} of ${b.total} booked',
                        style: Hue.body(14, weight: FontWeight.w700),
                      ),
                    ),
                    if (b.spent > 0)
                      Text(
                        '${formatInr(b.spent)} paid',
                        style: Hue.body(12, color: Hue.muted),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                HueProgress(b.pct / 100),
                const SizedBox(height: 12),
                HueButton(
                  'Open my plan',
                  onPressed: () => context.push('/trips/plan/${plan.id}'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanPrompt extends StatelessWidget {
  const _PlanPrompt({required this.signedIn});
  final bool signedIn;

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.green,
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PLAN A TRIP', style: Hue.label(color: Hue.peach)),
        const SizedBox(height: 6),
        Text(
          'Answer five questions. Get a day-by-day plan you can book.',
          style: Hue.display(21, color: Colors.white),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () => context.push('/trips/new'),
          style: FilledButton.styleFrom(
            backgroundColor: Hue.peach,
            foregroundColor: Hue.ink,
            minimumSize: const Size(0, 46),
            textStyle: Hue.body(14, weight: FontWeight.w700),
          ),
          child: const Text('Start planning'),
        ),
      ],
    ),
  );
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.next});
  final PlanSummary? next;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        icon: Icons.add_road_rounded,
        label: 'Plan a trip',
        go: () => context.push('/trips/new'),
      ),
      (
        icon: Icons.badge_outlined,
        label: 'e-Visa',
        go: () => showVisaSheet(context, next?.destination ?? ''),
      ),
      (
        icon: Icons.confirmation_number_outlined,
        label: 'Bookings',
        go: () => next != null
            ? context.push('/trips/plan/${next!.id}?tab=bookings')
            : context.go('/trips'),
      ),
      (
        icon: Icons.forum_outlined,
        label: 'Ask a creator',
        go: () => context.go('/help'),
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: HueCard(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              radius: 18,
              onTap: items[i].go,
              child: Column(
                children: [
                  Icon(items[i].icon, color: Hue.green, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    items[i].label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: Hue.body(12, weight: FontWeight.w600, height: 1.2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// What the traveller needs for a visa. General guidance only: the sheet
/// says to confirm on the official site.
Future<void> showVisaSheet(BuildContext context, String destination) {
  final place = destination.isEmpty ? 'your trip' : destination;
  const docs = [
    'Passport valid for 6 months after you return',
    'Recent passport-size photo',
    'Return flight booking',
    'First stay booking',
    'Bank statement for the last 3 months',
  ];
  return showHueSheet<void>(
    context,
    title: 'e-Visa for $place',
    sub: 'What you usually need. Rules change, so check the official site before you apply.',
    builder: (context, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('DOCUMENTS', style: Hue.label()),
              const SizedBox(height: 8),
              for (final d in docs)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: Hue.green,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(d, style: Hue.body(14))),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text('TWO WAYS TO APPLY', style: Hue.label()),
        const SizedBox(height: 8),
        HueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Apply yourself',
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              Text(
                'On the government e-Visa site. Usually 3 to 5 working days.',
                style: Hue.body(13, color: Hue.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        HueCard(
          color: Hue.blush,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Let a visa partner do it',
                style: Hue.body(15, weight: FontWeight.w700, color: Hue.rust),
              ),
              Text(
                'They check your documents and file for you, for a fee. Partner sign-up opens soon.',
                style: Hue.body(13, color: Hue.rust),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────────── Discover ─────────────────────────────

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key, this.source = 'All', this.country = ''});
  final String source;
  final String country;

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  late String source =
      const ['All', 'TravelHues', 'Creators'].contains(widget.source)
      ? widget.source
      : 'All';
  String mood = 'All';
  String q = '';
  final _search = TextEditingController();

  @override
  void didUpdateWidget(covariant DiscoverScreen old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source &&
        const ['All', 'TravelHues', 'Creators'].contains(widget.source)) {
      setState(() => source = widget.source);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(
      catalogProvider((
        country: widget.country,
        source: source,
        mood: mood == 'All' ? '' : mood,
        q: q,
      )),
    );
    return HuePage(
      title: 'Discover',
      sub: 'Ready-made trips by creators and by TravelHues',
      onRefresh: () async => ref.invalidate(catalogProvider),
      children: [
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => setState(() => q = v.trim()),
          style: Hue.body(14),
          decoration: InputDecoration(
            hintText: 'Search a place, a country or a creator',
            hintStyle: Hue.body(14, color: Hue.faint),
            prefixIcon: const Icon(Icons.search_rounded, color: Hue.muted),
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () => setState(() {
                      _search.clear();
                      q = '';
                    }),
                    icon: const Icon(Icons.close_rounded),
                  ),
            filled: true,
            fillColor: Hue.white,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: const BorderSide(color: Hue.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: const BorderSide(color: Hue.line),
            ),
          ),
        ),
        HueSegment(
          options: const ['All', 'TravelHues', 'Creators'],
          value: source,
          onChanged: (v) => setState(() => source = v),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final m in const [
                'All',
                'Beaches',
                'Food',
                'Culture',
                'Mountains',
              ]) ...[
                HueChip(
                  m,
                  selected: mood == m,
                  onTap: () => setState(() => mood = m),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        trips.when(
          loading: () => const Column(
            children: [
              HueLoading(height: 230),
              SizedBox(height: 14),
              HueLoading(height: 230),
            ],
          ),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(catalogProvider),
          ),
          data: (list) => list.isEmpty
              ? HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No trips match that',
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Try another mood, or plan your own.',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                      const SizedBox(height: 12),
                      HueButton(
                        'Plan my own trip',
                        secondary: true,
                        expand: false,
                        onPressed: () => context.push('/trips/new'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final t in list) ...[
                      TripListCard(
                        trip: t,
                        onTap: () => openTemplate(context, t),
                      ),
                      const SizedBox(height: 14),
                    ],
                  ],
                ),
        ),
        Row(
          children: [
            Expanded(
              child: HueButton(
                'Short videos',
                secondary: true,
                onPressed: () => context.push('/hues'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: HueButton(
                'Places to go',
                secondary: true,
                onPressed: () => context.push('/explore'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ───────────────────────────── Trips ─────────────────────────────

class TripsTabScreen extends ConsumerWidget {
  const TripsTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_signedIn(ref)) {
      return HuePage(
        title: 'Your trips',
        children: [_SignInCard(next: '/trips')],
      );
    }
    final plans = ref.watch(myPlansProvider);
    return HuePage(
      title: 'Your trips',
      sub: 'Every plan, booking and ticket in one place',
      onRefresh: () async => ref.invalidate(myPlansProvider),
      footer: HueButton(
        'Plan a new trip',
        icon: Icons.add_rounded,
        onPressed: () => context.push('/trips/new'),
      ),
      children: [
        plans.when(
          loading: () => const HueLoading(height: 220),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(myPlansProvider),
          ),
          data: (list) => list.isEmpty
              ? HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('No trips yet', style: Hue.display(20)),
                      const SizedBox(height: 4),
                      Text(
                        'Use a creator trip, ask AI for a draft, or plan it yourself.',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final p in list) ...[
                      _TripRow(plan: p),
                      const SizedBox(height: 14),
                    ],
                  ],
                ),
        ),
        HueCard(
          color: Hue.blush,
          child: Row(
            children: [
              const KindMark('Stay', size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Book stays through partners',
                      style: Hue.body(
                        14,
                        weight: FontWeight.w700,
                        color: Hue.rust,
                      ),
                    ),
                    Text(
                      'Each stay in a plan shows three partner prices.',
                      style: Hue.body(12, color: Hue.rust),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        TextButton(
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
              HueBadge(
                plan.countdown,
                bg: plan.daysToGo >= 0 ? Hue.mint : Hue.hair,
                fg: Hue.green,
              ),
              const SizedBox(height: 6),
              Text(plan.title, style: Hue.body(15, weight: FontWeight.w700)),
              Text(
                '${plan.dateRange} · ${plan.modeTag}',
                style: Hue.body(12, color: Hue.muted),
              ),
              const SizedBox(height: 8),
              HueProgress(plan.bookings.pct / 100),
              const SizedBox(height: 4),
              Text(plan.bookings.text, style: Hue.body(11, color: Hue.muted)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SignInCard extends StatelessWidget {
  const _SignInCard({required this.next});
  final String next;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Sign in to keep your trips', style: Hue.display(20)),
        const SizedBox(height: 4),
        Text(
          'Your plans, bookings and tickets are saved to your account.',
          style: Hue.body(13, color: Hue.muted),
        ),
        const SizedBox(height: 14),
        HueButton(
          'Sign in',
          onPressed: () =>
              context.push('/login/user?next=${Uri.encodeComponent(next)}'),
        ),
        const SizedBox(height: 8),
        HueButton(
          'Start planning first',
          secondary: true,
          onPressed: () => context.push('/trips/new'),
        ),
      ],
    ),
  );
}

// ───────────────────────────── Help ─────────────────────────────

class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key});

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  String tab = 'AI';
  final List<({bool me, String text})> chat = [];

  void _ask(String question, List<PlanSummary> plans) {
    final next = plans.where((p) => p.daysToGo >= 0).firstOrNull;
    final String answer;
    if (question.startsWith('What is left')) {
      answer = next == null
          ? 'You have no upcoming trip yet. Start one from Trips and I will keep track of what is left to book.'
          : '${next.title}: ${next.bookings.text}. Open the plan and tap Book on any item to compare three partner prices.';
    } else if (question.startsWith('Do I need')) {
      answer = 'Open the e-Visa checklist from Home. It lists the usual documents; always confirm on the official site.';
    } else if (question.startsWith('Change a day')) {
      answer = next == null
          ? 'Make a plan first, then you can add places, food and transfers to any day.'
          : 'Open ${next.title}, pick the day, and tap Add to put in places, food, activities or a note.';
    } else {
      answer = 'A creator who has been there can help. Switch to the Creator tab to book a call or send a priority DM.';
    }
    setState(
      () => chat
        ..add((me: true, text: question))
        ..add((me: false, text: answer)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plans = _signedIn(ref)
        ? (ref.watch(myPlansProvider).asData?.value ?? const <PlanSummary>[])
        : const <PlanSummary>[];
    final creators = ref.watch(_creatorsProvider);
    const questions = [
      'What is left to book?',
      'Do I need a visa?',
      'Change a day in my plan',
      'Talk to someone who has been',
    ];
    return HuePage(
      title: 'Help',
      sub: 'Quick answers, or ask a creator who has been there',
      children: [
        HueSegment(
          options: const ['AI', 'Creator', 'Community'],
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        if (tab == 'AI') ...[
          for (final m in chat)
            Align(
              alignment: m.me ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 300),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: m.me ? Hue.ink : Hue.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: m.me ? null : Hue.cardShadow,
                ),
                child: Text(
                  m.text,
                  style: Hue.body(
                    14,
                    color: m.me ? Colors.white : Hue.ink,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          if (chat.isEmpty)
            HueCard(
              child: Text(
                'Pick a question. Answers use your saved trips.',
                style: Hue.body(14, color: Hue.ink2),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in questions)
                HueChip(q, selected: false, onTap: () => _ask(q, plans)),
            ],
          ),
        ],
        if (tab == 'Creator')
          creators.when(
            loading: () => const HueLoading(),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(_creatorsProvider),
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
                for (var i = 0; i < list.length; i++) ...[
                  HueCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => context.push('/u/${list[i].username}'),
                    child: Row(
                      children: [
                        HueAvatar(
                          name: list[i].displayName,
                          image: list[i].avatarUrl.isEmpty
                              ? 'p${i % 3 + 1}'
                              : list[i].avatarUrl,
                          size: 48,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                list[i].displayName,
                                style: Hue.body(15, weight: FontWeight.w700),
                              ),
                              Text(
                                list[i].blurb.isEmpty
                                    ? '${list[i].countries} countries'
                                    : list[i].blurb,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Hue.body(12, color: Hue.muted),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Hue.muted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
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

// ───────────────────────────── Me ─────────────────────────────

class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    if (session == null) {
      return HuePage(
        title: 'Me',
        children: [_SignInCard(next: '/me')],
      );
    }
    final plans =
        ref.watch(myPlansProvider).asData?.value ?? const <PlanSummary>[];
    final booked = plans.fold<int>(0, (n, p) => n + p.bookings.done);
    final places = {for (final p in plans) ...p.places}.length;
    final rows = [
      (
        icon: Icons.bookmark_border_rounded,
        label: 'Saved trips',
        go: '/account/saved',
      ),
      (
        icon: Icons.lock_open_rounded,
        label: 'Plans you bought',
        go: '/discover',
      ),
      (
        icon: Icons.confirmation_number_outlined,
        label: 'Bookings',
        go: '/trips',
      ),
      (icon: Icons.forum_outlined, label: 'Calls and DMs', go: '/help'),
      (icon: Icons.badge_outlined, label: 'Passports and visas', go: ''),
      (
        icon: Icons.settings_outlined,
        label: 'Profile and settings',
        go: '/account',
      ),
    ];
    return HuePage(
      title: session.displayName.isEmpty ? 'Me' : session.displayName,
      sub: '@${session.username}',
      children: [
        Row(
          children: [
            for (final s in [
              (n: plans.length, l: 'Trips'),
              (n: places, l: 'Places'),
              (n: booked, l: 'Booked'),
            ]) ...[
              Expanded(
                child: HueCard(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Column(
                    children: [
                      Text('${s.n}', style: Hue.display(24)),
                      Text(s.l, style: Hue.body(12, color: Hue.muted)),
                    ],
                  ),
                ),
              ),
              if (s.l != 'Booked') const SizedBox(width: 10),
            ],
          ],
        ),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                ListTile(
                  shape: i == 0
                      ? null
                      : const Border(top: BorderSide(color: Hue.hair)),
                  leading: Icon(rows[i].icon, color: Hue.green),
                  title: Text(
                    rows[i].label,
                    style: Hue.body(14, weight: FontWeight.w600),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: Hue.muted,
                  ),
                  onTap: () => rows[i].go.isEmpty
                      ? showVisaSheet(
                          context,
                          plans.firstOrNull?.destination ?? '',
                        )
                      : rows[i].go.startsWith('/account')
                      ? context.push(rows[i].go)
                      : context.go(rows[i].go),
                ),
            ],
          ),
        ),
        if (session.role == SessionRole.traveler)
          HueCard(
            color: Hue.ink,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('BECOME A CREATOR', style: Hue.label(color: Hue.peach)),
                const SizedBox(height: 6),
                Text(
                  'Sell your trips, take calls and earn from bookings.',
                  style: Hue.display(19, color: Colors.white),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => context.push('/join'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Hue.peach,
                    foregroundColor: Hue.ink,
                    textStyle: Hue.body(14, weight: FontWeight.w700),
                  ),
                  child: const Text('Apply to join'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
