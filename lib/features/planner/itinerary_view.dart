import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'airport_ride.dart';
import 'between_items.dart';
import 'book_with.dart' show partnerDisclosure;
import 'day_parts.dart';
import 'day_strip.dart';
import 'on_the_way.dart';
import 'plan_edits.dart';
import 'plan_extras.dart';
import 'plan_map.dart';
import 'plan_sheets.dart' show saveBookings, showStaySheet;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'share_trip_sheet.dart';
import 'stop_photo.dart';
import 'trip_weather.dart';
import 'stay_day.dart';

/// The trip to read, like the itinerary page on the website: the days and the
/// map stay in place, a page per day slides under them, and what is picked in
/// one shows in the other. "Edit" opens the same day to change it.
class ItineraryView extends ConsumerStatefulWidget {
  const ItineraryView({super.key, required this.planId, this.day = 0});
  final String planId;

  /// 0 opens on the overview.
  final int day;

  @override
  ConsumerState<ItineraryView> createState() => _ItineraryViewState();
}

class _ItineraryViewState extends ConsumerState<ItineraryView> {
  late int day = widget.day;
  late final _pages = PageController(initialPage: widget.day);

  /// The item picked on the map or in the list.
  String active = '';
  final _rows = <String, GlobalKey>{};

  /// Set while a chip slides to a day, so the days between do not count.
  bool _sliding = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _go(int n) async {
    if (n == day) return;
    HapticFeedback.selectionClick();
    final far = (n - day).abs() > 1 || HueMotion.still(context);
    setState(() {
      day = n;
      active = '';
    });
    if (!_pages.hasClients) return;
    if (far) {
      _pages.jumpToPage(n);
      return;
    }
    _sliding = true;
    await _pages.animateToPage(
      n,
      duration: HueMotion.soft,
      curve: HueMotion.curve,
    );
    _sliding = false;
  }

  void _pick(String id, {bool scroll = false}) {
    HapticFeedback.selectionClick();
    setState(() => active = id);
    final row = _rows[id]?.currentContext;
    if (scroll && row != null) {
      Scrollable.ensureVisible(
        row,
        alignment: 0.1,
        duration: HueMotion.of(context, HueMotion.soft),
        curve: HueMotion.curve,
      );
    }
  }

  void _details(String id, {bool booking = false}) =>
      showItemSheet(context, ref, widget.planId, id, booking: booking);

  /// The same day on the page that changes it.
  void _edit() {
    final at = day < 1 ? 1 : day;
    context.canPop()
        ? context.pop(at)
        : context.go('/trips/plan/${widget.planId}?day=$at');
  }

  @override
  Widget build(BuildContext context) {
    void back() => context.canPop()
        ? context.pop()
        : context.go('/trips/plan/${widget.planId}');
    final async = ref.watch(planProvider(widget.planId));
    final plan = async.asData?.value;
    if (plan == null) {
      return HuePage(
        back: true,
        onBack: back,
        title: 'Itinerary',
        children: [
          if (async.hasError)
            HueError(
              error: async.error!,
              onRetry: () => ref.invalidate(planProvider(widget.planId)),
            )
          else ...const [HueLoading(height: 200), HueLoading(height: 240)],
        ],
      );
    }
    if (day < 0 || day > plan.days.length) day = 0;
    final s = plan.summary;
    final tall = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: Hue.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Row(
                children: [
                  HueRoundButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: 'Back',
                    onTap: back,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.display(21),
                        ),
                        Text(
                          s.dateRange,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(13, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (plan.days.isNotEmpty) ...[
              DayStrip(
                days: DayStrip.of(plan.days),
                weather: _weather(plan).days,
                selected: day,
                onTap: _go,
              ),
              // On a very low screen the list needs the room more.
              if (tall > 560)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: PlanMapCard(
                    plan: plan,
                    day: day,
                    active: active,
                    height: (tall * 0.27).clamp(150.0, 240.0),
                    onSelect: (id) => _pick(id, scroll: true),
                    onDay: _go,
                    onExpand: (from) => openPlanMap(
                      context,
                      widget.planId,
                      day: day,
                      onSelect: _details,
                      from: from,
                    ),
                  ),
                ),
            ],
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: plan.days.length + 1,
                onPageChanged: (n) {
                  if (_sliding || n == day) return;
                  setState(() {
                    day = n;
                    active = '';
                  });
                },
                itemBuilder: (_, n) => SingleChildScrollView(
                  key: PageStorageKey('day $n'),
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: n == 0
                        ? _overview(plan)
                        : _day(plan, plan.days[n - 1]),
                  ),
                ),
              ),
            ),
            if (plan.canEdit)
              Container(
                padding: EdgeInsets.fromLTRB(
                  16,
                  10,
                  16,
                  10 + MediaQuery.paddingOf(context).bottom,
                ),
                decoration: BoxDecoration(
                  color: Hue.ground,
                  border: Border(top: BorderSide(color: Hue.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: HueButton(
                        day == 0 ? 'Edit itinerary' : 'Edit day $day',
                        icon: Icons.edit_outlined,
                        onPressed: _edit,
                      ),
                    ),
                    if (!plan.building) ...[const SizedBox(width: 10),
                    SizedBox(
                      height: 50,
                      child: HueButton(
                        'Share',
                        icon: Icons.ios_share_rounded,
                        secondary: true,
                        expand: false,
                        onPressed: () => showShareTrip(context, widget.planId),
                      ),
                    ),],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _overview(PlanView plan) => [
    Text(
      plan.days.length == 1 ? 'Your day' : 'Your ${plan.days.length} days',
      style: Hue.display(26),
    ),
    if (plan.stops.isNotEmpty) ...[
      const SizedBox(height: 4),
      Text(
        [
          for (final s in plan.stops)
            s.nights == 0
                ? 'a day in ${s.place}'
                : '${nightsText(s.nights)} in ${s.place}',
        ].join(', '),
        style: Hue.body(14, color: Hue.muted, height: 1.45),
      ),
    ],
    if (_tripStats(plan) case final stats when stats.isNotEmpty) ...[
      const SizedBox(height: 14),
      HueStats(stats),
    ],
    if (plan.canEdit && !plan.building) ...[
      const SizedBox(height: 14),
      TripSettings(planId: widget.planId, plan: plan),
    ],
    const SizedBox(height: 16),
    for (final d in plan.days)
      DayRow(
        n: d.n,
        title: dayTitle(d, over: plan.summary.isOver()),
        sub: [
          if (d.date.isNotEmpty) d.label,
          d.where,
        ].where((e) => e.isNotEmpty).join(', '),
        text: d.planned == dayTitle(d, over: plan.summary.isOver()) ? '' : d.planned,
        asks: _asks(plan, d),
        art: StockArt.forPlace('${d.place} ${plan.countryOn(d)}'),
        onTap: () => _go(d.n),
      ),
    PhotoCredits([for (final d in plan.days) _asks(plan, d)]),
  ];

  /// What to show of a day: things to see and do before the hotel.
  List<PlaceAsk> _asks(PlanView plan, PlanDay d) {
    final all = [
      for (final i in d.items)
        ?photoAsk(i, town: d.place, destination: plan.countryOn(d)),
    ];
    return [
      ...all.where((a) => a.kind != 'Stay' && a.kind != 'Food'),
      ...all.where((a) => a.kind == 'Food'),
      ...all.where((a) => a.kind == 'Stay'),
    ];
  }

  static List<(String, String)> _tripStats(PlanView plan) => [
    if (plan.summary.daysToGo > 0 && !plan.summary.flexible)
      (
        '${plan.summary.daysToGo}',
        plan.summary.daysToGo == 1 ? 'day to go' : 'days to go',
      ),
    if (plan.summary.nights > 0)
      ('${plan.summary.nights}', plan.summary.nights == 1 ? 'night' : 'nights'),
    if (plan.summary.bookings.total > 0)
      (
        '${plan.summary.bookings.done} of ${plan.summary.bookings.total}',
        'booked',
      ),
  ];

  /// The day in numbers. Only what the plan knows.
  static List<(String, String)> _dayStats(PlanDay d) {
    final stops = d.items.where((i) => i.isPlace).length;
    final first = d.items.where((i) => i.time.isNotEmpty).firstOrNull;
    final booked = d.items.where((i) => i.done).length;
    return [
      if (stops > 0) ('$stops', stops == 1 ? 'stop' : 'stops'),
      if (first != null) (first.time, 'first up'),
      if (booked > 0) ('$booked', 'booked'),
    ];
  }

  TripWeather _weather(PlanView plan) => watchWeather(ref, widget.planId, plan);

  List<Widget> _day(PlanView plan, PlanDay d) {
    final weather = _weather(plan);
    final hops = {for (final h in d.hops) h.to: h};
    final numbers = pinNumbers(d);
    final gap = !plan.canEdit || d.stay.isNotEmpty
        ? null
        : plan.todo
              .where(
                (t) =>
                    t.kind == 'Stay' && t.day <= d.n && d.n < t.day + t.nights,
              )
              .firstOrNull;
    final stay = plan.days
        .expand((x) => x.items)
        .where((i) => i.kind == 'Stay' && i.title == d.stay)
        .firstOrNull;
    final sells = d.items.any(
      (i) => !i.done && i.bookAt.any((l) => l.affiliate),
    );
    final next = d.n < plan.days.length ? plan.days[d.n] : null;
    return [
      DayHead(
        over: [
          'Day ${d.n} of ${plan.days.length}',
          if (d.date.isNotEmpty) d.label,
          d.where,
        ].where((e) => e.isNotEmpty).join(', '),
        title: dayTitle(d, over: plan.summary.isOver()),
        weather: weather.days[d.n] == null
            ? null
            : DayWeatherLine(plan: plan, weather: weather, day: d.n),
      ),
      const SizedBox(height: 16),
      if (_dayStats(d) case final stats when stats.length > 1) ...[
        HueStats(stats),
        const SizedBox(height: 18),
      ],
      if (d.arrivals.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: MorningArrivals(day: d, onTap: _details),
        ),
      if (d.items.isEmpty && !d.home)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            d.homeward
                ? 'You travel overnight and get home today.'
                : 'Nothing planned yet.',
            style: Hue.body(15, color: Hue.muted),
          ),
        ),
      ...dayStart(d, onStay: _details, onWay: () => _wayFrom(d)),
      for (final (i, item) in d.items.indexed) ...[
        if (d.checkOut != null && i > 0 && d.checkOutAt == i)
          checkOutRow(d, onStay: _details),
        if (leavesHomeBefore(d, item))
          const StayRow(icon: Icons.home_rounded, title: 'Leave home'),
        if (item.ride case final ride? when !(item.leaves?.through ?? false))
          Padding(
            padding: const EdgeInsets.only(left: 42, bottom: 10),
            child: AirportRideRow(
              ride: ride,
              onTap: () => showAirportRide(context, ref, widget.planId, item),
            ),
          ),
        TripStop(
          key: _rows.putIfAbsent(item.id, GlobalKey.new),
          kind: item.mark,
          time: item.time,
          title: item.title,
          text: item.kind == 'Stay' && item.nights > 0
              ? '${item.nights} ${item.nights == 1 ? 'night' : 'nights'}'
              : (item.guide?.brief ?? '').isNotEmpty
              ? item.guide!.brief
              : item.sub,
          photo: photoAsk(item, town: d.place, destination: plan.countryOn(d)),
          number: numbers[item.id] ?? 0,
          picked: item.id == active,
          hop: hops[item.id]?.options.first,
          last: i == d.items.length - 1,
          booked: item.done,
          onPick: numbers[item.id] == null
              ? () => _details(item.id)
              : () => _pick(item.id),
          onHop: () => showWays(
            context,
            from: d.fromOf(hops[item.id]!),
            to: item.title,
            hop: hops[item.id]!,
            canAdd: false,
          ),
          onDetails: () => _details(item.id),
          onBook:
              item.bookable &&
                  !item.done &&
                  (item.bookAt.isNotEmpty || item.creatorLink != null)
              ? () => _details(item.id, booking: true)
              : null,
        ),
        ?airportAfter(d, item),
      ],
      if (d.items.isNotEmpty &&
          d.checkOut != null &&
          d.checkOutAt == d.items.length)
        checkOutRow(d, onStay: _details),
      if (d.overnight.isNotEmpty)
        NightOnTheWay(to: d.overnight)
      else if (!d.homeward &&
          (d.leaves == null ? !d.last : d.sleeps.isNotEmpty))
        TonightCard(
          stay: d.stay,
          way: wayWords(d.end),
          action: gap != null ? 'See stays' : '',
          onTap: gap != null
              ? () => _findStay(plan, gap)
              : stay == null
              ? null
              : () => _details(stay.id),
        ),
      if (d.leaves != null) ...[
        if (d.sleeps.isNotEmpty) const SizedBox(height: 10),
        LeavesTonight(plan: plan, day: d, onTap: _details),
      ],
      if (d.hops.isNotEmpty || sells) ...[
        const SizedBox(height: 14),
        Text(
          [
            if (d.hops.isNotEmpty) 'Travel times are typical. On the map, red goes by road and blue is any other way.',
            if (sells) partnerDisclosure,
          ].join(' '),
          style: Hue.body(12, color: Hue.muted, height: 1.45),
        ),
      ],
      if (weather.days[d.n] != null) ...[
        const SizedBox(height: 10),
        WeatherCredits(weather),
      ],
      const SizedBox(height: 20),
      if (next != null)
        NextDay(n: next.n, title: dayTitle(next, over: plan.summary.isOver()), onTap: () => _go(next.n))
      else
        HueButton(
          'Back to the overview',
          secondary: true,
          onPressed: () => _go(0),
        ),
    ];
  }

  Future<void> _wayFrom(PlanDay d) => showWays(
    context,
    from: d.start!.title,
    to: d.items.where((i) => i.id == d.start!.placeId).firstOrNull?.title ?? '',
    hop: Hop(
      from: d.start!.itemId,
      to: d.start!.placeId,
      options: d.start!.options,
    ),
    canAdd: false,
  );

  Future<void> _findStay(PlanView plan, PlanTodo gap) async {
    try {
      final booked = await showStaySheet(
        context,
        ref,
        plan,
        place: gap.place,
        day: gap.day,
        nights: gap.nights,
      );
      if (booked != null) await saveBookings(ref, widget.planId, [booked]);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }
}
