import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../account/account_screen.dart' show meProvider;
import 'book_with.dart';
import 'home_destinations.dart';
import 'nearby_rail.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'traveler_tabs.dart';

const _allTrips = (country: '', source: '', mood: '', q: '');

/// Home: the next trip and what it still needs, then ideas to scroll through.
/// Everything on it does something when tapped, and nothing is made up.
class PlannerHomeScreen extends ConsumerWidget {
  const PlannerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final plans = session == null
        ? const AsyncData(<PlanSummary>[])
        : ref.watch(myPlansProvider);
    final next = plans.asData?.value.where((p) => p.daysToGo >= 0).firstOrNull;
    final country = next?.destination ?? 'Thailand';
    final trips = ref.watch(catalogProvider(_allTrips));
    final things = ref.watch(thingsProvider(country)).asData?.value ?? const [];
    final places = ref.watch(destinationsProvider).asData?.value ?? const [];
    // Indian until the profile says otherwise, as everywhere in the app.
    final passport = session == null
        ? ''
        : ref.watch(meProvider).asData?.value?.country ?? '';
    final indian = passport.isEmpty || passport.toUpperCase() == 'IN';
    final creators = ref.watch(homeCreatorsProvider).asData?.value ?? const [];
    final byCreators = [
      for (final t in trips.asData?.value ?? const <TripCard>[])
        if (t.creator != null) t,
    ];
    final first = (session?.displayName ?? '').split(' ').first;

    Future<void> refresh() async {
      ref.invalidate(myPlansProvider);
      ref.invalidate(catalogProvider);
      ref.invalidate(thingsProvider);
      ref.invalidate(destinationsProvider);
      ref.invalidate(homeCreatorsProvider);
      if (next != null) ref.invalidate(planProvider(next.id));
    }

    return HuePage(
      title: first.isEmpty ? 'Where to next?' : 'Hi $first',
      sub: next == null ? 'Plan it, book it, keep it in one place' : null,
      titleScrolls: true,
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _NextTripHero(plan: next),
              _GetReady(planId: next.id),
            ],
          )
        else if (plans.isLoading)
          const HueLoading(height: 220)
        else
          const _IdeaBox(),
        _QuickActions(next: next),
        trips.when(
          loading: () => const HueLoading(height: 320),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(catalogProvider),
          ),
          data: (list) =>
              list.isEmpty ? const SizedBox.shrink() : _MoodDeck(trips: list),
        ),
        if (things.isNotEmpty) _ThingsToDo(country: country, items: things),
        if (places.isNotEmpty)
          _WhereTo(
            places: [
              for (final p in places)
                // The rest have a place of their own further down.
                if (!indian || p.visaFree == null || p.name == 'Thailand') p,
            ],
          ),
        if (_sayIt[country] case final words?) _SayIt(words),
        if (creators.isNotEmpty) ...[
          HueSectionHeader(
            'Creators to follow',
            action: 'See all',
            onAction: () => context.push('/creators'),
          ),
          HueRail(
            height: 136,
            children: [
              for (final (i, c) in creators.indexed)
                SizedBox(
                  width: 112,
                  child: HueCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => context.push('/u/${c.username}'),
                    child: Column(
                      children: [
                        HueAvatar(
                          name: c.displayName,
                          image: c.avatarUrl.isEmpty
                              ? 'p${i % 3 + 1}'
                              : c.avatarUrl,
                          size: 56,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          c.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(13, weight: FontWeight.w700),
                        ),
                        Text(
                          '${c.stories} ${c.stories == 1 ? 'story' : 'stories'}',
                          style: Hue.body(12, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (next != null) const _IdeaBox(again: true),
        if (byCreators.isNotEmpty) ...[
          HueSectionHeader(
            'Take a creator\u2019s trip',
            action: 'See all',
            onAction: () => context.go('/discover?source=Creators'),
          ),
          HueRail(
            height: 268,
            children: [
              for (final t in byCreators)
                SizedBox(
                  width: 270,
                  child: TripListCard(
                    trip: t,
                    titleLines: 2,
                    onTap: () => openTemplate(context, t),
                  ),
                ),
            ],
          ),
        ],
        if (places.any((p) => p.budget != null)) TripCosts(places: places),
        if (indian && places.any((p) => p.visaFree != null))
          VisaFreeRail(places: places),
      ],
    );
  }
}

/// Say what you want; the start page reads it. The chips are starting points.
class _IdeaBox extends StatefulWidget {
  const _IdeaBox({this.again = false});

  /// Shown further down, for someone who already has a trip.
  final bool again;

  @override
  State<_IdeaBox> createState() => _IdeaBoxState();
}

class _IdeaBoxState extends State<_IdeaBox> {
  final _text = TextEditingController();
  static const _ideas = [
    'Krabi beaches, 5 days',
    'Bangkok food weekend',
    'Chiang Mai with parents',
    'Phuket with kids, a week',
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go(String wish) {
    FocusManager.instance.primaryFocus?.unfocus();
    context.push(
      wish.trim().isEmpty
          ? '/trips/new'
          : '/trips/new?wish=${Uri.encodeQueryComponent(wish.trim())}',
    );
  }

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.ink,
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.again
              ? 'Another trip in mind?'
              : 'What trip are you thinking of?',
          style: Hue.display(22, color: Colors.white),
        ),
        const SizedBox(height: 4),
        Text(
          'Say it in a few words. We turn it into days.',
          style: Hue.body(14, color: Colors.white),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _text,
          textInputAction: TextInputAction.go,
          onSubmitted: _go,
          maxLength: 300,
          style: Hue.body(15),
          decoration: InputDecoration(
            hintText: '5 days in Krabi with friends',
            hintStyle: Hue.body(15, color: Hue.muted),
            counterText: '',
            filled: true,
            fillColor: Hue.white,
            contentPadding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            enabledBorder: _border,
            focusedBorder: _border,
            border: _border,
            suffixIcon: IconButton(
              tooltip: 'Plan this trip',
              onPressed: () => _go(_text.text),
              icon: const Icon(
                Icons.arrow_circle_right_rounded,
                size: 32,
                color: Hue.link,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final idea in _ideas.take(widget.again ? 2 : 4))
              // Not a Chip: the app theme gives those a white fill.
              Material(
                color: const Color(0x26FFFFFF),
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _go(idea),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        idea,
                        style: Hue.body(
                          14,
                          weight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  static final _border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide.none,
  );
}

/// What the next trip still needs. Tick things off without opening it.
class _GetReady extends ConsumerWidget {
  const _GetReady({required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planProvider(planId)).asData?.value;
    if (plan == null || !plan.canEdit) return const SizedBox.shrink();
    // Flights and stays that are missing have their own rows.
    final missing = {
      for (final t in plan.todo) t.kind == 'Flight' ? 'flights' : 'stay',
    };
    final checks = plan.checks
        .where((c) => !c.optional && !missing.contains(c.id))
        .toList();
    final left = checks.where((c) => !c.done).toList();
    final stays = plan.todo.where((t) => t.kind == 'Stay').toList();
    final flights = plan.todo.where((t) => t.kind == 'Flight').toList();
    void open([String tab = '']) =>
        context.push('/trips/plan/$planId${tab.isEmpty ? '' : '?tab=$tab'}');
    Future<void> tick(PlanCheck c, bool done) async {
      HapticFeedback.selectionClick();
      try {
        await ref.read(planProvider(planId).notifier).setCheck(c.id, done);
        if (!context.mounted || !done) return;
        hueToast(
          context,
          'Done: ${c.title}',
          action: 'Undo',
          onAction: () => tick(c, false),
        );
      } catch (e) {
        if (context.mounted) hueToast(context, hueError(e));
      }
    }

    final rows = <Widget>[
      if (flights.isNotEmpty)
        _ReadyRow(
          key: const ValueKey('flights'),
          title: 'Flights',
          sub: 'Not added yet',
          kind: 'Flight',
          onTap: open,
        ),
      for (final stay in stays)
        _ReadyRow(
          key: ValueKey('stay ${stay.place} ${stay.day}'),
          title: 'A stay in ${stay.place}',
          sub:
              '${stay.nights} ${stay.nights == 1 ? 'night' : 'nights'} from ${plan.answers.dayLabel(stay.day)}',
          kind: 'Stay',
          onTap: open,
        ),
      for (final c in left)
        _ReadyRow(
          key: ValueKey(c.id),
          title: c.title,
          sub: c.sub,
          onTick: c.id == 'passport' ? null : () => tick(c, true),
          onTap: () => open('checks'),
        ),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    final shown = rows.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        HueSectionHeader(
          'Get ready',
          note: rows.length == 1
              ? '1 thing left'
              : '${rows.length} things left',
        ),
        const SizedBox(height: 8),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                for (final (i, row) in shown.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: Hue.hair),
                  row,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReadyRow extends StatelessWidget {
  const _ReadyRow({
    super.key,
    required this.title,
    required this.sub,
    required this.onTap,
    this.kind = '',
    this.onTick,
  });
  final String title;
  final String sub;
  final String kind;
  final VoidCallback onTap;
  final VoidCallback? onTick;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          if (onTick != null)
            IconButton(
              tooltip: 'Mark done: $title',
              onPressed: onTick,
              icon: const Icon(
                Icons.circle_outlined,
                size: 26,
                color: Hue.link,
              ),
            )
          else
            SizedBox(
              width: 48,
              height: 48,
              child: Center(child: KindMark(kind, size: 36)),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Hue.body(15, weight: FontWeight.w700)),
                if (sub.isNotEmpty)
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(13, color: Hue.muted),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Hue.muted),
        ],
      ),
    ),
  );
}

/// Pick a mood, then swipe through the trips that fit it.
class _MoodDeck extends StatefulWidget {
  const _MoodDeck({required this.trips});
  final List<TripCard> trips;

  @override
  State<_MoodDeck> createState() => _MoodDeckState();
}

class _MoodDeckState extends State<_MoodDeck> {
  String _mood = '';
  int _at = 0;
  PageController _pages = PageController(viewportFraction: 0.88);

  static const _icons = {
    'Beaches': Icons.beach_access_rounded,
    'Food': Icons.ramen_dining_rounded,
    'Culture': Icons.temple_buddhist_rounded,
    'Mountains': Icons.terrain_rounded,
  };

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _pick(String mood) {
    HapticFeedback.selectionClick();
    final old = _pages;
    setState(() {
      _mood = _mood == mood ? '' : mood;
      _at = 0;
      _pages = PageController(viewportFraction: 0.88);
    });
    // The old deck is still fading out.
    Future.delayed(const Duration(milliseconds: 600), old.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final moods = [
      for (final m in _icons.keys)
        if (widget.trips.any((t) => t.mood == m)) m,
    ];
    final trips = [
      for (final t in widget.trips)
        if (_mood.isEmpty || t.mood == _mood) t,
    ];
    if (_at >= trips.length) _at = 0;
    final pages = _pages;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HueSectionHeader('What are you in the mood for?'),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (i, m) in moods.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _mood == m,
                  child: GestureDetector(
                    onTap: () => _pick(m),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: _mood == m ? Hue.brand : Hue.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _mood == m ? Hue.brand : Hue.line,
                        ),
                        boxShadow: Hue.cardShadow,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            _icons[m],
                            size: 24,
                            color: _mood == m ? Hue.white : Hue.brand,
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              m,
                              style: Hue.body(
                                13,
                                weight: FontWeight.w600,
                                color: _mood == m ? Colors.white : Hue.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 300,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: PageView.builder(
              key: ValueKey(_mood),
              controller: pages,
              clipBehavior: Clip.none,
              padEnds: false,
              itemCount: trips.length,
              onPageChanged: (i) => setState(() => _at = i),
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _DeckCard(trip: trips[i], index: i, pages: pages),
              ),
            ),
          ),
        ),
        if (trips.length > 1) ...[
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < trips.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _at ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _at ? Hue.brand : Hue.faint,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DeckCard extends StatelessWidget {
  const _DeckCard({
    required this.trip,
    required this.index,
    required this.pages,
  });
  final TripCard trip;
  final int index;
  final PageController pages;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Material(
      color: Hue.sand,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openTemplate(context, trip),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The picture trails the card a little as it is swiped.
            AnimatedBuilder(
              animation: pages,
              builder: (_, child) {
                final at =
                    pages.hasClients && pages.position.hasContentDimensions
                    ? pages.page ?? 0
                    : 0.0;
                final shift = still ? 0.0 : (index - at).clamp(-1.0, 1.0);
                return Transform.translate(
                  offset: Offset(shift * -26, 0),
                  child: Transform.scale(scale: 1.18, child: child),
                );
              },
              child: StockArt(trip.cover),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xD912232A)],
                  stops: [0.35, 1],
                ),
              ),
            ),
            Positioned(
              left: 14,
              top: 14,
              child: HueBadge(priceText(trip.price)),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trip.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.display(23, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      '${trip.days} days',
                      trip.places.join(', '),
                    ].where((e) => e.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(14, color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (trip.creator case final c?)
                        HueAvatar(
                          name: c.displayName,
                          image: c.avatarUrl,
                          size: 26,
                        )
                      else
                        const HueLogo(size: 26),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          trip.creator?.displayName ?? 'Travelhues',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(
                            13,
                            weight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Activities with where to book them, and one tap into the next trip.
class _ThingsToDo extends ConsumerWidget {
  const _ThingsToDo({required this.country, required this.items});
  final String country;
  final List<ThingToDo> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = ref
        .watch(myPlansProvider)
        .asData
        ?.value
        .where((p) => p.daysToGo >= 0 && p.share.role != 'viewer')
        .firstOrNull;
    const colors = [
      (Hue.blush, Hue.rust),
      (Hue.mint, Hue.green),
      (Hue.sand, Hue.ink),
    ];

    Future<void> add(ThingToDo t) async {
      try {
        final plan = await ref.read(planProvider(next!.id).future);
        final day = plan.days.where((d) => d.place == t.place).firstOrNull;
        if (day == null) return;
        await ref.read(planProvider(next.id).notifier).addItem({
          'day': day.n,
          'kind': 'Activity',
          'title': t.title,
          'source': 'partner',
        });
        if (!context.mounted) return;
        hueToast(
          context,
          'Added to day ${day.n}',
          action: 'Open',
          onAction: () => context.push('/trips/plan/${next.id}?day=${day.n}'),
        );
      } catch (e) {
        if (context.mounted) hueToast(context, hueError(e));
      }
    }

    void open(ThingToDo t) {
      final onTrip = next != null && next.places.contains(t.place);
      showThingSheet(
        context,
        title: t.title,
        about: PlaceAsk(
          name: t.title,
          place: t.place,
          destination: country,
          kind: 'Activity',
        ),
        links: t.bookAt,
        surface: 'home',
        tripId: onTrip ? next.id : '',
        action: onTrip ? 'Add to ${next.title}' : 'Plan a trip to ${t.place}',
        onAction: () => onTrip
            ? add(t)
            : context.push(
                '/trips/new?wish=${Uri.encodeQueryComponent('A trip to ${t.place}, $country. I want to do: ${t.title}')}',
              ),
        more: [
          NearbyRail(
            ask: NearbyAsk(
              want: 'do',
              destination: country,
              place: t.place,
              name: t.title,
            ),
            surface: 'home-do',
            title: 'More to do in ${t.place}',
          ),
          NearbyRail(
            ask: NearbyAsk(want: 'stay', destination: country, place: t.place),
            surface: 'home-stay',
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader('Things to do in $country'),
        const SizedBox(height: 10),
        HueRail(
          height: 156,
          children: [
            for (final (i, t) in items.indexed)
              SizedBox(
                width: 188,
                child: HueCard(
                  color: colors[i % colors.length].$1,
                  padding: const EdgeInsets.all(14),
                  onTap: () => open(t),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.place,
                        style: Hue.body(
                          13,
                          weight: FontWeight.w600,
                          color: colors[i % colors.length].$2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Text(
                          t.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.display(
                            18,
                            color: colors[i % colors.length].$2,
                            height: 1.2,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final link in t.bookAt) ...[
                            PartnerMark(link.partner, size: 26),
                            const SizedBox(width: 6),
                          ],
                          const Spacer(),
                          Text(
                            'Book',
                            style: Hue.body(
                              14,
                              weight: FontWeight.w700,
                              color: colors[i % colors.length].$2,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Every country we plan. A tap starts a trip there.
class _WhereTo extends StatelessWidget {
  const _WhereTo({required this.places});
  final List<DestinationPreset> places;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const HueSectionHeader('Where to?'),
      const SizedBox(height: 10),
      HueRail(
        height: 190,
        children: [
          for (final p in places)
            SizedBox(
              width: 140,
              child: Material(
                color: Hue.sand,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push(
                    '/trips/new?to=${Uri.encodeQueryComponent(p.name)}',
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      StockArt(p.cover),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xCC12232A)],
                            stops: [0.4, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: Hue.display(20, color: Colors.white),
                            ),
                            Text(
                              p.sub,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(
                                12,
                                color: Colors.white,
                                height: 1.3,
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
        ],
      ),
    ],
  );
}

/// A few words of Thai. Tap a card to turn it over.
typedef _Words = ({
  String title,
  String sub,
  List<(String, String, String)> list,
});

const _indonesian = (
  title: 'Say it in Indonesian',
  sub: 'Tap a card. People answer a smile and a "terima kasih" everywhere.',
  list: [
    ('Hello', 'Halo', 'ha-lo'),
    ('Thank you', 'Terima kasih', 'te-ree-ma ka-see'),
    ('How much?', 'Berapa harganya?', 'be-ra-pa har-ga-nya'),
    ('Not spicy', 'Tidak pedas', 'tee-dak pe-das'),
    ('Delicious', 'Enak', 'eh-nak'),
    ('Where is the toilet?', 'Di mana toilet?', 'dee ma-na toy-let'),
  ],
);

const Map<String, _Words> _sayIt = {
  'Thailand': (
    title: 'Say it in Thai',
    sub: 'Tap a card. End with kha if you are a woman, khrap if you are a man.',
    list: [
      ('Hello', 'สวัสดี', 'sa-wat-dee'),
      ('Thank you', 'ขอบคุณ', 'khop-khun'),
      ('How much?', 'เท่าไหร่', 'tao-rai'),
      ('Not spicy', 'ไม่เผ็ด', 'mai phet'),
      ('Delicious', 'อร่อย', 'a-roi'),
      ('Where is the toilet?', 'ห้องน้ำอยู่ที่ไหน', 'hong-nam yoo tee-nai'),
    ],
  ),
  'Indonesia': _indonesian,
  'Bali': _indonesian,
  'Malaysia': (
    title: 'Say it in Malay',
    sub: 'Tap a card. English works in most places, and Malay gets a smile.',
    list: [
      ('Hello', 'Helo', 'he-lo'),
      ('Thank you', 'Terima kasih', 'te-ree-ma ka-see'),
      ('How much?', 'Berapa harganya?', 'be-ra-pa har-ga-nya'),
      ('Not spicy', 'Tak pedas', 'tak pe-das'),
      ('Delicious', 'Sedap', 'se-dap'),
      ('Where is the toilet?', 'Tandas di mana?', 'tan-das dee ma-na'),
    ],
  ),
};

class _SayIt extends StatelessWidget {
  const _SayIt(this.words);
  final _Words words;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueSectionHeader(words.title),
      const SizedBox(height: 2),
      Text(words.sub, style: Hue.body(13, color: Hue.muted, height: 1.4)),
      const SizedBox(height: 10),
      HueRail(
        height: 104,
        children: [
          for (final w in words.list) _FlipCard(key: ValueKey(w.$2), word: w),
        ],
      ),
    ],
  );
}

class _FlipCard extends StatefulWidget {
  const _FlipCard({super.key, required this.word});
  final (String, String, String) word;

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard> {
  bool _thai = false;

  @override
  Widget build(BuildContext context) {
    final (english, local, sound) = widget.word;
    return Semantics(
      button: true,
      label: _thai ? '$english: $sound' : '$english. Tap for how to say it',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _thai = !_thai);
        },
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _thai ? 1 : 0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 320),
          curve: Curves.easeInOut,
          builder: (_, t, _) {
            final back = t > 0.5;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY((back ? t - 1 : t) * 3.14159),
              child: Container(
                width: 150,
                padding: const EdgeInsets.all(12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: back ? Hue.ink : Hue.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: back ? Hue.ink : Hue.line),
                  boxShadow: Hue.cardShadow,
                ),
                child: back
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            sound,
                            textAlign: TextAlign.center,
                            style: Hue.body(
                              16,
                              weight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            local,
                            textAlign: TextAlign.center,
                            style: Hue.body(14, color: Hue.peach),
                          ),
                        ],
                      )
                    : Text(
                        english,
                        textAlign: TextAlign.center,
                        style: Hue.display(18),
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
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
                      colors: [Colors.transparent, Color(0xB312232A)],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: HueBadge('Your next trip · ${plan.countdown}'),
                ),
                if (plan.share.shared)
                  Positioned(
                    right: 14,
                    top: 10,
                    child: HueAvatars(people: plan.share.faces, size: 32),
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

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.next});
  final PlanSummary? next;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        icon: Icons.add_road_rounded,
        label: 'New trip',
        go: () => context.push('/trips/new'),
      ),
      (
        icon: Icons.badge_outlined,
        label: 'Visa & entry',
        go: () => next != null
            ? context.push('/trips/plan/${next!.id}?tab=checks')
            : context.push('/account/travelers'),
      ),
      (
        icon: Icons.confirmation_number_outlined,
        label: 'Bookings',
        go: () => next != null
            ? context.push('/trips/plan/${next!.id}?tab=bookings')
            : context.go('/trips'),
      ),
      (
        icon: Icons.auto_awesome_rounded,
        label: 'Ask AI',
        go: () => next != null
            ? context.push('/trips/plan/${next!.id}?ask=')
            : context.push('/help'),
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
                  Icon(items[i].icon, color: Hue.link, size: 22),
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
