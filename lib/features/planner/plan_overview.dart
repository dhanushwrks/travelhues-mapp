import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'experts.dart';
import 'packing.dart';
import 'past_trip.dart';
import 'planner_models.dart';
import 'trip_weather.dart';

/// The whole trip on one page, before Day 1: where, how long, what is planned
/// each day, and what is still open. Every part opens the page it is about.
class TripOverview extends StatelessWidget {
  const TripOverview({
    super.key,
    required this.plan,
    required this.onDay,
    required this.onTab,
    required this.map,
    this.onRoute,
    this.nextStep,
    this.nudge,
    this.toBook,
    this.onPublish,
    required this.onView,
    this.weather = const TripWeather(),
  });
  final TripWeather weather;

  /// Opens the whole trip to read, day by day.
  final VoidCallback onView;
  final PlanView plan;
  final ValueChanged<int> onDay;
  final ValueChanged<String> onTab;
  final Widget map;

  /// Null: only looking.
  final VoidCallback? onRoute;
  final Widget? nextStep;

  /// A question about a night on the way.
  final Widget? nudge;

  /// A creator is building it: the last step.
  final VoidCallback? onPublish;

  /// Things to do at each stop.
  final Widget? toBook;

  static String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) {
    final s = plan.summary;
    final b = s.bookings;
    // Back home: only the days and what is kept of them.
    final over = s.isOver();
    final needed = plan.checks.where((c) => !c.optional).toList();
    final ready = needed.where((c) => c.done).length;
    final next = needed.where((c) => !c.done).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hero(plan: plan),
        const SizedBox(height: 16),
        HueButton(
          'View itinerary',
          icon: Icons.menu_book_rounded,
          secondary: true,
          onPressed: onView,
        ),
        const SizedBox(height: 20),
        if (plan.building) _publish() else if (!over) ...[
        ?nextStep,
        ?nudge,
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Progress(
                  label: 'Bookings',
                  text: b.total == 0
                      ? 'Nothing to book'
                      : '${b.done} of ${b.total} booked',
                  value: b.total == 0 ? 0 : b.done / b.total,
                  sub: b.spent > 0
                      ? '${formatInr(b.spent)} booked'
                      : 'Codes and tickets',
                  onTap: () => onTab('Bookings'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Progress(
                  label: 'Before you go',
                  text: needed.isEmpty
                      ? 'Nothing to prepare'
                      : '$ready of ${needed.length} ready',
                  value: needed.isEmpty ? 0 : ready / needed.length,
                  sub: next == null
                      ? (needed.isEmpty ? '' : 'You are ready to go')
                      : 'Next: ${next.title}',
                  onTap: () => onTab('Before you go'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PackingCard(planId: s.id),
        ] else
          _Kept(plan: plan, onTap: () => onTab('Bookings')),
        const SizedBox(height: 32),
        _head('Your route', action: onRoute == null ? null : 'Change'),
        const SizedBox(height: 12),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(children: _route()),
        ),
        const SizedBox(height: 12),
        map,
        const SizedBox(height: 32),
        HueSectionHeader(
          'Day by day',
          action: weather.days.isEmpty ? null : 'Weather',
          onAction: weather.days.isEmpty
              ? null
              : () => showTripWeather(context, plan, weather),
        ),
        const SizedBox(height: 12),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(
            children: [
              for (final (i, d) in plan.days.indexed)
                _DayLine(
                  day: d,
                  over: over,
                  weather: weather.days[d.n],
                  divider: i > 0,
                  onTap: () => onDay(d.n),
                ),
            ],
          ),
        ),
        if (weather.days.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: WeatherCredits(weather),
          ),
        if (toBook != null && !over) ...[
          const SizedBox(height: 32),
          _head(plan.building ? 'Popular there' : 'Worth booking'),
          const SizedBox(height: 12),
          toBook!,
        ],
        if (over) ...[
          const SizedBox(height: 32),
          MoreFromTrip(plan: plan),
        ],
        if (!plan.building && !over) ExpertRail(countries: expertsKey(s), where: s.where),
      ],
    );
  }

  /// How far they are, and what comes after the days.
  Widget _publish() {
    final open = plan.days.where((d) => d.items.isEmpty).length;
    final done = plan.days.length - open;
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            done == 0
                ? 'Start with Day 1'
                : open == 0
                ? 'Every day is filled'
                : '$done of ${plan.days.length} days filled',
            style: Hue.body(16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            done == 0
                ? 'Add the places, food and tips you know. Niya can help.'
                : 'Travellers see your days when you publish. Then they can use them as their own trip.',
            style: Hue.body(13, color: Hue.muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          HueProgress(done / plan.days.length),
          const SizedBox(height: 14),
          HueButton(
            done == 0 ? 'Open Day 1' : 'Name, price and publish',
            onPressed: done == 0 ? () => onDay(1) : onPublish,
          ),
        ],
      ),
    );
  }

  Widget _head(String title, {String? action}) =>
      HueSectionHeader(title, action: action, onAction: onRoute);

  List<Widget> _route() {
    final rows = <Widget>[];
    final many = plan.summary.countries.length > 1;
    var day = 1;
    for (final (i, stop) in plan.stops.indexed) {
      final from = stop.day > 0 ? stop.day : day;
      day += stop.nights;
      final last = i == plan.stops.length - 1;
      rows.add(
        InkWell(
          onTap: () => onDay(from.clamp(1, plan.days.length)),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 14,
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          width: 2,
                          color: i == 0 ? Colors.transparent : Hue.line,
                        ),
                      ),
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Hue.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: Hue.brand, width: 3),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          width: 2,
                          color: last ? Colors.transparent : Hue.line,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stop.place,
                          style: Hue.body(16, weight: FontWeight.w700),
                        ),
                        Text(
                          [
                            if (many && stop.country != stop.place)
                              stop.country,
                            '${stop.nights == 0 ? 'On' : 'From'} ${plan.answers.dayLabel(from)}',
                            if (stop.overnight) 'after a night on the way',
                          ].where((e) => e.isNotEmpty).join(' · '),
                          style: Hue.body(13, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Text(
                    nightsText(stop.nights),
                    style: Hue.body(14, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return rows;
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.plan});
  final PlanView plan;

  @override
  Widget build(BuildContext context) {
    final s = plan.summary;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            HueDrift(child: StockArt(s.cover)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC12232A)],
                  stops: [0.3, 1],
                ),
              ),
            ),
            if (s.countdown.isNotEmpty)
              Positioned(left: 14, top: 14, child: HueBadge(s.countdown)),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    // A trip with no places chosen is only the country.
                    s.places.isEmpty ? s.destination : s.places.join(' → '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.display(23, color: Colors.white),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      TripOverview._count(plan.days.length, 'day'),
                      if (!plan.building)
                        TripOverview._count(s.travellers, 'traveller'),
                      // Without dates the range repeats the number of days.
                      if (!plan.building || plan.answers.month.isNotEmpty)
                        plan.answers.specific
                          ? s.dateRange
                          : plan.answers.month.isEmpty
                          ? 'Dates open'
                          : plan.answers.month,
                    ].where((e) => e.isNotEmpty).join(' · '),
                    style: Hue.body(14, color: Colors.white),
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

class _Progress extends StatelessWidget {
  const _Progress({
    required this.label,
    required this.text,
    required this.value,
    required this.sub,
    required this.onTap,
  });
  final String label;
  final String text;
  final double value;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(14),
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Hue.body(13, color: Hue.muted)),
        const SizedBox(height: 2),
        Text(text, style: Hue.body(15, weight: FontWeight.w700)),
        const SizedBox(height: 10),
        HueProgress(value),
        const SizedBox(height: 8),
        Text(
          sub,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Hue.body(12, color: Hue.muted, height: 1.35),
        ),
      ],
    ),
  );
}

class _DayLine extends StatelessWidget {
  const _DayLine({
    required this.day,
    required this.over,
    this.weather,
    required this.divider,
    required this.onTap,
  });
  final PlanDay day;

  /// The trip has been: people write down what they did.
  final bool over;
  final DayWeather? weather;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final planned = [
      for (final a in day.arrivals)
        if (a.time.isNotEmpty) 'You arrive at ${a.time}',
      if (day.planned.isNotEmpty) day.planned,
      if (day.overnight.isNotEmpty && (!day.home || day.planned.isEmpty))
        'Overnight to ${day.overnight}',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: divider
              ? Border(top: BorderSide(color: Hue.hair))
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: 'Day ${day.n}',
                      style: Hue.body(15, weight: FontWeight.w700),
                      children: [
                        TextSpan(
                          text:
                              '   ${[day.where, if (day.date.isNotEmpty) day.label].join(' · ')}',
                          style: Hue.body(13, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                  if (day.title.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      day.title,
                      style: Hue.body(14, weight: FontWeight.w600, height: 1.35),
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    planned.isNotEmpty
                        ? planned
                        : day.homeward
                        ? 'You get home today'
                        : over
                        ? 'Nothing here yet. Tap to add what you did.'
                        : 'Free so far. Tap to add something.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      13,
                      color: planned.isEmpty ? Hue.muted : Hue.ink2,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (weather case final w?)
              Semantics(
                label: w.line,
                excludeSemantics: true,
                child: Row(
                  children: [
                    WeatherIcon(w.sky, size: 18),
                    const SizedBox(width: 4),
                    Text(
                      '${w.high}°',
                      style: Hue.body(14, weight: FontWeight.w600),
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
}

/// How they travelled and where they slept, for a trip that is over.
class _Kept extends StatelessWidget {
  const _Kept({required this.plan, required this.onTap});
  final PlanView plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final kept = plan.bookable;
    final stays = kept.where((i) => i.kind == 'Stay').length;
    final rides = kept
        .where((i) => const {'Flight', 'Train', 'Ferry'}.contains(i.kind))
        .length;
    final more = kept.length - stays - rides;
    final words = [
      if (stays > 0) TripOverview._count(stays, 'stay'),
      if (rides > 0) TripOverview._count(rides, 'journey'),
      if (more > 0) TripOverview._count(more, 'ticket'),
    ].join(', ');
    final open = plan.canEdit ? plan.gaps.length : 0;
    return HueCard(
      onTap: onTap,
      child: Row(
        children: [
          Icon(Icons.hotel_outlined, color: Hue.link),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Flights and stays',
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                Text(
                  [
                    if (words.isNotEmpty) words,
                    if (open > 0)
                      '$open not written down'
                    else if (words.isEmpty)
                      'None written down',
                  ].join(' · '),
                  style: Hue.body(13, color: Hue.ink2, height: 1.4),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: Hue.ink),
        ],
      ),
    );
  }
}
