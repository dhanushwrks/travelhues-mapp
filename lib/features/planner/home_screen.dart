import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../onboarding/finish_setup_card.dart';
import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import '../../shared/voice.dart';
import '../account/account_screen.dart' show meProvider;
import 'book_with.dart';
import 'creator_card.dart';
import 'home_destinations.dart';
import 'add_to_day.dart';
import '../india/india_models.dart';
import '../india/india_parts.dart';
import '../notifications/notifications.dart';
import '../notifications/notifications_screen.dart' show NoticeBell;
import '../places/place_page_screen.dart' show guideCountriesProvider;
import 'month_guides_rail.dart';
import 'nearby_rail.dart';
import 'found_bookings.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'say_it.dart';
import 'season_cards.dart';
import 'traveler_tabs.dart';
import 'trip_mode.dart';
import 'trip_offline.dart';
import 'trip_reels.dart';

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
    // A trip that is going on comes before the next one.
    final current = [...?plans.asData?.value.where((p) => p.isCurrent())];
    final next =
        current.where((p) => p.isLive()).firstOrNull ?? current.firstOrNull;
    final country = next?.destination ?? 'Thailand';
    final trips = ref.watch(catalogProvider(_allTrips));
    final things = ref.watch(thingsProvider(country)).asData?.value ?? const [];
    // Extras: when one does not load, Home simply goes without it.
    final seasons = ref.watch(seasonsProvider).asData?.value ?? const [];
    final month = ref.watch(monthGuidesProvider).asData?.value;
    final india = ref.watch(indiaStatesProvider).asData?.value ?? const [];
    final reels = ref.watch(tripReelsProvider).asData?.value ?? const [];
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
      ref.invalidate(foundInboxProvider);
      ref.invalidate(inboxProvider);
      ref.invalidate(catalogProvider);
      ref.invalidate(thingsProvider);
      ref.invalidate(destinationsProvider);
      ref.invalidate(homeCreatorsProvider);
      ref.invalidate(seasonsProvider);
      ref.invalidate(monthGuidesProvider);
      ref.invalidate(guideCountriesProvider);
      ref.invalidate(indiaStatesProvider);
      ref.invalidate(tripReelsProvider);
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
        if (session != null) ...[const NoticeBell(), const SizedBox(width: 8)],
        HueRoundButton(
          icon: Icons.person_outline_rounded,
          label: 'Me',
          onTap: () => context.go('/me'),
        ),
      ],
      children: [
        if (session != null && OfflineNote.shows(ref))
          const OfflineNote(key: ValueKey('offline')),
        // Named, so a part that comes late fades in and the rest stay put.
        if (FoundBookingsCard.shows(ref))
          const FoundBookingsCard(key: ValueKey('found')),
        KeyedSubtree(
          key: const ValueKey('top'),
          child: next != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (next.isLive())
                      TripNowCard(planId: next.id)
                    else ...[
                      if (next.canStart()) ...[
                        StartTripCard(trip: next),
                        const SizedBox(height: 12),
                      ],
                      _NextTripHero(plan: next),
                      _GetReady(planId: next.id),
                    ],
                  ],
                )
              : plans.isLoading
              ? const HueLoading(height: 220)
              : const _IdeaBox(),
        ),
        if (FinishSetupCard.shows(ref))
          const FinishSetupCard(key: ValueKey('setup')),
        _QuickActions(key: const ValueKey('actions'), next: next),
        if (seasons.isNotEmpty)
          SeasonDeck(key: const ValueKey('seasons'), cards: seasons),
        if (month != null && month.guides.isNotEmpty)
          MonthGuidesRail(key: const ValueKey('month'), month: month),
        if (india.isNotEmpty)
          ExploreIndia(key: const ValueKey('india'), states: india),
        // Ideas can wait for a connection; the trip above cannot.
        if (trips.hasValue || !ref.watch(offlineProvider))
          KeyedSubtree(
            key: const ValueKey('mood'),
            child: trips.when(
              loading: () => const HueLoading(height: 320),
              error: (e, _) => HueError(
                error: e,
                onRetry: () => ref.invalidate(catalogProvider),
              ),
              data: (list) => list.isEmpty
                  ? const SizedBox.shrink()
                  : _MoodDeck(trips: list),
            ),
          ),
        if (reels.isNotEmpty)
          TripReels(key: const ValueKey('reels'), reels: reels),
        if (things.isNotEmpty)
          _ThingsToDo(
            key: const ValueKey('things'),
            country: country,
            items: things,
          ),
        if (places.isNotEmpty)
          _WhereTo(
            key: const ValueKey('where'),
            places: [
              for (final p in places)
                // The rest have a place of their own further down.
                if (!indian || p.visaFree == null || p.name == 'Thailand') p,
            ],
          ),
        SayIt(key: const ValueKey('say'), country: country),
        if (creators.isNotEmpty) ...[
          HueSectionHeader(
            key: const ValueKey('follow'),
            'Creators to explore',
            action: 'See all',
            onAction: () => context.push('/creators'),
          ),
          HueRail(
            key: const ValueKey('follow rail'),
            height: CreatorCard.height,
            children: [
              for (final c in creators)
                CreatorCard(
                  creator: c,
                  onTap: () => context.push('/u/${c.username}'),
                ),
            ],
          ),
        ],
        if (next != null) const _IdeaBox(key: ValueKey('again'), again: true),
        if (byCreators.isNotEmpty) ...[
          HueSectionHeader(
            key: const ValueKey('take'),
            'Take a creator\u2019s trip',
            action: 'See all',
            onAction: () => context.go('/discover?source=Creators'),
          ),
          HueRail(
            key: const ValueKey('take rail'),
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
        if (places.any((p) => p.budget != null))
          TripCosts(key: const ValueKey('costs'), places: places),
        if (indian && places.any((p) => p.visaFree != null))
          VisaFreeRail(key: const ValueKey('visa free'), places: places),
      ],
    );
  }
}

/// Say what you want; the start page reads it. The chips are starting points.
class _IdeaBox extends StatefulWidget {
  const _IdeaBox({super.key, this.again = false});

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
    color: Hue.panel,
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
          'Type it or say it. Niya turns it into days.',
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
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                VoiceButton(controller: _text),
                IconButton(
                  tooltip: 'Plan this trip',
                  onPressed: () => _go(_text.text),
                  icon: Icon(
                    Icons.arrow_circle_right_rounded,
                    size: 32,
                    color: Hue.link,
                  ),
                ),
              ],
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
          title: !flights.first.byLand
              ? 'Flights'
              : flights.length > 1
              ? 'Getting there and back'
              : 'Getting ${flights.first.leg}',
          sub: flights.first.byLand ? 'Not booked yet' : 'Not added yet',
          kind: flights.first.mark,
          onTap: open,
        ),
      for (final stay in stays)
        _ReadyRow(
          key: ValueKey('stay ${stay.place} ${stay.day}'),
          title: 'A stay in ${stay.place}',
          sub: stay.nightsFrom(plan.answers),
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
                  if (i > 0) Divider(height: 1, color: Hue.hair),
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
              icon: Icon(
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
          Icon(Icons.chevron_right_rounded, color: Hue.muted),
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
                            color: _mood == m ? Colors.white : Hue.brand,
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
          HueDots(count: trips.length, at: _at),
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
                      dayCount(trip.days),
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
  const _ThingsToDo({super.key, required this.country, required this.items});
  final String country;
  final List<ThingToDo> items;

  /// The sheet of the thing they came from, so the message can be read.
  static VoidCallback _closeSheet(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).pop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = ref
        .watch(myPlansProvider)
        .asData
        ?.value
        .where((p) => p.isCurrent() && p.share.role != 'viewer')
        .firstOrNull;
    final colors = [
      (Hue.blush, Hue.rust),
      (Hue.mint, Hue.green),
      (Hue.sand, Hue.ink),
    ];

    // From here the trip is out of sight, so the message can open it.
    Future<void> add(String title, String place, {NearbyPlace? card}) =>
        addToDay(
          context,
          ref,
          next!.id,
          name: title,
          place: place,
          open: true,
          body: (day) => nearbyItemBody(
            day,
            card ?? NearbyPlace(name: title, bookAt: const []),
          ),
          onAdded: card == null ? null : _closeSheet(context),
        );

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
            ? add(t.title, t.place)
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
            tripId: onTrip ? next.id : '',
            onAdd: onTrip ? (p) => add(p.name, t.place, card: p) : null,
          ),
          NearbyRail(
            ask: NearbyAsk(want: 'stay', destination: country, place: t.place),
            surface: 'home-stay',
            tripId: onTrip ? next.id : '',
            onAdd: onTrip
                ? (p) => addStay(
                    context,
                    ref,
                    next.id,
                    p,
                    place: t.place,
                    open: true,
                    onAdded: _closeSheet(context),
                  )
                : null,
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
          height: 172,
          children: [
            for (final (i, t) in items.indexed)
              SizedBox(
                width: 188,
                child: HueCard(
                  color: colors[i % colors.length].$1,
                  padding: const EdgeInsets.fromLTRB(14, 2, 4, 14),
                  onTap: () => open(t),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.place,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(
                                13,
                                weight: FontWeight.w600,
                                color: colors[i % colors.length].$2,
                              ),
                            ),
                          ),
                          SaveHeart(
                            Wish(
                              name: t.title,
                              category: 'activity',
                              town: t.place,
                              country: country,
                            ),
                          ),
                        ],
                      ),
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
class _WhereTo extends ConsumerWidget {
  const _WhereTo({super.key, required this.places});
  final List<DestinationPreset> places;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // An extra: without it a tap starts a trip.
    final pages = ref.watch(guideCountriesProvider).asData?.value ?? const {};
    return Column(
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
                      pages[p.name] != null
                          ? '/country/${pages[p.name]}'
                          : '/trips/new?to=${Uri.encodeQueryComponent(p.name)}',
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
                HueDrift(child: StockArt(plan.cover)),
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
                  child: HueBadge(
                    (plan.dayAt(DateTime.now()) ?? 0) > 0
                        ? 'Your trip · ${plan.countdown}'
                        : 'Your next trip · ${plan.countdown}',
                  ),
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
  const _QuickActions({super.key, required this.next});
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
        label: 'Ask Niya',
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
