import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../account/account_screen.dart' show meProvider;
import '../onboarding/onboarding_kit.dart' show homeAirports;
import 'new_trip_screen.dart';
import 'planner_models.dart';
import 'travel_booking.dart';

/// Everything entered while planning it yourself. Kept alive so it survives
/// sign-in; the number only says "something changed".
final selfPlanProvider = NotifierProvider<SelfPlanController, int>(
  SelfPlanController.new,
);

class SelfPlanController extends Notifier<int> {
  int step = 0;

  /// '', `yes` or `no`.
  String flights = '';
  FlightDraft booked = FlightDraft();

  /// Airport picked here; '' means the one in their profile.
  String from = '';
  String farePicked = '';
  List<TripBooking> fare = [];

  String stays = '';
  List<TripBooking> bookedStays = [];

  /// Picked from the Booking.com list, by the first day of the stop.
  Map<int, TripBooking> pickedStays = {};
  List<RouteStop> route = [];
  String _for = '';

  @override
  int build() => 0;

  void change([VoidCallback? fn]) {
    fn?.call();
    state++;
  }

  static String _key(Answers a) =>
      '${a.destination}|${a.areas.map((x) => x.name).join(',')}|${a.tripDays}|${a.start}|${a.dateMode}|${a.people}';

  /// Starts over when the answers are for another trip.
  void open(Answers a) {
    if (_for == _key(a)) return;
    _reset();
    _for = _key(a);
    route = a.route;
  }

  void _reset() {
    step = 0;
    flights = stays = farePicked = _for = '';
    booked = FlightDraft();
    fare = [];
    bookedStays = [];
    pickedStays = {};
  }

  void clear() => change(_reset);

  /// The ticket fixed the dates: keep the flight, start the stays again.
  void adoptDates(Answers a) => change(() {
    _for = _key(a);
    route = a.route;
    bookedStays = [];
    pickedStays = {};
  });

  /// Moves a night to stop [i] from the longest other stop, or away from it.
  void moveNight(int i, int by) => change(() {
    var other = -1;
    for (var k = 0; k < route.length; k++) {
      if (k == i || (by > 0 && route[k].nights < 2)) continue;
      if (other < 0 ||
          (by > 0
              ? route[k].nights > route[other].nights
              : route[k].nights < route[other].nights)) {
        other = k;
      }
    }
    if (other < 0 || route[i].nights + by < 1) return;
    route = [
      for (final (k, s) in route.indexed)
        (
          place: s.place,
          nights:
              s.nights +
              (k == i
                  ? by
                  : k == other
                  ? -by
                  : 0),
        ),
    ];
    // The dates in the partner links belong to the old route.
    pickedStays = {};
  });

  List<TripBooking> bookings(Answers a) => [
    if (flights == 'yes' && booked.ready)
      ...booked.toBookings(a, route.first.place),
    if (flights == 'no') ...fare,
    if (stays == 'yes') ...bookedStays,
    if (stays == 'no') ...pickedStays.values,
  ];
}

/// Plan it myself: flights, stays, then empty days to fill.
class SelfPlanScreen extends ConsumerStatefulWidget {
  const SelfPlanScreen({super.key});

  @override
  ConsumerState<SelfPlanScreen> createState() => _SelfPlanScreenState();
}

class _SelfPlanScreenState extends ConsumerState<SelfPlanScreen> {
  bool busy = false;
  int stop = 0;

  SelfPlanController get p => ref.read(selfPlanProvider.notifier);

  @override
  void initState() {
    super.initState();
    p.open(ref.read(newTripProvider));
  }

  String get _home {
    final saved = ref.watch(meProvider).value?.homeAirport ?? '';
    return saved.isEmpty ? homeAirports.first.$1 : saved;
  }

  void _next() {
    FocusScope.of(context).unfocus();
    p.change(() => p.step++);
  }

  Future<void> _create(Answers a) async {
    setState(() => busy = true);
    final id = await createPlan(
      context,
      ref,
      mode: 'self',
      route: p.route,
      bookings: p.bookings(a),
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (id == null) return;
    context.go('/trips/plan/$id');
    p.clear();
  }

  Future<void> _addStay(Answers a, {int day = 1, int? nights}) async {
    final stay = await showBookedStaySheet(
      context,
      answers: a,
      route: p.route,
      day: day,
      nights: nights,
    );
    if (stay != null) p.change(() => p.bookedStays = [...p.bookedStays, stay]);
  }

  /// Runs of nights at one place without a booked stay.
  List<({String place, int day, int nights})> _uncovered(Answers a) {
    final runs = <({String place, int day, int nights})>[];
    for (var n = 1; n <= a.nights; n++) {
      if (p.bookedStays.any((b) => n >= b.day && n < b.day + b.nights)) {
        continue;
      }
      final place = placeOnDay(p.route, n);
      final last = runs.lastOrNull;
      if (last != null && last.place == place && last.day + last.nights == n) {
        runs.last = (place: place, day: last.day, nights: last.nights + 1);
      } else {
        runs.add((place: place, day: n, nights: 1));
      }
    }
    return runs;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(selfPlanProvider);
    final a = ref.watch(newTripProvider);
    // Someone opened this page without the questions, or after finishing.
    if (p.route.isEmpty || a.destination.isEmpty) {
      return HuePage(
        back: true,
        title: 'Plan it myself',
        children: [
          HueButton(
            'Start a new trip',
            onPressed: () => context.go('/trips/new'),
          ),
        ],
      );
    }
    final canNext = switch (p.step) {
      0 =>
        p.flights == 'yes'
            ? p.booked.ready
            : p.flights == 'no' && p.fare.isNotEmpty,
      1 =>
        p.stays == 'yes'
            ? p.bookedStays.isNotEmpty
            : p.stays == 'no' && p.pickedStays.isNotEmpty,
      _ => true,
    };
    return HuePage(
      // A new list for each step, so it opens at the top.
      key: ValueKey('self-${p.step}'),
      back: true,
      onBack: () => p.step == 0 ? context.pop() : p.change(() => p.step--),
      title: const ['Your flights', 'Where you stay', 'Your days'][p.step],
      sub: '${a.destination} · ${a.when} · ${a.people}',
      footer: SkipFooter(
        onSkip: p.step == 2
            ? null
            : () => p.change(() {
                p.step == 0 ? p.flights = '' : p.stays = '';
                p.step++;
              }),
        child: HueButton(
          p.step == 2 ? 'Create my plan' : 'Next',
          busy: busy,
          onPressed: !canNext
              ? null
              : p.step < 2
              ? _next
              : () => _create(a),
        ),
      ),
      children: [
        HueStepper(steps: const ['Flights', 'Stays', 'Days'], current: p.step),
        if (p.step == 0) ..._flights(a),
        if (p.step == 1) ..._stays(a),
        if (p.step == 2) ..._days(a),
      ],
    );
  }

  List<Widget> _flights(Answers a) => [
    Text(
      'Have you booked your flights?',
      style: Hue.body(16, weight: FontWeight.w700),
    ),
    BigChoice(
      value: p.flights,
      options: const [
        (
          'yes',
          Icons.airplane_ticket_outlined,
          'Yes, booked',
          'Add the email, ticket or PNR',
        ),
        ('no', Icons.travel_explore_rounded, 'Not yet', 'Show me some options'),
      ],
      onChanged: (v) => p.change(() => p.flights = v),
    ),
    if (p.flights == 'yes')
      BookedFlightForm(
        draft: p.booked,
        answers: a,
        onChanged: p.change,
        onUseDates: (start, end) {
          final next = a.copyWith(dateMode: 'specific', start: start, end: end);
          if (next.datesProblem.isNotEmpty) {
            return hueToast(context, next.datesProblem);
          }
          ref.read(newTripProvider.notifier).set(next);
          p.adoptDates(next);
        },
      ),
    if (p.flights == 'no')
      FlightOptionsView(
        answers: a,
        from: p.from.isNotEmpty ? p.from : _home,
        picked: p.farePicked,
        onFrom: (v) => p.change(() {
          p.from = v;
          p.farePicked = '';
          p.fare = [];
        }),
        onPick: (id, bookings) => p.change(() {
          final again = p.farePicked == id;
          p.farePicked = again ? '' : id;
          p.fare = again ? [] : bookings;
        }),
      ),
  ];

  List<Widget> _stays(Answers a) {
    final open = _uncovered(a);
    return [
      if (p.route.length > 1) ...[
        Text('NIGHTS IN EACH PLACE', style: Hue.label()),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              for (final (i, s) in p.route.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.place,
                          style: Hue.body(15, weight: FontWeight.w700),
                        ),
                      ),
                      HueCounter(
                        text:
                            '${s.nights} ${s.nights == 1 ? 'night' : 'nights'}',
                        lessLabel: 'Fewer nights in ${s.place}',
                        moreLabel: 'More nights in ${s.place}',
                        onLess: s.nights > 1 ? () => p.moveNight(i, -1) : null,
                        onMore:
                            p.route.indexed.any(
                              (r) => r.$1 != i && r.$2.nights > 1,
                            )
                            ? () => p.moveNight(i, 1)
                            : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      Text(
        'Are your stays booked?',
        style: Hue.body(16, weight: FontWeight.w700),
      ),
      BigChoice(
        value: p.stays,
        options: const [
          (
            'yes',
            Icons.hotel_rounded,
            'Yes, booked',
            'Find the stay and add the reservation',
          ),
          (
            'no',
            Icons.travel_explore_rounded,
            'Not yet',
            'Show me some options',
          ),
        ],
        onChanged: (v) {
          p.change(() => p.stays = v);
          if (v == 'yes' && p.bookedStays.isEmpty) {
            _addStay(a, nights: p.route.first.nights);
          }
        },
      ),
      if (p.stays == 'yes') ...[
        for (final b in p.bookedStays)
          BookingRow(
            booking: b,
            answers: a,
            onRemove: () =>
                p.change(() => p.bookedStays = [...p.bookedStays]..remove(b)),
          ),
        for (final o in open)
          HueButton(
            'Add a stay in ${o.place}, ${o.nights} ${o.nights == 1 ? 'night' : 'nights'}',
            icon: Icons.add_rounded,
            secondary: true,
            onPressed: () => _addStay(a, day: o.day, nights: o.nights),
          ),
        if (open.isEmpty)
          Text(
            'Every night has a stay.',
            style: Hue.body(13, weight: FontWeight.w600, color: Hue.green),
          ),
      ],
      if (p.stays == 'no') ..._stayOptions(a),
    ];
  }

  List<Widget> _stayOptions(Answers a) {
    final i = stop < p.route.length ? stop : 0;
    final day = firstDayOf(p.route, i);
    return [
      if (p.route.length > 1)
        HueChipWrap(
          options: [for (final s in p.route) s.place],
          isSelected: (v) => v == p.route[i].place,
          onTap: (v) =>
              setState(() => stop = p.route.indexWhere((s) => s.place == v)),
        ),
      Text(
        '${p.route[i].place}, ${p.route[i].nights} ${p.route[i].nights == 1 ? 'night' : 'nights'} from ${a.dayLabel(day)}',
        style: Hue.body(14, weight: FontWeight.w700),
      ),
      StayOptionsView(
        answers: a,
        place: p.route[i].place,
        day: day,
        nights: p.route[i].nights,
        picked: p.pickedStays[day]?.title ?? '',
        onPick: (b) => p.change(() {
          p.pickedStays = {...p.pickedStays}..remove(day);
          if (b != null) p.pickedStays[day] = b;
        }),
      ),
    ];
  }

  List<Widget> _days(Answers a) {
    final bookings = p.bookings(a);
    return [
      HueCard(
        color: Hue.mint,
        child: Text(
          a.specific
              ? 'Your ${a.tripDays} days are ready and empty. Open any day in your plan to add places, notes and transport, or ask for ideas.'
              : 'Your ${a.tripDays} days are ready and empty, without dates for now. Set the dates later, when you know them.',
          style: Hue.body(13, color: Hue.green, height: 1.45),
        ),
      ),
      for (var n = 1; n <= a.tripDays; n++)
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 84,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Day $n',
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                    if (a.specific)
                      Text(
                        a.dayLabel(n),
                        style: Hue.body(12, color: Hue.muted),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Text(
                  [
                    placeOnDay(p.route, n > a.nights ? a.nights : n),
                    for (final b in bookings)
                      if (b.day == n) b.title,
                  ].join('\n'),
                  style: Hue.body(13, color: Hue.ink2, height: 1.45),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}
